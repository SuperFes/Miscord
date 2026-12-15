/// The official players of the sites that only allow their own (YouTube,
/// Vimeo, TikTok, Twitch, Spotify, SoundCloud, Bandcamp), played in place in a web page the
/// platform draws into a texture: WPE WebKit on Linux (linux/web). Where
/// there's none, the cards open the site instead.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'proxy.dart' show proxyInUse;
import 'theme.dart';
import 'web_player_platforms.dart';
import 'l10n.dart';

export 'web_player_platforms.dart' show MobileWebPlayer, WindowsWebPlayer, isPlayerPage, playerMayGo;

/// Lets what's around a player put it full screen with a button of ours,
/// whatever the site's own shows: some hide theirs in a small view, or
/// can't ask a phone's web view for it.
class WebPlayerControl extends ChangeNotifier {
  VoidCallback? _enter;

  /// Whether it can go full screen yet: the player has loaded.
  bool get ready => _enter != null;

  void fullscreen() => _enter?.call();

  /// For the player: how it goes full screen, once it can.
  void attach(VoidCallback? enter) {
    if (enter == _enter) return;
    _enter = enter;
    notifyListeners();
  }
}

/// A player full screen: [child] filling it, with a button that leaves
/// (there's no back button on iOS, and a page that has the keyboard keeps
/// Escape to itself) and Escape too, where the app gets it.
class FullscreenFrame extends StatefulWidget {
  const FullscreenFrame({super.key, required this.child, required this.onClose});

  final Widget child;
  final VoidCallback onClose;

  @override
  State<FullscreenFrame> createState() => _FullscreenFrameState();
}

