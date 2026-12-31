import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../l10n.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../sailfish.dart';
import '../screens/qr_login_dialog.dart' show QrPainter;
import '../theme.dart';
import '../timeline/open_link.dart';
import '../streamer_mode.dart';
import '../web_sign_in.dart';
import 'chat_app_settings_page.dart';

/// Settings → Other chat apps: WhatsApp, Signal, Telegram, Slack and texts
/// from an Android phone (Google Messages), as the homeserver bridges them
/// in (`com.miscord.bridges`), each signed in to with our own account, its
/// chats coming in as DMs and groups.
class ChatAppsSettings extends StatefulWidget {
  const ChatAppsSettings({super.key, required this.client});

  final MiscordClient client;

  @override
  State<ChatAppsSettings> createState() => _ChatAppsSettingsState();
}

class _ChatAppsSettingsState extends State<ChatAppsSettings> {
  List<String>? _offered;
  final _bridges = <String, ChatBridge>{};
  final _errors = <String, String>{};

  /// Chats each app brought in that are still in our lists, once counted.
  final _chats = <String, int>{};

  /// Apps whose chats are being left.
  final _leaving = <String>{};

  /// How many chats were left, by app, to say so.
  final _left = <String, int>{};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final offered = await widget.client.chatBridges();
    if (!mounted) return;
    setState(() => _offered = offered);
    await Future.wait(offered.map(_refresh));
  }

  Future<void> _refresh(String id) async {
    try {
      final bridge = await widget.client.chatBridge(bridge: id);
      if (!mounted) return;
      setState(() {
        _bridges[id] = bridge;
        _errors.remove(id);
      });
      // Left behind only matters with nothing signed in that works.
      if (!bridge.logins.any((l) => l.working)) {
        final chats = await widget.client.bridgeChatCount(bridge: id);
        if (mounted) setState(() => _chats[id] = chats);
      } else {
        _chats.remove(id);
      }
    } catch (e) {
      if (mounted) setState(() => _errors[id] = errorText(e));
    }
  }

  /// [again], a login of ours to sign back in rather than add another.
  Future<void> _connect(ChatBridge bridge, {String? again}) async {
    final signedIn = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => BridgeLoginDialog(client: widget.client, bridge: bridge, again: again),
    );
    if (signedIn ?? false) await _refresh(bridge.id);
  }

  Future<void> _signOut(ChatBridge bridge, BridgeLogin login) async {
    try {
      await widget.client.logOutOfBridge(bridge: bridge.id, login: login.id);
    } catch (e) {
      if (mounted) setState(() => _errors[bridge.id] = errorText(e));
    }
    await _refresh(bridge.id);
  }

  Future<void> _leaveChats(ChatBridge bridge, int count) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l.removeAppsChatsTitle(bridge.name)),
        content: Text(context.l.removeAppsChatsBody(count, bridge.name)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.l.cancel)),
          FilledButton(
            key: const ValueKey('bridge-leave-chats-sure'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l.removeThem),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _leaving.add(bridge.id));
    try {
      final left = await widget.client.leaveBridgeChats(bridge: bridge.id);
      if (mounted) setState(() => _left[bridge.id] = left);
    } catch (e) {
      if (mounted) setState(() => _errors[bridge.id] = errorText(e));
    }
    if (mounted) setState(() => _leaving.remove(bridge.id));
    await _refresh(bridge.id);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final offered = _offered;
    if (offered == null) {
      return const Center(
        child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
      );
    }
    if (offered.isEmpty) {
      return Text(context.l.yourServerDoesntBringOtherChatApps, style: TextStyle(color: c.textMuted, height: 1.4));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.l.signInToYourOtherChatApps, style: TextStyle(color: c.textMuted, height: 1.4)),
        const SizedBox(height: 12),
        for (final id in offered) _app(context, id),
      ],
    );
  }

  Widget _app(BuildContext context, String id) {
    final c = context.colors;
    final bridge = _bridges[id];
    final error = _errors[id];
    return Container(
      key: ValueKey('chat-app-$id'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: ShapeDecoration(color: c.chat, shape: context.shapes.surface(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(_icon(id), color: c.text),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  bridge?.name ?? id,
                  style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
              if (bridge != null) ...[
                IconButton(
                  key: ValueKey('chat-app-settings-$id'),
                  tooltip: context.l.appSettingsFor(bridge.name),
                  icon: Icon(Icons.tune_rounded, color: c.textMuted),
                  onPressed: () => ChatAppSettingsView.open(context, client: widget.client, bridge: bridge),
                ),
                const SizedBox(width: 4),
                FilledButton(
                  // In a row: the theme's buttons are as wide as they're let be.
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                  onPressed: bridge.flows.isEmpty ? null : () => _connect(bridge),
                  child: Text(bridge.logins.isEmpty ? context.l.connect : context.l.addAnotherAccount),
                ),
              ] else if (error == null)
                const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          ),
          for (final login in bridge?.logins ?? const <BridgeLogin>[])
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Icon(_stateIcon(login.state), size: 18, color: _stateColor(context, login.state)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(login.name.isEmpty ? login.id : login.name, style: TextStyle(color: c.text)),
                        Text(_stateText(context, login), style: TextStyle(color: c.textMuted, fontSize: 13)),
                      ],
                    ),
                  ),
                  if (!login.working && bridge!.flows.isNotEmpty)
                    TextButton(
                      key: ValueKey('bridge-sign-in-again-${login.id}'),
                      style: TextButton.styleFrom(minimumSize: const Size(0, 36)),
                      onPressed: () => _connect(bridge, again: login.id),
                      child: Text(context.l.signInAgain),
                    ),
                  TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(0, 36)),
                    onPressed: () => _signOut(bridge!, login),
                    child: Text(context.l.signOut),
                  ),
                ],
              ),
            ),
          if (bridge != null && (_chats[id] ?? 0) > 0) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.l.appsChatsLeftBehind(_chats[id]!, bridge.name),
                    style: TextStyle(color: c.textMuted, fontSize: 13),
                  ),
                ),
                if (_leaving.contains(id))
                  const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                else
                  TextButton(
                    key: ValueKey('bridge-leave-chats-$id'),
                    style: TextButton.styleFrom(minimumSize: const Size(0, 36)),
                    onPressed: () => _leaveChats(bridge, _chats[id]!),
                    child: Text(context.l.removeThem),
                  ),
              ],
            ),
          ],
          if (_left[id] case final left?) ...[
            const SizedBox(height: 8),
            Text(context.l.leftAppsChats(left), style: TextStyle(color: c.textMuted, fontSize: 13)),
          ],
          if (error != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(error, style: TextStyle(color: c.mention)),
                ),
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 36)),
                  onPressed: () => _refresh(id),
                  child: Text(context.l.retry),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static IconData _icon(String id) => switch (id) {
    'whatsapp' => Icons.chat_rounded,
    'signal' => Icons.forum_rounded,
    'telegram' => Icons.send_rounded,
    'slack' => Icons.tag_rounded,
    'gmessages' => Icons.sms_rounded,
    _ => Icons.chat_bubble_outline_rounded,
  };

  static IconData _stateIcon(String state) => switch (state) {
    'CONNECTED' => Icons.check_circle_rounded,
    'CONNECTING' || 'BACKFILLING' || 'TRANSIENT_DISCONNECT' => Icons.sync_rounded,
    _ => Icons.error_outline_rounded,
  };

  static Color _stateColor(BuildContext context, String state) => switch (state) {
    'CONNECTED' => context.colors.online,
    'CONNECTING' || 'BACKFILLING' || 'TRANSIENT_DISCONNECT' => context.colors.textMuted,
    _ => context.colors.warning,
  };

  static String _stateText(BuildContext context, BridgeLogin login) => switch (login.state) {
    'CONNECTED' => context.l.bridgeConnected,
    'CONNECTING' || 'BACKFILLING' => context.l.bridgeConnecting,
    'TRANSIENT_DISCONNECT' => context.l.bridgeReconnecting,
    'BAD_CREDENTIALS' || 'LOGGED_OUT' => context.l.bridgeSignedOutSignInAgain,
    _ => login.problem ?? login.state,
  };
}

