/// The sites' own players in the platforms' web views: Android's WebView and
/// iOS's WKWebView (webview_flutter), and WebView2 on Windows
/// (webview_windows). Linux's, drawn off screen, is in web_player.dart.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';
import 'package:webview_windows/webview_windows.dart' as win;

import 'theme.dart';
import 'web_player.dart' show FullscreenFrame, WebPlayerControl, playerBase;

/// Whether a main-frame address is the player's own page, which loads; any
/// other the player would go to opens in the browser instead.
bool isPlayerPage(String url) =>
    url.startsWith(playerBase) || url == 'about:blank' || url.startsWith('data:') || url.startsWith('about:srcdoc');

/// Whether a player may go to [url]: frames inside it may go anywhere, the
/// page itself only to its own page; anywhere else, an https link is
/// handed to [open] for the browser.
bool playerMayGo(String url, {required bool mainFrame, required void Function(String url) open}) {
  if (!mainFrame || isPlayerPage(url)) return true;
  debugPrint('web player: kept from going to ${Uri.tryParse(url)?.host ?? 'elsewhere'}; it opens in the browser');
  if (url.startsWith('https://')) open(url);
  return false;
}

/// A route over everything, black, for a player's fullscreen, with a
/// button to leave it.
Route<void> _fullscreenRoute(WidgetBuilder builder, {VoidCallback? onClose}) => PageRouteBuilder<void>(
  opaque: true,
  transitionDuration: Duration.zero,
  reverseTransitionDuration: Duration.zero,
  pageBuilder: (context, _, _) =>
      FullscreenFrame(onClose: onClose ?? () => Navigator.of(context).maybePop(), child: builder(context)),
);

// --- Android and iOS.

/// [page] (playerPage's) in Android's or iOS's web view, as if from
/// [playerBase], so the players see the referrer they want.
class MobileWebPlayer extends StatefulWidget {
  const MobileWebPlayer({super.key, required this.page, required this.size, required this.onOpenLink, this.control});

  final String page;
  final Size size;
  final void Function(String url) onOpenLink;
  final WebPlayerControl? control;

  @override
  State<MobileWebPlayer> createState() => _MobileWebPlayerState();
}

class _MobileWebPlayerState extends State<MobileWebPlayer> {
  late final WebViewController _controller;
  NavigatorState? _navigator;
  Route<void>? _fullscreen;

  /// The view, moved whole (not made again) between the message and our
  /// full screen, so the video plays on where it was.
  final _view = GlobalKey(debugLabel: 'mobile-web-player');

  /// Shown in our full screen (from our button) rather than in place.
  final _ours = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    final PlatformWebViewControllerCreationParams params = Platform.isIOS
        // Inline, and starting without a tap: play was pressed on the card.
        ? WebKitWebViewControllerCreationParams(
            allowsInlineMediaPlayback: true,
            mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
          )
        : const PlatformWebViewControllerCreationParams();
    _controller = WebViewController.fromPlatformCreationParams(params)
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(onNavigationRequest: _navigation));
    final platform = _controller.platform;
    if (platform is AndroidWebViewController) {
      platform.setMediaPlaybackRequiresUserGesture(false);
      platform.setCustomWidgetCallbacks(onShowCustomWidget: _enterFullscreen, onHideCustomWidget: _leftFullscreen);
    }
    widget.control?.attach(_enterOurs);
  }

  Widget _webView() => WebViewWidget(key: _view, controller: _controller);

  /// Our full screen: the same view over everything, turned to suit the
  /// video's shape, the system's bars out of the way.
  void _enterOurs() {
    final navigator = _navigator;
    if (navigator == null || _fullscreen != null) return;
    late final Route<void> route;
    route = _fullscreenRoute(
      (_) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _leaveOurs(route);
        },
        child: ValueListenableBuilder(
          valueListenable: _ours,
          builder: (_, ours, _) => ours ? _webView() : const SizedBox.expand(),
        ),
      ),
      onClose: () => _leaveOurs(route),
    );
    _fullscreen = route;
    _ours.value = true;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    if (widget.size.width > widget.size.height) {
      SystemChrome.setPreferredOrientations(const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    }
    navigator.push(route);
  }

  /// The view back in place first, then the route gone: it's never without
  /// somewhere to be.
  void _leaveOurs(Route<void> route) {
    if (_fullscreen != route) return;
    _fullscreen = null;
    _ours.value = false;
    SystemChrome.setPreferredOrientations(const []);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route.isActive) _navigator?.removeRoute(route);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _navigator = Navigator.maybeOf(context);
    if (_started) return;
    _started = true;
    _controller.setBackgroundColor(context.colors.chat);
    _load();
  }

  Future<void> _load() async {
    // Nothing carries from one play to the next, as on the desktops.
    try {
      await WebViewCookieManager().clearCookies();
    } catch (e) {
      debugPrint('web player: $e');
    }
    if (mounted) await _controller.loadHtmlString(widget.page, baseUrl: playerBase);
  }

  bool _started = false;

  /// The page stays the player: anywhere else it would go (its title, a
  /// link in a new window) opens in the browser.
  NavigationDecision _navigation(NavigationRequest request) =>
      playerMayGo(request.url, mainFrame: request.isMainFrame, open: widget.onOpenLink)
      ? NavigationDecision.navigate
      : NavigationDecision.prevent;

  /// Android's fullscreen: the player's own view, over everything, with
  /// the system's bars out of the way.
  void _enterFullscreen(Widget view, void Function() hidden) {
    final navigator = _navigator;
    if (navigator == null || _fullscreen != null) return;
    final route = _fullscreenRoute((_) => view);
    _fullscreen = route;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    navigator.push(route).then((_) {
      // Gone by the back button: the view is told.
      if (_fullscreen == route) {
        _fullscreen = null;
        hidden();
      }
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    });
  }

  void _leftFullscreen() {
    final route = _fullscreen;
    _fullscreen = null;
    if (route != null && route.isActive) _navigator?.removeRoute(route);
  }

  @override
  void dispose() {
    widget.control?.attach(null);
    if (_fullscreen case final route? when _ours.value) {
      _fullscreen = null;
      SystemChrome.setPreferredOrientations(const []);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      if (route.isActive) _navigator?.removeRoute(route);
    }
    _leftFullscreen();
    _ours.dispose();
    // Stops the sound now, rather than whenever the view goes.
    _controller.loadRequest(Uri.parse('about:blank'));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: widget.size,
    child: ValueListenableBuilder(
      valueListenable: _ours,
      builder: (_, ours, _) => ours ? const ColoredBox(color: Colors.black) : _webView(),
    ),
  );
}

