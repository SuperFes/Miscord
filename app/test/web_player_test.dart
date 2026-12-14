import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/attachments.dart' show fitWidth;
import 'package:miscord/src/web_player.dart';

/// The platform's side, kept: what was asked of it, and a way to send
/// events back.
class _Pages extends WebPages {
  final calls = <String>[];
  void Function(WebPageEvent)? send;
  String? html;
  bool windowFullscreen = false;

  @override
  Future<bool> available() async => true;

  @override
  Future<WebPageHandle?> create(
    String html, {
    required Size size,
    required double scale,
    required void Function(WebPageEvent) onEvent,
  }) async {
    this.html = html;
    send = onEvent;
    calls.add('create ${size.width.round()}x${size.height.round()}');
    return (id: 7, texture: 3);
  }

  @override
  Future<void> resize(WebPageHandle page, Size size, double scale) async =>
      calls.add('resize ${size.width.round()}x${size.height.round()}');

  @override
  Future<void> pointer(
    WebPageHandle page,
    WebPointer kind,
    Offset at, {
    int button = 0,
    int buttons = 0,
    int modifiers = 0,
  }) async {
    if (kind != WebPointer.move) calls.add('${kind.name} $button at ${at.dx.round()},${at.dy.round()}');
  }

  @override
  Future<void> scroll(WebPageHandle page, Offset at, Offset delta, {int modifiers = 0}) async =>
      calls.add('scroll ${delta.dy.round()}');

  @override
  Future<void> key(WebPageHandle page, {required bool down, required int keyval, int modifiers = 0}) async =>
      calls.add('key ${down ? 'down' : 'up'} 0x${keyval.toRadixString(16)}');

  @override
  Future<void> focus(WebPageHandle page, bool on) async => calls.add('focus $on');

  @override
  Future<void> leaveFullscreen(WebPageHandle page) async => calls.add('leave fullscreen');

  @override
  Future<void> dispose(WebPageHandle page) async => calls.add('dispose ${page.id}');