/// Signs in to a bridged app, one step at a time as the bridge asks: a
/// way to sign in, a code to scan, a phone number and the code sent to it.
/// Pops true once signed in.
class BridgeLoginDialog extends StatefulWidget {
  const BridgeLoginDialog({super.key, required this.client, required this.bridge, this.again});

  final MiscordClient client;
  final ChatBridge bridge;

  /// A login of ours to sign back in, rather than adding another.
  final String? again;

  @override
  State<BridgeLoginDialog> createState() => _BridgeLoginDialogState();
}

class _BridgeLoginDialogState extends State<BridgeLoginDialog> {
  BridgeLoginStep? _step;
  bool _busy = false;
  String? _error;
  bool _done = false;
  final _fields = <String, TextEditingController>{};
  final _choices = <String, String>{};

  /// Waiting for a code to be scanned; a newer step overtakes it.
  int _waits = 0;

  @override
  void initState() {
    super.initState();
    if (widget.bridge.flows.length == 1) unawaited(_start(widget.bridge.flows.single));
  }

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  String get _app => widget.bridge.name;

  /// Whether [next] came back with a step.
  Future<bool> _run(Future<BridgeLoginStep> Function() next) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final step = await next();
      if (!mounted) return false;
      _show(step);
      return true;
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// A step the bridge turned down: it drops the sign-in then, so answering
  /// again only says it's gone. Back to the start, with why kept in sight.
  Future<void> _again(BridgeLoginStep step) async {
    final why = _error;
    unawaited(
      widget.client
          .cancelBridgeLogin(bridge: widget.bridge.id, process: step.process)
          .then<void>((_) {}, onError: (Object _) {}),
    );
    if (!mounted) return;
    setState(() => _step = null);
    if (widget.bridge.flows.length == 1) await _start(widget.bridge.flows.single);
    if (mounted) setState(() => _error = why);
  }

