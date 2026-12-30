/// Signing in to another chat app on its own web page, inside Miscord: the
/// page a bridge names (Google's account chooser, for Google Messages)
/// opens in the system's web view, and what it leaves behind (its cookies,
/// what its script finds) is collected and handed to the bridge, rather
/// than copied out of a browser's developer tools.
///
/// The web view is the system's own, as it comes: its own user agent, no
/// disguise. Its cookies are read where the system lets an app read them
/// (Android, iOS and macOS); elsewhere the sign-in falls back to pasting.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'l10n.dart';
import 'rust/api/types.dart';
import 'theme.dart';

/// The cookies the system's web view holds, read and set from the app
/// (MainActivity on Android, the plugin on iOS and macOS).
class WebCookies {
  const WebCookies();

  static const _channel = MethodChannel('miscord/web_cookies');

  /// Every cookie a request to [url] would carry, as `name=value; …`,
  /// those scripts can't see included.
  Future<String> get(String url) async => await _channel.invokeMethod<String>('get', {'url': url}) ?? '';

  /// Has the web view hold [cookie] (as a `Set-Cookie` header says it) for
  /// [url].
  Future<void> set(String url, String cookie) => _channel.invokeMethod<void>('set', {'url': url, 'cookie': cookie});
}

/// Whether this device can sign in on a web page itself: its web view's
/// cookies can be read.
bool get canSignInOnPage =>
    _cookiesForTest != null || (!kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS));

WebCookies? _cookiesForTest;

@visibleForTesting
set webCookiesForTest(WebCookies? cookies) => _cookiesForTest = cookies;

WebCookies get _cookies => _cookiesForTest ?? const WebCookies();

/// The address whose requests carry a cookie of [domain] (`.google.com`).
@visibleForTesting
String cookieUrl(String domain) => 'https://${domain.replaceFirst(RegExp(r'^\.'), '')}/';

/// [cookie] as a `Set-Cookie` header says it.
@visibleForTesting
String setCookieLine(BridgePageCookie cookie) => [
  '${cookie.name}=${cookie.value}',
  'Domain=${cookie.domain}',
  'Path=${cookie.path.isEmpty ? '/' : cookie.path}',
  if (cookie.secure) 'Secure',
  if (cookie.httpOnly) 'HttpOnly',
].join('; ');

/// `name=value; name=value` as a map.
@visibleForTesting
Map<String, String> cookieHeader(String header) => {
  for (final part in header.split(';'))
    if (part.indexOf('=') case final eq when eq > 0) part.substring(0, eq).trim(): part.substring(eq + 1).trim(),
};

/// What [fields] come to from what the page left: by cookie, by local
/// storage key, or as its script found them. Null while a required one is
/// missing or doesn't match its pattern, or [at] (the page's address)
/// isn't yet where [doneAt] says it ends.
@visibleForTesting
Map<String, String>? collected(
  List<BridgeField> fields, {
  required Map<String, Map<String, String>> cookiesByDomain,
  required Map<String, String> found,
  required Map<String, String> storage,
  String at = '',
  String doneAt = '',
}) {
  final values = <String, String>{};
  for (final f in fields) {
    final cookies = cookiesByDomain[f.cookieDomain] ?? const <String, String>{};
    final value =
        found[f.id] ??
        (f.cookie.isNotEmpty ? cookies[f.cookie] : null) ??
        (f.localStorage.isNotEmpty ? storage[f.localStorage] : null);
    final ok = value != null && value.isNotEmpty && (f.pattern.isEmpty || RegExp(f.pattern).hasMatch(value));
    if (ok) {
      values[f.id] = value;
    } else if (!f.optional) {
      return null;
    }
  }
  if (doneAt.isNotEmpty && !RegExp(doneAt).hasMatch(at)) return null;
  return values;
}

/// The step's script, made to tell [channel] what it finds, or that it
/// failed. It's an expression that comes to a promise.
@visibleForTesting
String reportingScript(String script, String channel) {
  final expression = script.trim().replaceFirst(RegExp(r';+$'), '');
  return '(function(){try{Promise.resolve(($expression)).then('
      'function(r){$channel.postMessage(JSON.stringify({found:r||{}}))},'
      'function(e){$channel.postMessage(JSON.stringify({failed:String(e)}))})'
      '}catch(e){$channel.postMessage(JSON.stringify({failed:String(e)}))}})();';
}

/// Opens [ask]'s page and comes back with its fields' values once the page
/// has left them all, or null if it was closed first (or, unseen, gave up).
Future<Map<String, String>?> signInOnPage(
  BuildContext context, {
  required String app,
  required BridgeAsk_Cookies ask,
}) => Navigator.of(context).push<Map<String, String>>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => WebSignInPage(app: app, ask: ask),
  ),
);

/// [ask]'s page, and what it leaves collected as it's used.
class WebSignInPage extends StatefulWidget {
  const WebSignInPage({
    super.key,
    required this.app,
    required this.ask,
    this.giveUpAfter = const Duration(seconds: 45),
  });