  @override
  Future<void> setWindowFullscreen(bool on) async => windowFullscreen = on;
}

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  test('each site\'s own player, from the link its card has', () {
    expect(
      playerUrl('https://www.youtube.com/watch?v=jNQXAC9IVRw'),
      'https://www.youtube-nocookie.com/embed/jNQXAC9IVRw?autoplay=1&playsinline=1&rel=0',
    );
    expect(
      playerUrl('https://www.youtube.com/shorts/jNQXAC9IVRw'),
      startsWith('https://www.youtube-nocookie.com/embed/'),
    );
    expect(playerUrl('https://vimeo.com/1084537'), 'https://player.vimeo.com/video/1084537?autoplay=1&dnt=1');
    expect(
      playerUrl('https://www.tiktok.com/@scout2015/video/6718335390845095173'),
      'https://www.tiktok.com/player/v1/6718335390845095173?autoplay=1&rel=0',
    );
    expect(
      playerUrl('https://open.spotify.com/track/4cOdK2wGLETKBW3PvgPWqT'),
      'https://open.spotify.com/embed/track/4cOdK2wGLETKBW3PvgPWqT',
    );
    expect(
      playerUrl('https://soundcloud.com/forss/sets/soulhack'),
      'https://w.soundcloud.com/player/?url=https%3A%2F%2Fsoundcloud.com%2Fforss%2Fsets%2Fsoulhack&auto_play=true&visual=true',
    );
    expect(
      playerUrl('https://clips.twitch.tv/AwkwardHelplessSalamander-abc'),
      'https://clips.twitch.tv/embed?clip=AwkwardHelplessSalamander-abc&parent=miscord.me&autoplay=true',
    );
    expect(
      playerUrl('https://www.twitch.tv/videos/123456'),
      'https://player.twitch.tv/?video=123456&parent=miscord.me&autoplay=true',
    );
    expect(
      playerUrl('https://bandcamp.com/EmbeddedPlayer/v=2/album=1349219244/size=large/linkcol=0084B4/'),
      'https://bandcamp.com/EmbeddedPlayer/v=2/album=1349219244/size=large/bgcol=333333/linkcol=0f91ff/'
      'tracklist=false/artwork=small/transparent=true/',
    );
    expect(
      playerSize('https://bandcamp.com/EmbeddedPlayer/v=2/album=1/size=large/', const Size(320, 320)),
      const Size(350, 120),
    );
    expect(playerUrl('https://example.org/watch?v=jNQXAC9IVRw'), isNull);
    expect(playerUrl('https://www.youtube.com/watch?v=jNQXAC9IVRw&list=x'), isNull, reason: 'only the tidied form');
  });

  test('a player stays itself: links it would follow go to the browser', () {
    final opened = <String>[];
    bool go(String url, {bool main = true}) => playerMayGo(url, mainFrame: main, open: opened.add);
    expect(go('https://miscord.me/'), isTrue);
    expect(go('https://miscord.me/p3.html'), isTrue);
    expect(go('about:blank'), isTrue);
    expect(go('https://www.youtube.com/embed/x', main: false), isTrue, reason: 'the player itself, in its frame');
    expect(go('https://www.youtube.com/watch?v=x'), isFalse);
    expect(go('intent://evil'), isFalse);
    expect(opened, ['https://www.youtube.com/watch?v=x']);
  });

  test('players keep the picture\'s size, but Spotify\'s strips and lists and TikTok\'s upright one', () {
    const poster = Size(480, 270);
    expect(playerSize('https://www.youtube.com/watch?v=jNQXAC9IVRw', poster), poster);
    expect(playerSize('https://open.spotify.com/track/4cOdK2wGLETKBW3PvgPWqT', poster), const Size(480, 152));
    expect(playerSize('https://open.spotify.com/album/4cOdK2wGLETKBW3PvgPWqT', poster), const Size(480, 352));
    expect(playerSize('https://www.tiktok.com/@a/video/1', poster).height, 578);
  });

  test('the page is just the player, its address escaped', () {
    final page = playerPage('https://x.example/embed?a=1&b="2"', background: const Color(0xFF313338));
    expect(page, contains('src="https://x.example/embed?a=1&amp;b=&quot;2&quot;"'));
    expect(page, contains('background:#313338'));
    expect(page, contains('allowfullscreen'));
  });

  test('keys and buttons as WPE numbers them', () {
    KeyEvent down(LogicalKeyboardKey key, [String? character]) => KeyDownEvent(
      physicalKey: PhysicalKeyboardKey.keyA,
      logicalKey: key,
      character: character,
      timeStamp: Duration.zero,
    );
    expect(webKeyval(down(LogicalKeyboardKey.space, ' ')), 0x20);
    expect(webKeyval(down(LogicalKeyboardKey.escape)), 0xff1b);
    expect(webKeyval(down(LogicalKeyboardKey.arrowRight)), 0xff53);
    expect(webKeyval(down(LogicalKeyboardKey.f11)), 0xffc8);
    expect(webKeyval(down(LogicalKeyboardKey.keyK, 'K')), 0x4b);
    expect(webKeyval(down(LogicalKeyboardKey.keyK)), 0x6b);
    expect(webKeyval(down(LogicalKeyboardKey.keyA, 'é')), 0xe9);
    expect(webKeyval(down(LogicalKeyboardKey.keyA, 'ж')), 0x01000436);
    expect(webButton(kPrimaryButton), 1);
    expect(webButton(kMiddleMouseButton), 2);
    expect(webButton(kSecondaryButton), 3);
    expect(webButtons(kPrimaryButton | kSecondaryButton), 5);
    expect(webCursor('pointer'), SystemMouseCursors.click);
  });

  testWidgets('the player passes the pointer, keys and wheel on, and goes with its page', (tester) async {
    final pages = _Pages();
    final opened = <String>[];
    await tester.pumpWidget(
      _app(
        WebPlayer(
          player: 'https://player.vimeo.com/video/1?autoplay=1',
          size: const Size(400, 225),
          onOpenLink: opened.add,
          pages: pages,
        ),
      ),
    );
    await tester.pump();
    expect(pages.calls, ['create 400x225']);
    expect(pages.html, contains('https://player.vimeo.com/video/1?autoplay=1'));
    expect(find.byType(Texture), findsOneWidget);

    final at = tester.getTopLeft(find.byType(Texture)) + const Offset(200, 100);
    await tester.tapAt(at);
    await tester.pump();
    expect(pages.calls, containsAllInOrder(['focus true', 'down 1 at 200,100', 'up 1 at 200,100']));

    pages.calls.clear();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(pages.calls, ['key down 0x20', 'key up 0x20']);

    pages.calls.clear();
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(at));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 40)));
    expect(pages.calls, contains('scroll 40'));

    pages.send!(WebPageOpen('https://vimeo.com/1'));
    pages.send!(WebPageOpen('javascript:alert(1)'));
    expect(opened, ['https://vimeo.com/1']);

    await tester.pumpWidget(_app(const SizedBox()));
    expect(pages.calls.last, 'dispose 7');
  });

  testWidgets('its fullscreen fills the window, and Escape in the page brings it back', (tester) async {
    final pages = _Pages();
    await tester.pumpWidget(
      _app(
        WebPlayer(
          player: 'https://www.youtube-nocookie.com/embed/x',
          size: const Size(400, 225),
          onOpenLink: (_) {},
          pages: pages,
        ),
      ),
    );
    await tester.pump();
    pages.send!(WebPageFullscreen(true));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('web-player-fullscreen')), findsOneWidget);
    expect(pages.windowFullscreen, isTrue);
    expect(pages.calls, contains('resize 800x600'));

    // The page left fullscreen itself.
    pages.send!(WebPageFullscreen(false));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('web-player-fullscreen')), findsNothing);
    expect(pages.windowFullscreen, isFalse);
    expect(pages.calls, isNot(contains('leave fullscreen')), reason: 'the page knows already');
    expect(pages.calls, contains('resize 400x225'));

    // Gone some other way (the back button): the page is told.
    pages.send!(WebPageFullscreen(true));
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(pages.calls, contains('leave fullscreen'));
    expect(pages.windowFullscreen, isFalse);
  });

  testWidgets('our own button puts it full screen, and leaving brings it back', (tester) async {
    final pages = _Pages();
    final control = WebPlayerControl();
    addTearDown(control.dispose);
    await tester.pumpWidget(
      _app(
        WebPlayer(
          player: 'https://www.youtube-nocookie.com/embed/x',
          size: const Size(400, 225),
          onOpenLink: (_) {},
          control: control,
          pages: pages,
        ),
      ),
    );
    await tester.pump();
    expect(control.ready, isTrue);

    control.fullscreen();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('web-player-fullscreen')), findsOneWidget);
    expect(pages.windowFullscreen, isTrue);

    await tester.tap(find.byKey(const ValueKey('leave-fullscreen')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('web-player-fullscreen')), findsNothing);
    expect(pages.windowFullscreen, isFalse);
    expect(pages.calls, contains('resize 400x225'));

    control.fullscreen();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('web-player-fullscreen')), findsNothing, reason: 'Escape leaves too');

    await tester.pumpWidget(_app(const SizedBox()));
    expect(control.ready, isFalse);
  });

  test('a player sized for a desktop shrinks, keeping its shape, on a phone', () {
    expect(fitWidth(const Size(480, 270), 300), const Size(300, 168.75));
    expect(fitWidth(const Size(480, 270), 600), const Size(480, 270));
    expect(fitWidth(const Size(480, 270), double.infinity), const Size(480, 270));
  });
}