// --- Windows.

/// Whether WebView2 is on this Windows (Windows 10 and 11 have it).
Future<bool> windowsWebViewAvailable() async {
  try {
    return await win.WebviewController.getWebViewVersion() != null;
  } on MissingPluginException {
    return false;
  } on PlatformException {
    return false;
  }
}

/// Where the player pages are written, served to WebView2 as
/// `https://miscord.me/`: a page loaded from a string has no address, and
/// so no referrer for YouTube.
Future<Directory>? _windowsPages;
int _nextWindowsPage = 0;

Future<Directory> _windowsSetUp() => _windowsPages ??= () async {
  final support = await getApplicationSupportDirectory();
  // Once for all of them: its data kept with ours rather than beside the
  // program, and players starting without a tap.
  await win.WebviewController.initializeEnvironment(
    userDataPath: '${support.path}${Platform.pathSeparator}webview',
    additionalArguments: '--autoplay-policy=no-user-gesture-required',
  );
  final pages = Directory('${support.path}${Platform.pathSeparator}players');
  if (await pages.exists()) await pages.delete(recursive: true);
  return pages.create(recursive: true);
}();

/// [page] in WebView2, drawn into a texture.
class WindowsWebPlayer extends StatefulWidget {
  const WindowsWebPlayer({super.key, required this.page, required this.size, required this.onOpenLink, this.control});

  final String page;
  final Size size;
  final void Function(String url) onOpenLink;
  final WebPlayerControl? control;

  @override
  State<WindowsWebPlayer> createState() => _WindowsWebPlayerState();
}

class _WindowsWebPlayerState extends State<WindowsWebPlayer> {
  final _controller = win.WebviewController();
  final _subscriptions = <StreamSubscription<Object?>>[];
  bool _ready = false;
  bool _failed = false;
  bool _gone = false;
  File? _file;
  String? _address;
  NavigatorState? _navigator;
  Route<void>? _fullscreen;
  static const _host = 'miscord.me';

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _navigator = Navigator.maybeOf(context);
  }

  Future<void> _start() async {
    try {
      final pages = await _windowsSetUp();
      final name = 'p${_nextWindowsPage++}.html';
      final file = File('${pages.path}${Platform.pathSeparator}$name');
      await file.writeAsString(widget.page);
      _file = file;
      final address = '$playerBase$name';
      _address = address;
      await _controller.initialize();
      if (_gone) return;
      await _controller.setPopupWindowPolicy(win.WebviewPopupWindowPolicy.sameWindow);
      await _controller.clearCookies();
      await _controller.addVirtualHostNameMapping(_host, pages.path, win.WebviewHostResourceAccessKind.allow);
      if (mounted) await _controller.setBackgroundColor(context.colors.chat);
      _subscriptions
        ..add(_controller.url.listen(_onUrl))
        ..add(_controller.containsFullScreenElementChanged.listen((on) => on ? _enterFullscreen() : _leftFullscreen()));
      await _controller.loadUrl(address);
      if (mounted) {
        setState(() => _ready = true);
        widget.control?.attach(_enterFullscreen);
      }
    } catch (e) {
      debugPrint('web player: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  /// The page stays the player: a link it followed (popups come here too)
  /// opens in the browser, and the player comes back.
  void _onUrl(String url) {
    final address = _address;
    if (address == null || playerMayGo(url, mainFrame: true, open: widget.onOpenLink)) return;
    _controller.loadUrl(address);
  }

  void _enterFullscreen() {
    final navigator = _navigator;
    if (navigator == null || _fullscreen != null) return;
    final route = _fullscreenRoute((_) => win.Webview(_controller));
    setState(() => _fullscreen = route);
    navigator.push(route).then((_) {
      // Gone by Escape outside the page, or some other way: so is its
      // fullscreen.
      if (_fullscreen == route) _controller.executeScript('document.fullscreenElement && document.exitFullscreen()');
      if (mounted) setState(() => _fullscreen = null);
    });
  }

  void _leftFullscreen() {
    final route = _fullscreen;
    if (route == null) return;
    setState(() => _fullscreen = null);
    if (route.isActive) _navigator?.removeRoute(route);
  }

  @override
  void dispose() {
    _gone = true;
    widget.control?.attach(null);
    final route = _fullscreen;
    if (route != null && route.isActive) _navigator?.removeRoute(route);
    for (final s in _subscriptions) {
      s.cancel();
    }
    _controller.dispose();
    _file?.delete().ignore();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.fromSize(
    size: widget.size,
    child: switch (_ready) {
      _ when _failed => const Center(child: Icon(Icons.broken_image_outlined)),
      // Drawn in the fullscreen route meanwhile: one view, one place.
      _ when _fullscreen != null => const ColoredBox(color: Colors.black),
      false => const Center(child: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))),
      true => KeyedSubtree(key: const ValueKey('windows-web-player'), child: win.Webview(_controller)),
    },
  );
}