class _FullscreenFrameState extends State<FullscreenFrame> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_key);
  }

  bool _key(KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.escape) return false;
    widget.onClose();
    return true;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_key);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.black,
    child: Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        SafeArea(
          child: Align(
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Material(
                color: Colors.black54,
                shape: const CircleBorder(),
                child: IconButton(
                  key: const ValueKey('leave-fullscreen'),
                  tooltip: context.l.leaveFullScreen,
                  icon: const Icon(Icons.fullscreen_exit_rounded, color: Colors.white),
                  onPressed: widget.onClose,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Where the player pages say they come from: the referrer the players
/// see, without which YouTube won't play.
const playerBase = 'https://miscord.me/';

final _youTube = RegExp(r'^https://www\.youtube\.com/(?:watch\?v=|shorts/)([A-Za-z0-9_-]{11})$');
final _vimeo = RegExp(r'^https://vimeo\.com/(\d{1,20})$');
final _tikTok = RegExp(r'^https://www\.tiktok\.com/@[^/]+/video/(\d{1,30})$');
final _spotify = RegExp(
  r'^https://open\.spotify\.com/(track|album|playlist|episode|show|artist)/([A-Za-z0-9]{10,40})$',
);
final _soundCloud = RegExp(r'^https://soundcloud\.com/[A-Za-z0-9_-]+/(?:sets/)?[A-Za-z0-9_-]+$');
final _twitchClip = RegExp(r'^https://clips\.twitch\.tv/([A-Za-z0-9_-]{1,100})$');
final _twitchVideo = RegExp(r'^https://www\.twitch\.tv/videos/(\d{1,20})$');
final _bandcamp = RegExp(r'^https://bandcamp\.com/EmbeddedPlayer/((?:v=2/)?(?:album|track)=\d{1,20})/');

/// The site's own player for a video or song, from the link its card has
/// (the core's tidied form of it); null for one it has none for.
String? playerUrl(String url) {
  if (_youTube.firstMatch(url) case final m?) {
    // The privacy-enhanced player: no cookies until it's played.
    return 'https://www.youtube-nocookie.com/embed/${m[1]}?autoplay=1&playsinline=1&rel=0';
  }
  if (_vimeo.firstMatch(url) case final m?) return 'https://player.vimeo.com/video/${m[1]}?autoplay=1&dnt=1';
  if (_tikTok.firstMatch(url) case final m?) return 'https://www.tiktok.com/player/v1/${m[1]}?autoplay=1&rel=0';
  if (_spotify.firstMatch(url) case final m?) return 'https://open.spotify.com/embed/${m[1]}/${m[2]}';
  // Twitch's players only play on the site they're told they're on.
  final parent = Uri.parse(playerBase).host;
  if (_twitchClip.firstMatch(url) case final m?) {
    return 'https://clips.twitch.tv/embed?clip=${m[1]}&parent=$parent&autoplay=true';
  }
  if (_twitchVideo.firstMatch(url) case final m?) {
    return 'https://player.twitch.tv/?video=${m[1]}&parent=$parent&autoplay=true';
  }
  if (_bandcamp.firstMatch(url) case final m?) {
    return 'https://bandcamp.com/EmbeddedPlayer/${m[1]}/size=large/bgcol=333333/linkcol=0f91ff/tracklist=false/artwork=small/transparent=true/';
  }
  if (_soundCloud.hasMatch(url)) {
    return 'https://w.soundcloud.com/player/?url=${Uri.encodeComponent(url)}&auto_play=true&visual=true';
  }
  return null;
}

/// How big the player for [url] is, where the picture on its card was
/// [poster]: the same, but for Spotify's players, which are a strip (a
/// song or episode) or a list, of their own heights; and TikTok's, upright.
Size playerSize(String url, Size poster) {
  if (_spotify.firstMatch(url) case final m?) {
    final strip = m[1] == 'track' || m[1] == 'episode';
    return Size(poster.width < 300 ? 300 : poster.width, strip ? 152 : 352);
  }
  if (_tikTok.hasMatch(url)) return Size(poster.height * 9 / 16 < 325 ? 325 : poster.height * 9 / 16, 578);
  // Bandcamp's large player with a small cover is a strip.
  if (_bandcamp.hasMatch(url)) return Size(poster.width < 350 ? 350 : poster.width, 120);
  return poster;
}

/// The page around a [player]: just it, filling the page, on [background].
String playerPage(String player, {required Color background}) {
  final color = (background.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
  final src = const HtmlEscape(HtmlEscapeMode.attribute).convert(player);
  return '<!doctype html><html><head><meta charset="utf-8">'
      '<meta name="referrer" content="strict-origin-when-cross-origin">'
      '<style>html,body{margin:0;height:100%;overflow:hidden;background:#$color}'
      'iframe{border:0;width:100%;height:100%;display:block}</style></head><body>'
      '<iframe src="$src" allow="autoplay; encrypted-media; fullscreen; picture-in-picture; clipboard-write" '
      'allowfullscreen></iframe></body></html>';
}

/// A page the platform draws: [id] is ours for it, [texture] Flutter's.
typedef WebPageHandle = ({int id, int texture});

/// What a page says: its pointer's look, wanting the screen, a link to
/// open in the browser, or its process gone.
sealed class WebPageEvent {}

class WebPageCursor extends WebPageEvent {
  WebPageCursor(this.name);
  final String name;
}

class WebPageFullscreen extends WebPageEvent {
  WebPageFullscreen(this.on);
  final bool on;
}

class WebPageOpen extends WebPageEvent {
  WebPageOpen(this.url);
  final String url;
}

class WebPageCrashed extends WebPageEvent {}

/// The platform's pages ("miscord/web"); a fake in tests.
class WebPages {
  const WebPages();

  static const _channel = MethodChannel('miscord/web');
  static const _window = MethodChannel('miscord/window');
  static Future<bool>? _available;
  static final _listeners = <int, void Function(WebPageEvent)>{};

  /// Whether the sites' players can play here: Android's and iOS's web
  /// views always; Windows with WebView2 (in Windows 10 and 11); Linux with
  /// WPE WebKit or Qt WebEngine.
  Future<bool> available() => _available ??= () async {
    final on = await _check();
    debugPrint('web player: ${on ? 'can' : 'can\'t'} play in place here');
    return on;
  }();

  Future<bool> _check() async {
    // They'd go around it.
    if (proxyInUse.on) return false;
    if (Platform.isAndroid || Platform.isIOS) return true;
    if (Platform.isWindows) return windowsWebViewAvailable();
    if (!Platform.isLinux) return false;
    try {
      _channel.setMethodCallHandler(_event);
      return await _channel.invokeMethod<bool>('available') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException catch (e) {
      debugPrint('web player: $e');
      return false;
    }
  }

  static Future<void> _event(MethodCall call) async {
    if (call.method != 'event') return;
    final args = (call.arguments as Map).cast<String, Object?>();
    final listener = _listeners[args['id']];
    if (listener == null) return;
    final event = switch (args['kind']) {
      'cursor' => WebPageCursor(args['name'] as String? ?? 'default'),
      'fullscreen' => WebPageFullscreen(args['on'] == true),
      'open' => WebPageOpen(args['url'] as String? ?? ''),
      'crashed' => WebPageCrashed(),
      _ => null,
    };
    if (event != null) listener(event);
  }

  Future<WebPageHandle?> create(
    String html, {
    required Size size,
    required double scale,
    required void Function(WebPageEvent) onEvent,
  }) async {
    try {
      final made = await _channel.invokeMapMethod<String, Object?>('create', {
        'html': html,
        'base': playerBase,
        'width': size.width.round(),
        'height': size.height.round(),
        'scale': scale,
      });
      if (made == null) return null;
      final id = made['id']! as int;
      _listeners[id] = onEvent;
      return (id: id, texture: made['texture']! as int);
    } on PlatformException catch (e) {
      debugPrint('web: $e');
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> _call(String method, WebPageHandle page, [Map<String, Object?> args = const {}]) async {
    try {
      await _channel.invokeMethod<void>(method, {'id': page.id, ...args});
    } on PlatformException catch (e) {
      debugPrint('web: $e');
    } on MissingPluginException {
      return;
    }
  }

  Future<void> resize(WebPageHandle page, Size size, double scale) =>
      _call('resize', page, {'width': size.width.round(), 'height': size.height.round(), 'scale': scale});

  Future<void> pointer(
    WebPageHandle page,
    WebPointer kind,
    Offset at, {
    int button = 0,
    int buttons = 0,
    int modifiers = 0,
  }) => _call('pointer', page, {
    'kind': kind.index,
    'x': at.dx,
    'y': at.dy,
    'button': button,
    'buttons': buttons,
    'modifiers': modifiers,
  });

  Future<void> scroll(WebPageHandle page, Offset at, Offset delta, {int modifiers = 0}) => _call('scroll', page, {
    'x': at.dx,
    'y': at.dy,
    'dx': delta.dx,
    'dy': delta.dy,
    'precise': true,
    'modifiers': modifiers,
  });

  Future<void> key(WebPageHandle page, {required bool down, required int keyval, int modifiers = 0}) =>
      _call('key', page, {'down': down, 'keyval': keyval, 'modifiers': modifiers});

  Future<void> focus(WebPageHandle page, bool on) => _call('focus', page, {'on': on});

  Future<void> leaveFullscreen(WebPageHandle page) => _call('leaveFullscreen', page);

  Future<void> dispose(WebPageHandle page) async {
    _listeners.remove(page.id);
    await _call('dispose', page);
  }

  /// The window itself filling the screen, for a player's fullscreen.
  Future<void> setWindowFullscreen(bool on) async {
    try {
      await _window.invokeMethod<void>('setFullscreen', on);
    } on PlatformException catch (e) {
      debugPrint('web: $e');
    } on MissingPluginException {
      return;
    }
  }
}

/// Pointer events, in the order the platform numbers them.
enum WebPointer { move, down, up, enter, leave }

/// Pointer buttons as the platform numbers them: 1 primary, 2 middle, 3
/// secondary; and the held ones as bits 1, 2 and 4.
int webButton(int flutterButtons) => switch (flutterButtons) {
  _ when flutterButtons & kPrimaryButton != 0 => 1,
  _ when flutterButtons & kMiddleMouseButton != 0 => 2,
  _ when flutterButtons & kSecondaryButton != 0 => 3,
  _ => 0,
};

int webButtons(int flutterButtons) =>
    (flutterButtons & kPrimaryButton != 0 ? 1 : 0) |
    (flutterButtons & kMiddleMouseButton != 0 ? 2 : 0) |
    (flutterButtons & kSecondaryButton != 0 ? 4 : 0);

/// The keyboard's modifiers as the platform has them: Control 1, Shift 2,
/// Alt 4, Meta 8.
int webModifiers(HardwareKeyboard keyboard) =>
    (keyboard.isControlPressed ? 1 : 0) |
    (keyboard.isShiftPressed ? 2 : 0) |
    (keyboard.isAltPressed ? 4 : 0) |
    (keyboard.isMetaPressed ? 8 : 0);

final _keysyms = <LogicalKeyboardKey, int>{
  LogicalKeyboardKey.enter: 0xff0d,
  LogicalKeyboardKey.numpadEnter: 0xff8d,
  LogicalKeyboardKey.escape: 0xff1b,
  LogicalKeyboardKey.backspace: 0xff08,
  LogicalKeyboardKey.tab: 0xff09,
  LogicalKeyboardKey.delete: 0xffff,
  LogicalKeyboardKey.home: 0xff50,
  LogicalKeyboardKey.arrowLeft: 0xff51,
  LogicalKeyboardKey.arrowUp: 0xff52,
  LogicalKeyboardKey.arrowRight: 0xff53,
  LogicalKeyboardKey.arrowDown: 0xff54,
  LogicalKeyboardKey.pageUp: 0xff55,
  LogicalKeyboardKey.pageDown: 0xff56,
  LogicalKeyboardKey.end: 0xff57,
  LogicalKeyboardKey.space: 0x20,
  LogicalKeyboardKey.shiftLeft: 0xffe1,
  LogicalKeyboardKey.shiftRight: 0xffe2,
  LogicalKeyboardKey.controlLeft: 0xffe3,
  LogicalKeyboardKey.controlRight: 0xffe4,
  LogicalKeyboardKey.altLeft: 0xffe9,
  LogicalKeyboardKey.altRight: 0xffea,
  LogicalKeyboardKey.metaLeft: 0xffeb,
  LogicalKeyboardKey.metaRight: 0xffec,
  for (var i = 0; i < 12; i++) LogicalKeyboardKey.findKeyByKeyId(LogicalKeyboardKey.f1.keyId + i)!: 0xffbe + i,
};

/// The X keysym for a key, as WPE wants it; null for one it has none for.
/// Typed characters are Latin-1 as they are, the rest of Unicode above
/// 0x01000000.
int? webKeyval(KeyEvent event) {
  if (_keysyms[event.logicalKey] case final sym?) return sym;
  final typed = event.character;
  final code = typed != null && typed.runes.length == 1 ? typed.runes.single : null;
  final id = code ?? (event.logicalKey.keyId <= 0x10ffff ? event.logicalKey.keyId : null);
  if (id == null || id < 0x20) return null;
  return id <= 0xff ? id : 0x01000000 | id;
}

/// The pointer's look over a page, from the CSS name WebKit gives.
MouseCursor webCursor(String name) => switch (name) {
  'pointer' || 'hand' => SystemMouseCursors.click,
  'text' => SystemMouseCursors.text,
  'move' => SystemMouseCursors.move,
  'grab' => SystemMouseCursors.grab,
  'grabbing' => SystemMouseCursors.grabbing,
  'not-allowed' => SystemMouseCursors.forbidden,
  'wait' || 'progress' => SystemMouseCursors.wait,
  'ew-resize' || 'col-resize' => SystemMouseCursors.resizeLeftRight,
  'ns-resize' || 'row-resize' => SystemMouseCursors.resizeUpDown,
  'none' => SystemMouseCursors.none,
  _ => SystemMouseCursors.basic,
};

/// A site's own [player] (from [playerUrl]), [size] logical pixels,
/// playing from the moment it's shown. Links it would follow go to
/// [onOpenLink]; its fullscreen button fills the window, then the screen.
/// Drawn by the platform's web view: Android's or iOS's, WebView2 on
/// Windows, and on Linux a page drawn off screen into a texture.
class WebPlayer extends StatelessWidget {
  const WebPlayer({
    super.key,
    required this.player,
    required this.size,
    required this.onOpenLink,
    this.control,
    this.pages = const WebPages(),
  });

  final String player;
  final Size size;
  final void Function(String url) onOpenLink;

  /// For a full-screen button of ours.
  final WebPlayerControl? control;

  /// Linux's pages; a fake in tests.
  final WebPages pages;

  @override
  Widget build(BuildContext context) {
    final page = playerPage(player, background: context.colors.chat);
    if (Platform.isAndroid || Platform.isIOS) {
      return MobileWebPlayer(page: page, size: size, onOpenLink: onOpenLink, control: control);
    }
    if (Platform.isWindows) {
      return WindowsWebPlayer(page: page, size: size, onOpenLink: onOpenLink, control: control);
    }
    return _TexturePlayer(player: player, size: size, onOpenLink: onOpenLink, pages: pages, control: control);
  }
}

/// Linux's: a page drawn off screen (linux/web) into a texture, with the
/// pointer and keys passed on.
class _TexturePlayer extends StatefulWidget {
  const _TexturePlayer({
    required this.player,
    required this.size,
    required this.onOpenLink,
    required this.pages,
    this.control,
  });

  final String player;
  final Size size;
  final void Function(String url) onOpenLink;
  final WebPages pages;
  final WebPlayerControl? control;

  @override
  State<_TexturePlayer> createState() => _TexturePlayerState();
}

class _TexturePlayerState extends State<_TexturePlayer> {
  WebPageHandle? _page;
  bool _started = false;
  bool _crashed = false;
  bool _gone = false;
  final _cursor = ValueNotifier<MouseCursor>(SystemMouseCursors.basic);
  NavigatorState? _navigator;
  Route<void>? _fullscreen;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _navigator = Navigator.maybeOf(context);
    if (_started) return;
    _started = true;
    final background = context.colors.chat;
    widget.pages
        .create(
          playerPage(widget.player, background: background),
          size: widget.size,
          scale: MediaQuery.devicePixelRatioOf(context),
          onEvent: _onEvent,
        )
        .then((page) {
          if (page == null) return;
          if (_gone) {
            widget.pages.dispose(page);
          } else {
            setState(() => _page = page);
            widget.control?.attach(_enterFullscreen);
          }
        });
  }

  @override
  void didUpdateWidget(_TexturePlayer old) {
    super.didUpdateWidget(old);
    if (old.size != widget.size && _fullscreen == null) _resize(widget.size);
  }

  void _resize(Size size) {
    if (_page case final page?) widget.pages.resize(page, size, MediaQuery.devicePixelRatioOf(context));
  }

  void _onEvent(WebPageEvent event) {
    if (!mounted) return;
    switch (event) {
      case WebPageCursor(:final name):
        _cursor.value = webCursor(name);
      case WebPageOpen(:final url):
        if (url.startsWith('https://')) widget.onOpenLink(url);
      case WebPageCrashed():
        setState(() => _crashed = true);
      case WebPageFullscreen(:final on):
        on ? _enterFullscreen() : _leftFullscreen();
    }
  }

  void _enterFullscreen() {
    final page = _page;
    final navigator = _navigator;
    if (page == null || navigator == null || _fullscreen != null) return;
    final route = PageRouteBuilder<void>(
      opaque: true,
      pageBuilder: (context, _, _) => FullscreenFrame(
        onClose: () => navigator.maybePop(),
        child: _PageSurface(
          key: const ValueKey('web-player-fullscreen'),
          pages: widget.pages,
          page: page,
          cursor: _cursor,
          autofocus: true,
          onSize: (size) => widget.pages.resize(page, size, MediaQuery.devicePixelRatioOf(context)),
        ),
      ),
    );
    _fullscreen = route;
    widget.pages.setWindowFullscreen(true);
    navigator.push(route).then((_) {
      // Gone by Escape in the page, or by the route going some other way.
      if (_fullscreen == route) {
        _fullscreen = null;
        widget.pages.leaveFullscreen(page);
      }
      widget.pages.setWindowFullscreen(false);
      if (mounted) _resize(widget.size);
    });
  }

  void _leftFullscreen() {
    final route = _fullscreen;
    if (route == null) return;
    _fullscreen = null;
    if (route.isActive) _navigator?.removeRoute(route);
  }

  @override
  void dispose() {
    _gone = true;
    widget.control?.attach(null);
    if (_fullscreen case final route? when route.isActive) _navigator?.removeRoute(route);
    if (_page case final page?) widget.pages.dispose(page);
    _cursor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final page = _page;
    return SizedBox.fromSize(
      size: widget.size,
      child: switch (page) {
        _ when _crashed => const Center(child: Icon(Icons.broken_image_outlined)),
        null => const Center(child: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))),
        final page => _PageSurface(
          key: const ValueKey('web-player'),
          pages: widget.pages,
          page: page,
          cursor: _cursor,
          autofocus: false,
        ),
      },
    );
  }
}

/// A page's texture, with the pointer and keys over it passed to the page.
class _PageSurface extends StatefulWidget {
  const _PageSurface({
    super.key,
    required this.pages,
    required this.page,
    required this.cursor,
    required this.autofocus,
    this.onSize,
  });

  final WebPages pages;
  final WebPageHandle page;
  final ValueNotifier<MouseCursor> cursor;
  final bool autofocus;

  /// The space it's given, as that changes, where the page fills it.
  final ValueChanged<Size>? onSize;

  @override
  State<_PageSurface> createState() => _PageSurfaceState();
}

class _PageSurfaceState extends State<_PageSurface> {
  final _focus = FocusNode(debugLabel: 'web page');
  Size? _size;

  /// The button pressed, which an up event no longer says.
  int _held = 0;

  /// Whether the page was last told it has the keyboard.
  bool _focused = false;

  void _setFocus(bool on) {
    if (on == _focused) return;
    _focused = on;
    widget.pages.focus(widget.page, on);
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  int get _modifiers => webModifiers(HardwareKeyboard.instance);

  void _pointer(WebPointer kind, PointerEvent e, {int button = 0}) => widget.pages.pointer(
    widget.page,
    kind,
    e.localPosition,
    button: button,
    buttons: webButtons(e.buttons),
    modifiers: _modifiers,
  );

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    final keyval = webKeyval(e);
    if (keyval == null) return KeyEventResult.ignored;
    widget.pages.key(widget.page, down: e is! KeyUpEvent, keyval: keyval, modifiers: _modifiers);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        if (widget.onSize != null && size != _size && size.isFinite) {
          _size = size;
          WidgetsBinding.instance.addPostFrameCallback((_) => widget.onSize?.call(size));
        }
        return Focus(
          focusNode: _focus,
          autofocus: widget.autofocus,
          onFocusChange: _setFocus,
          onKeyEvent: _key,
          child: ValueListenableBuilder<MouseCursor>(
            valueListenable: widget.cursor,
            builder: (context, cursor, child) => MouseRegion(
              cursor: cursor,
              onEnter: (e) => _pointer(WebPointer.enter, e),
              onExit: (e) => _pointer(WebPointer.leave, e),
              onHover: (e) => _pointer(WebPointer.move, e),
              child: child,
            ),
            child: Listener(
              onPointerDown: (e) {
                // The page has the keyboard before the press lands.
                _focus.requestFocus();
                _setFocus(true);
                _held = webButton(e.buttons);
                _pointer(WebPointer.down, e, button: _held);
              },
              onPointerMove: (e) => _pointer(WebPointer.move, e),
              onPointerUp: (e) => _pointer(WebPointer.up, e, button: _held),
              onPointerCancel: (e) => _pointer(WebPointer.up, e, button: _held),
              onPointerSignal: (e) {
                if (e is PointerScrollEvent) {
                  GestureBinding.instance.pointerSignalResolver.register(e, (_) {
                    widget.pages.scroll(widget.page, e.localPosition, e.scrollDelta, modifiers: _modifiers);
                  });
                }
              },
              onPointerPanZoomUpdate: (e) =>
                  widget.pages.scroll(widget.page, e.localPosition, -e.localPanDelta, modifiers: _modifiers),
              child: Texture(textureId: widget.page.texture, filterQuality: FilterQuality.medium),
            ),
          ),
        );
      },
    );
  }
}