  void _show(BridgeLoginStep step) {
    for (final c in _fields.values) {
      c.dispose();
    }
    _fields.clear();
    _choices.clear();
    if (_fieldsOf(step) case final fields?) {
      for (final f in fields) {
        if (f.kind == 'select') {
          _choices[f.id] = f.defaultValue.isNotEmpty ? f.defaultValue : (f.options.firstOrNull ?? '');
        } else {
          _fields[f.id] = TextEditingController(text: f.defaultValue);
        }
      }
    }
    setState(() {
      _step = step;
      _done = step.ask is BridgeAsk_Done;
    });
    if (step.ask is BridgeAsk_Show) unawaited(_wait(step));
    // The page opens by itself where Miscord can read what it leaves.
    if (step.ask is BridgeAsk_Cookies && canSignInOnPage) {
      WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_onPage(step)));
    }
  }

  bool _pageOpen = false;

  /// A step that's a check the page makes by itself, with nothing to fill
  /// in.
  static bool _checkOnly(BridgeLoginStep step) => switch (step.ask) {
    BridgeAsk_Cookies(:final page) => page.hidden,
    _ => false,
  };

  /// [step]'s web page in Miscord's own browser, and what it left answered
  /// with; a check the page makes by itself runs unseen.
  Future<void> _onPage(BridgeLoginStep step) async {
    final ask = step.ask;
    if (ask is! BridgeAsk_Cookies || _pageOpen || !mounted) return;
    _pageOpen = true;
    setState(() => _error = null);
    final values = await signInOnPage(context, app: _app, ask: ask);
    _pageOpen = false;
    if (!mounted || _step != step) return;
    if (values == null) {
      if (ask.page.hidden) setState(() => _error = context.l.appsCheckDidntFinish(_app));
      return;
    }
    for (final MapEntry(:key, :value) in values.entries) {
      _fields[key]?.text = value;
    }
    await _answer(step, ask.fields);
  }

  Future<void> _start(BridgeFlow flow) =>
      _run(() => widget.client.startBridgeLogin(bridge: widget.bridge.id, flow: flow.id, again: widget.again));

  /// The ways in, the easiest here first: a QR code shown on a computer is
  /// scanned by the phone in a moment, while on a phone it would have to be
  /// scanned by another one, so there it comes last.
  List<BridgeFlow> _ways(bool phone) {
    final flows = widget.bridge.flows;
    final qr = [
      for (final f in flows)
        if (f.id == 'qr') f,
    ];
    final rest = [
      for (final f in flows)
        if (f.id != 'qr') f,
    ];
    return phone ? [...rest, ...qr] : [...qr, ...rest];
  }

  /// Waits while a code shows, for whatever comes after it's used.
  Future<void> _wait(BridgeLoginStep step) async {
    final wait = ++_waits;
    try {
      final next = await widget.client.waitBridgeLogin(
        bridge: widget.bridge.id,
        process: step.process,
        stepId: step.stepId,
      );
      if (mounted && wait == _waits) _show(next);
    } catch (e) {
      if (mounted && wait == _waits) setState(() => _error = errorText(e));
    }
  }

  /// What a step asks to be filled in, if it does.
  static List<BridgeField>? _fieldsOf(BridgeLoginStep? step) => switch (step?.ask) {
    BridgeAsk_Fields(:final fields) || BridgeAsk_Cookies(:final fields) => fields,
    _ => null,
  };

  /// A value copied from a browser: without the quotes around it, and a
  /// cookie as the site set it (browsers show them %-escaped).
  static String _pasted(BridgeField f, String text) {
    var v = text.trim();
    if (v.length > 1 && (v.startsWith('"') && v.endsWith('"') || v.startsWith("'") && v.endsWith("'"))) {
      v = v.substring(1, v.length - 1);
    }
    if (f.kind == 'cookie' && v.contains('%')) {
      try {
        v = Uri.decodeComponent(v);
      } on ArgumentError {
        // Not escaped after all.
      }
    }
    return v;
  }

  /// The line the sign-in script prints, pasted into any box: each value
  /// it found into its own.
  void _spread(String text, BridgeField into) {
    final cookies = cookiesIn(text);
    if (cookies.isNotEmpty) {
      var any = false;
      for (final f in _fieldsOf(_step) ?? const <BridgeField>[]) {
        final value = cookies[f.cookie.isNotEmpty ? f.cookie : f.id];
        final box = _fields[f.id];
        if (f.kind != 'cookie' || value == null || box == null) continue;
        if (box.text != value) box.text = value;
        any = true;
      }
      // The whole command was pasted into one box, which isn't its own.
      if (any && !cookies.containsKey(into.cookie.isNotEmpty ? into.cookie : into.id)) _fields[into.id]?.text = '';
      if (any) return;
    }
    if (!text.trimLeft().startsWith('{')) return;
    try {
      final found = jsonDecode(text.trim());
      if (found is! Map) return;
      for (final MapEntry(:key, :value) in found.entries) {
        final box = _fields[key];
        if (value is String && box != null) box.text = value;
      }
    } on FormatException {
      // Still being typed, or not the script's.
    }
  }

  /// The site a request to which carries every cookie asked for: the
  /// narrowest of their domains.
  static String? _siteOf(List<BridgeField> fields) {
    final domains = [
      for (final f in fields)
        if (f.cookieDomain.isNotEmpty) f.cookieDomain.replaceFirst(RegExp(r'^\.'), ''),
    ]..sort((a, b) => b.length.compareTo(a.length));
    return domains.firstOrNull;
  }

  /// The page's own script, made to print what it finds.
  static String _consoleScript(String script) => '(${script.trim()}).then(found => console.log(JSON.stringify(found)))';

  /// What a field's pattern says its value begins with (`xoxc-`).
  static String? _prefixOf(String pattern) {
    final m = RegExp(r'^\^([A-Za-z0-9_-]{2,})').firstMatch(pattern);
    return m?.group(1);
  }

  Future<void> _answer(BridgeLoginStep step, List<BridgeField> fields) async {
    final values = {
      for (final f in fields) f.id: f.kind == 'select' ? (_choices[f.id] ?? '') : _pasted(f, _fields[f.id]!.text),
    };
    for (final f in fields) {
      final value = values[f.id]!;
      if (value.isEmpty && !f.optional) {
        setState(() => _error = context.l.fillInField(f.name));
        return;
      }
      if (value.isNotEmpty && f.pattern.isNotEmpty) {
        final ok = RegExp(f.pattern).hasMatch(value);
        if (!ok) {
          setState(() => _error = context.l.thatDoesntLookRight(f.name));
          return;
        }
      }
    }
    final went = await _run(
      () => step.ask is BridgeAsk_Cookies
          ? widget.client.answerBridgeCookies(
              bridge: widget.bridge.id,
              process: step.process,
              stepId: step.stepId,
              values: values,
            )
          : widget.client.answerBridgeLogin(
              bridge: widget.bridge.id,
              process: step.process,
              stepId: step.stepId,
              values: values,
            ),
    );
    if (!went && mounted) await _again(step);
  }

  void _close() {
    _waits++;
    final step = _step;
    if (step != null && !_done) {
      widget.client
          .cancelBridgeLogin(bridge: widget.bridge.id, process: step.process)
          .catchError((Object e) => debugPrint('cancelling a bridge sign-in: $e'));
    }
    Navigator.pop(context, _done);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final step = _step;
    final muted = TextStyle(color: c.textMuted, height: 1.4);
    final phone = const {TargetPlatform.android, TargetPlatform.iOS}.contains(Theme.of(context).platform) || isSailfish;
    final List<Widget> body;
    if (step == null) {
      body = widget.bridge.flows.length == 1
          ? [const Center(child: CircularProgressIndicator())]
          : [
              Text(context.l.howWouldYouLikeToSignIn, style: muted),
              const SizedBox(height: 8),
              for (final flow in _ways(phone))
                ListTile(
                  key: ValueKey('bridge-way-${flow.id}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(flow.name, style: TextStyle(color: c.text)),
                  subtitle: switch ([
                    if (flow.description.isNotEmpty) flow.description,
                    if (phone && flow.id == 'qr') context.l.qrScannedByAnotherPhone,
                  ]) {
                    [] => null,
                    final lines => Text(lines.join('\n'), style: muted),
                  },
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: _busy ? null : () => _start(flow),
                ),
            ];
    } else {
      body = [
        // A web page's step speaks of the bridge's own chat; this is ours.
        if (step.instructions.isNotEmpty && step.ask is! BridgeAsk_Cookies) ...[
          Text(step.instructions, style: muted),
          const SizedBox(height: 12),
        ],
        ...switch (step.ask) {
          BridgeAsk_Fields(:final fields) => [
            for (final f in fields) ...[
              if (f.kind == 'select')
                DropdownButtonFormField<String>(
                  initialValue: _choices[f.id]?.isEmpty ?? true ? null : _choices[f.id],
                  decoration: InputDecoration(
                    labelText: f.name,
                    helperText: f.description.isEmpty ? null : f.description,
                  ),
                  items: [for (final o in f.options) DropdownMenuItem(value: o, child: Text(o))],
                  onChanged: (v) => setState(() => _choices[f.id] = v ?? ''),
                )
              else
                TextField(
                  key: ValueKey('bridge-field-${f.id}'),
                  controller: _fields[f.id],
                  obscureText: f.kind == 'password',
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: switch (f.kind) {
                    'phone_number' => TextInputType.phone,
                    '2fa_code' || 'captcha_code' => TextInputType.number,
                    'email' => TextInputType.emailAddress,
                    'url' || 'domain' => TextInputType.url,
                    _ => TextInputType.text,
                  },
                  decoration: InputDecoration(
                    labelText: f.name,
                    helperText: f.description.isEmpty ? null : f.description,
                    helperMaxLines: 3,
                  ),
                  onSubmitted: (_) => _answer(step, fields),
                ),
              const SizedBox(height: 12),
            ],
          ],
          // A check the page makes by itself: run here, or not at all.
          BridgeAsk_Cookies(:final page) when page.hidden => [
            if (canSignInOnPage) ...[
              Text(context.l.completingAppsCheck(_app), style: muted),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  key: const ValueKey('bridge-page-again'),
                  onPressed: _busy ? null : () => _onPage(step),
                  child: Text(context.l.tryAgain),
                ),
              ),
            ] else
              Text(context.l.appsCheckNeedsPhone(_app), key: const ValueKey('bridge-page-elsewhere'), style: muted),
          ],
          BridgeAsk_Cookies(:final url, :final script, :final fields) => [
            if (canSignInOnPage) ...[
              Text(context.l.signInOnAppsPage(_app), style: muted),
              const SizedBox(height: 8),
              FilledButton.icon(
                key: const ValueKey('bridge-open-page'),
                icon: const Icon(Icons.login_rounded, size: 18),
                label: Text(context.l.openSignInPage),
                onPressed: _busy ? null : () => _onPage(step),
              ),
              const SizedBox(height: 16),
              Text(context.l.orPasteFromABrowser, style: muted),
              const SizedBox(height: 8),
            ],
            Text(context.l.signInOnTheWebThenPaste(_app), style: muted),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: SelectableText(url, style: TextStyle(color: c.text)),
                ),
                TextButton(onPressed: () => openLink(context, url), child: Text(context.l.open)),
              ],
            ),
            if (script.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(context.l.signInScriptHelp, style: muted),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: const ValueKey('bridge-copy-script'),
                  icon: const Icon(Icons.content_copy_rounded, size: 18),
                  label: Text(context.l.copyTheScript),
                  onPressed: () => Clipboard.setData(ClipboardData(text: _consoleScript(script))),
                ),
              ),
            ],
            if (fields.where((f) => f.kind == 'cookie' && f.cookie.isNotEmpty).length > 1) ...[
              const SizedBox(height: 4),
              Text(context.l.pasteCurlIntoAnyBox(_siteOf(fields) ?? Uri.tryParse(url)?.host ?? url), style: muted),
            ],
            const SizedBox(height: 8),
            for (final f in fields) ...[
              TextField(
                key: ValueKey('bridge-field-${f.id}'),
                controller: _fields[f.id],
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: f.name,
                  helperText: switch ([
                    if (f.cookie.isNotEmpty) context.l.theCookieOnSite(f.cookie, f.cookieDomain),
                    if (_prefixOf(f.pattern) case final p?) context.l.startsWithText(p),
                  ]) {
                    [] => null,
                    final hints => hints.join('. '),
                  },
                  helperMaxLines: 3,
                ),
                onChanged: (text) => _spread(text, f),
                onSubmitted: (_) => _answer(step, fields),
              ),
              const SizedBox(height: 12),
            ],
          ],
          BridgeAsk_Show(:final kind, :final data, :final modules, :final width) => [
            if (kind == 'qr' && width > 0) ...[
              Center(
                child: StreamerHidden(
                  what: StreamerHides.links,
                  child: Container(
                    key: const ValueKey('bridge-qr'),
                    color: Colors.white,
                    padding: const EdgeInsets.all(12),
                    child: SizedBox.square(
                      dimension: 240,
                      child: CustomPaint(
                        painter: QrPainter(modules: modules, width: width),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(context.l.scanThisWithAppOnYourPhone(_app), style: muted, textAlign: TextAlign.center),
            ] else if (kind == 'code' || kind == 'emoji')
              Center(
                child: StreamerHidden(
                  what: StreamerHides.links,
                  child: SelectableText(
                    data,
                    style: TextStyle(color: c.text, fontSize: 28, letterSpacing: 4, fontFamily: 'monospace'),
                  ),
                ),
              )
            else
              const Center(child: CircularProgressIndicator()),
          ],
          BridgeAsk_Done() => [
            Row(
              children: [
                Icon(Icons.check_circle_rounded, color: c.online),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(context.l.signedInYourAppChatsAreComing(_app), style: TextStyle(color: c.text)),
                ),
              ],
            ),
          ],
          BridgeAsk_Unsupported() => [Text(context.l.miscordCantSignInThisWayYet, style: muted)],
        },
      ];
    }
    final fields = _fieldsOf(step);
    return AlertDialog(
      backgroundColor: c.sidebar,
      scrollable: true,
      title: Text(context.l.signInToApp(_app)),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...body,
            if (_error case final e?) ...[const SizedBox(height: 8), Text(e, style: TextStyle(color: c.mention))],
          ],
        ),
      ),
      actions: [
        if (!_done) TextButton(onPressed: _close, child: Text(context.l.cancel)),
        if (_done) FilledButton(onPressed: _close, child: Text(context.l.done)),
        if (step != null && fields != null && !_checkOnly(step))
          FilledButton(
            onPressed: _busy ? null : () => _answer(step, fields),
            child: _busy
                ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(context.l.next),
          ),
      ],
    );
  }
}