  final String app;
  final BridgeAsk_Cookies ask;

  /// How long a page run unseen gets before it's given up on.
  final Duration giveUpAfter;

  @override
  State<WebSignInPage> createState() => _WebSignInPageState();
}

class _WebSignInPageState extends State<WebSignInPage> {
  static const _channel = 'MiscordSignIn';

  WebViewController? _controller;
  Timer? _poll;
  Timer? _giveUp;
  bool _finished = false;
  String _at = '';
  final _found = <String, String>{};
  final _storage = <String, String>{};

  BridgePage get _page => widget.ask.page;

  /// The domains whose cookies are asked for.
  Iterable<String> get _domains => {
    for (final f in widget.ask.fields)
      if (f.cookie.isNotEmpty) f.cookieDomain,
  };

  @override
  void initState() {
    super.initState();
    unawaited(_open());
    _poll = Timer.periodic(const Duration(seconds: 1), (_) => unawaited(_check()));
    if (_page.hidden) {
      _giveUp = Timer(widget.giveUpAfter, () => _finish(null));
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _giveUp?.cancel();
    super.dispose();
  }

  Future<void> _open() async {
    for (final c in _page.cookies) {
      try {
        await _cookies.set(cookieUrl(c.domain), setCookieLine(c));
      } catch (e) {
        debugPrint('web sign-in: a cookie not set: $e');
      }
    }
    if (!mounted) return;
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel(_channel, onMessageReceived: (m) => _heard(m.message))
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            _at = url;
            if (_page.initScript.isNotEmpty) unawaited(_run(_page.initScript));
          },
          onPageFinished: (url) {
            _at = url;
            unawaited(_afterLoad());
          },
          onUrlChange: (change) => _at = change.url ?? _at,
        ),
      );
    setState(() => _controller = controller);
    await controller.loadRequest(Uri.parse(widget.ask.url));
  }

  Future<void> _run(String script) async {
    try {
      await _controller?.runJavaScript(script);
    } catch (e) {
      debugPrint('web sign-in: a script failed: $e');
    }
  }

  /// Each page, once loaded: the step's script, and the local storage
  /// asked for.
  Future<void> _afterLoad() async {
    if (widget.ask.script.isNotEmpty) await _run(reportingScript(widget.ask.script, _channel));
    final keys = [
      for (final f in widget.ask.fields)
        if (f.localStorage.isNotEmpty) f.localStorage,
    ];
    if (keys.isNotEmpty) {
      await _run(
        '(function(){var s={};${keys.map((k) => 'try{s[${jsonEncode(k)}]=localStorage.getItem(${jsonEncode(k)})}catch(e){}').join(';')};'
        '$_channel.postMessage(JSON.stringify({storage:s}))})();',
      );
    }
    await _check();
  }

  void _heard(String message) {
    try {
      final said = jsonDecode(message);
      if (said is! Map) return;
      if (said['found'] case final Map found) {
        for (final MapEntry(:key, :value) in found.entries) {
          if (key is String && value is String) _found[key] = value;
        }
      }
      if (said['storage'] case final Map storage) {
        for (final MapEntry(:key, :value) in storage.entries) {
          if (key is String && value is String) _storage[key] = value;
        }
      }
      if (said['failed'] case final String why) debugPrint('web sign-in: the page\'s script failed: $why');
    } on FormatException {
      return;
    }
    unawaited(_check());
  }

  Future<void> _check() async {
    if (_finished) return;
    final byDomain = <String, Map<String, String>>{};
    for (final d in _domains) {
      try {
        byDomain[d] = cookieHeader(await _cookies.get(cookieUrl(d)));
      } catch (e) {
        debugPrint('web sign-in: cookies not read: $e');
      }
    }
    final values = collected(
      widget.ask.fields,
      cookiesByDomain: byDomain,
      found: _found,
      storage: _storage,
      at: _at,
      doneAt: _page.doneAt,
    );
    if (values != null) _finish(values);
  }

  void _finish(Map<String, String>? values) {
    if (_finished || !mounted) return;
    _finished = true;
    Navigator.of(context).pop(values);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final controller = _controller;
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(
        backgroundColor: c.sidebar,
        title: Text(context.l.signInToApp(widget.app)),
        leading: IconButton(
          tooltip: context.l.cancel,
          icon: const Icon(Icons.close_rounded),
          onPressed: () => _finish(null),
        ),
      ),
      body: Stack(
        children: [
          if (controller != null) Positioned.fill(child: WebViewWidget(controller: controller)),
          // A page doing a check by itself is run, not shown.
          if (_page.hidden || controller == null)
            Positioned.fill(
              child: ColoredBox(
                color: c.chat,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(),
                      if (_page.hidden) ...[
                        const SizedBox(height: 16),
                        Text(context.l.completingAppsCheck(widget.app), style: TextStyle(color: c.textMuted)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