/// The cookies in what was pasted: a cURL command copied from a browser's
/// network tab (for a shell, or Windows' cmd), a `Cookie:` header, or
/// `name=value; name=value`. Empty when it's none of those.
@visibleForTesting
Map<String, String> cookiesIn(String text) {
  var t = text.trim();
  // cmd's copy escapes with ^.
  if (t.contains('^"')) t = t.replaceAllMapped(RegExp(r'\^(.)'), (m) => m[1]!);
  final line =
      RegExp(
        r"""(?:-H|--header)\s+\$?(['"])\s*cookie:\s*(.*?)\1""",
        caseSensitive: false,
        dotAll: true,
      ).firstMatch(t)?[2] ??
      RegExp(r"""(?:-b|--cookie)\s+\$?(['"])(.*?)\1""", dotAll: true).firstMatch(t)?[2] ??
      RegExp(r'^cookie:\s*(.*)$', caseSensitive: false, multiLine: true).firstMatch(t)?[1] ??
      (t.contains('=') && t.contains(';') && !t.contains('\n') ? t : null);
  if (line == null) return const {};
  return {
    for (final part in line.split(';'))
      if (part.indexOf('=') case final eq when eq > 0) part.substring(0, eq).trim(): part.substring(eq + 1).trim(),
  };
}
