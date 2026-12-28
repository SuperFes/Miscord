import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/call_window.dart';
import 'package:miscord/src/rust/api/calls.dart';
import 'package:miscord/src/rust/api/screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/voice.dart';
import 'package:miscord/src/call_platform.dart';
import 'package:miscord/src/widgets/call_stage.dart';
import 'package:miscord/src/widgets/clip_dialog.dart';
import 'package:miscord/src/widgets/call_video.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Backend extends Fake implements VoiceBackend {
  @override
  void setGoLive(GoLive goLive) {}

  /// Hands and reactions' sounds.
  @override
  void playSound(Int16List samples, int rate) => log.add('sound');

  final state = StreamController<CallState>();
  final sizes = <String, StreamController<VideoSize>>{};
  final log = <String>[];

  @override
  Stream<CallState> join(
    String roomId,
    VoiceSettings settings, {
    required bool muted,
    required bool deafened,
    required List<PersonVolume> people,
    bool video = false,
    bool alongside = false,
  }) => state.stream;

  @override
  Stream<VideoSize> showVideo(BigInt view, String trackSid) {
    log.add('show $trackSid on $view');
    return (sizes[trackSid] = StreamController<VideoSize>()).stream;
  }

  @override
  void hideVideo(BigInt view) => log.add('hide $view');

  @override
  void videoShownAt(BigInt view, int height) => log.add('shown $height tall on $view');

  @override
  Stream<VideoSize> showCamera(BigInt view) {
    log.add('show own camera on $view');
    return (sizes['own'] = StreamController<VideoSize>()).stream;
  }

  String? cameraFails;

  @override
  Future<void> startCamera(String? id) async {
    if (cameraFails case final reason?) throw reason;
    log.add('film');
  }

  @override
  void stopCamera() => log.add('stop filming');

  @override
  Future<void> setHand(bool raised) async => log.add('hand $raised');

  @override
  Future<void> setSpeaker(String userId, bool speaking) async => log.add('speaker $userId $speaking');

  @override
  Future<bool> react(String emoji, String name) async {
    log.add('react $emoji $name');
    return true;
  }

  @override
  Future<void> setCamera(bool on) async => log.add('send camera $on');

  final screen = StreamController<ScreenEvent>();

  @override
  Stream<ScreenEvent> captureScreen({ShareSource? source}) => screen.stream;

  @override
  void stopCapturingScreen() => log.add('stop capturing');

  @override
  Stream<VideoSize> showScreen(BigInt view) {
    log.add('show own screen on $view');
    return (sizes['own screen'] = StreamController<VideoSize>()).stream;
  }

  @override
  Future<void> setScreen(bool on) async => log.add('share screen $on');

  @override
  void setPerson(PersonVolume person) => log.add('person ${person.userId} screen ${person.screenVolume}');

  @override
  Future<void> listenTo(List<String> roomIds) async {}

  @override
  Future<void> leave() async => log.add('leave');

  @override
  void setMuted(bool muted) => log.add('muted $muted');

  @override
  Future<void> setSettings(VoiceSettings settings) async => log.add('clips ${settings.clips}');

  bool clipFails = false;

  @override
  Future<Uint8List> clipStream(String participant) async {
    log.add('clip $participant');
    if (clipFails) throw "There's nothing to clip yet: give the stream a moment.";
    return Uint8List(2048);
  }

  @override
  Future<void> postClip(String roomId, Uint8List clip, String name) async =>
      log.add('post ${clip.length} bytes in $roomId as ${name.startsWith('Clip ') && name.endsWith('.mp4')}');
}

class _Textures extends VideoTextures {
  final log = <String>[];
  int _made = 0;

  @override
  Future<VideoTexture?> create() async {
    _made++;
    log.add('create $_made');
    return (texture: 100 + _made, view: _made, key: _made);
  }

  @override
  Future<void> resize(VideoTexture texture, int width, int height) async =>
      log.add('resize ${texture.key} ${width}x$height');

  @override
  Future<void> dispose(VideoTexture texture) async => log.add('dispose ${texture.key}');
}

CallState _call(List<CallVideo> videos) => CallState(
  roomId: '!voice',
  phase: CallPhase.connected,
  encrypted: true,
  audio: true,
  muted: false,
  deafened: false,
  speaking: false,
  speakingOnly: false,
  participants: [
    for (final userId in {for (final v in videos) v.userId})
      CallParticipant(userId: userId, participant: '$userId:D', speaking: false, muted: false),
  ],
  videos: videos,
  camera: false,
  screen: false,
  hands: const [],
  reactions: const [],
  handRaised: false,
);

const _camera = CallVideo(
  userId: '@ann:x',
  participant: '@ann:x:A',
  trackSid: 'TR_cam',
  screen: false,
  unencrypted: false,
);
const _screen = CallVideo(
  userId: '@bo:x',
  participant: '@bo:x:B',
  trackSid: 'TR_screen',
  screen: true,
  unencrypted: false,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('shrunk into picture-in-picture, only the screen being shared shows, filling it', (tester) async {
    final backend = _Backend();
    final textures = _Textures();
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    voice.join('!voice');
    backend.state.add(_call([_camera, _screen]));
    tester.view.physicalSize = const Size(480, 270);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: ListenableBuilder(
          listenable: voice,
          builder: (context, _) =>
              CallStage(voice: voice, roomId: '!voice', textures: textures, pictureInPicture: true),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(backend.log, ['show TR_screen on 1'], reason: 'the screen, not the camera beside it');
    expect(find.text('bo\'s screen'), findsOneWidget);
    expect(find.text('ann'), findsNothing);
  });

  testWidgets('shared cameras and screens get a texture each, drawn upright at their own shape', (tester) async {
    final backend = _Backend();
    final textures = _Textures();
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    voice.join('!voice');
    backend.state.add(_call([_camera, _screen]));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SizedBox(
            width: 800,
            child: ListenableBuilder(
              listenable: voice,
              builder: (context, _) => CallStage(voice: voice, roomId: '!voice', textures: textures),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(textures.log, ['create 1', 'create 2']);
    expect(backend.log, unorderedEquals(['show TR_cam on 1', 'show TR_screen on 2']));
    expect(find.byType(Texture), findsNothing, reason: 'no frame yet');
    expect(find.text('bo\'s screen'), findsOneWidget);
    expect(find.text('ann'), findsOneWidget, reason: 'her camera, named');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('screen:@bo:x:TR_screen')),
        matching: find.byIcon(Icons.screen_share_rounded),
      ),
      findsOneWidget,
    );

    // A phone's camera, sideways: turned upright, taller than wide.
    backend.sizes['TR_cam']!.add(const VideoSize(width: 640, height: 480, rotation: 90));
    await tester.pump();
    final texture = tester.widget<Texture>(find.byType(Texture));
    final shown = tester.getSize(find.ancestor(of: find.byType(Texture), matching: find.byType(RotatedBox)));
    expect(textures.log.last, 'resize 1 640x480');
    final turned = tester.widget<RotatedBox>(
      find.ancestor(of: find.byType(Texture), matching: find.byType(RotatedBox)),
    );
    expect(turned.quarterTurns, 1);
    expect(shown.height, greaterThan(shown.width));
    expect([101, 102], contains(texture.textureId));
    // How tall it's drawn goes to the call, for the camera's size to suit.
    await tester.pump();
    final dpr = tester.view.devicePixelRatio;
    expect(backend.log, contains('shown ${(shown.height * dpr).round()} tall on 1'));

    // Tapped: it fills the space; the other's texture goes.
    await tester.tap(find.byType(CallVideoView).first);
    await tester.pump();
    expect(find.byType(CallVideoView), findsOneWidget);
    expect(backend.log, contains('hide 2'));
    expect(textures.log, contains('dispose 2'));

    // Stopped sharing: its texture goes too.
    backend.state.add(_call([]));
    await tester.pump();
    await tester.pump();
    expect(find.byType(CallVideoView), findsNothing);
    expect(backend.log, contains('hide 1'));
    expect(textures.log, contains('dispose 1'));
  });

  testWidgets('the call steps aside while the keyboard is up, so the chat can be seen to type in', (tester) async {
    final backend = _Backend();
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    voice.join('!voice');
    backend.state.add(_call([_camera]));
    var keyboard = 0.0;
    late StateSetter setKeyboard;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: StatefulBuilder(
          builder: (context, setState) {
            setKeyboard = setState;
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(viewInsets: EdgeInsets.only(bottom: keyboard)),
              child: Scaffold(
                resizeToAvoidBottomInset: false,
                body: SizedBox(
                  width: 400,
                  child: ListenableBuilder(
                    listenable: voice,
                    builder: (context, _) => CallStage(voice: voice, roomId: '!voice', textures: _Textures()),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('TR_cam')), findsOneWidget);

    setKeyboard(() => keyboard = 300);
    await tester.pump();
    expect(find.byKey(const ValueKey('TR_cam')), findsNothing);
    expect(find.byIcon(Icons.call_end_rounded), findsNothing);

    setKeyboard(() => keyboard = 0);
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('TR_cam')), findsOneWidget, reason: 'back once it goes');
  });

  testWidgets('someone\'s screen has its own volume, from its tile', (tester) async {
    final backend = _Backend();
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    voice.join('!voice');
    backend.state.add(_call([_camera, _screen]));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SizedBox(
            width: 800,
            child: ListenableBuilder(
              listenable: voice,
              builder: (context, _) => CallStage(voice: voice, roomId: '!voice', textures: _Textures()),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.ensureVisible(find.byKey(const ValueKey('TR_screen')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('TR_screen')), buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Stream volume'), findsOneWidget);
    expect(find.text('User volume'), findsNothing, reason: 'only the stream\'s');
    expect(find.text('100%'), findsOneWidget);
    final slider = find.byType(Slider);
    await tester.tapAt(
      tester.getTopLeft(slider) + Offset(tester.getSize(slider).width / 4, tester.getSize(slider).height / 2),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(backend.log.last, startsWith('person @bo:x screen 0.'));
    expect(voice.person('@bo:x').screenVolume, lessThan(1));
    expect(find.text('Reset stream volume'), findsOneWidget);
    await tester.tap(find.text('Reset stream volume'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(voice.person('@bo:x').screenVolume, 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    // A camera has no sound of its own to turn: its person's volume.
    await tester.ensureVisible(find.byKey(const ValueKey('TR_cam')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('TR_cam')), buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('User volume'), findsOneWidget);
    expect(find.text('Stream volume'), findsNothing);
  });

  testWidgets('a stream from OBS is its streamer\'s stream, marked when it isn\'t end-to-end encrypted', (
    tester,
  ) async {
    final backend = _Backend();
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    voice.join('!voice');
    const stream = CallVideo(
      userId: '@bo:x',
      participant: '@bo:x:obs',
      trackSid: 'TR_obs',
      screen: true,
      unencrypted: true,
    );
    backend.state.add(_call([_screen, stream]));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SizedBox(
            width: 800,
            child: ListenableBuilder(
              listenable: voice,
              builder: (context, _) => CallStage(voice: voice, roomId: '!voice', textures: _Textures()),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('\'s stream'), findsOneWidget);
    expect(find.textContaining('\'s screen'), findsOneWidget, reason: 'a screen shared from the app stays a screen');
    expect(find.byIcon(Icons.cast_rounded), findsOneWidget);
    expect(
      find.byTooltip('Not end-to-end encrypted: it comes in through the server'),
      findsOneWidget,
      reason: 'only the stream',
    );
  });

  test('tiles are as big as lets them all fit, with no scrolling', () {
    expect(fittedTileWidth(1, const Size(800, 400), gap: 6), closeTo(400 * 16 / 9, 0.01), reason: 'as tall as it goes');
    expect(fittedTileWidth(1, const Size(300, 400), gap: 6), 300, reason: 'as wide as it goes');
    expect(
      fittedTileWidth(4, const Size(800, 400), gap: 6),
      closeTo((400 - 6) / 2 * 16 / 9, 0.01),
      reason: 'two by two',
    );
    expect(fittedTileWidth(0, const Size(800, 400)), 0);
  });

  testWidgets('a phone turned sideways in a video call shows only the call; left, or upright, the app is back', (
    tester,
  ) async {
    final backend = _Backend();
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    voice.join('!voice');
    backend.state.add(_call([_camera]));
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: SidewaysCall(voice: voice, phone: true, child: const Text('the app')),
      ),
    );
    await tester.pump();
    expect(find.text('the app'), findsNothing);
    expect(find.byType(CallStage), findsOneWidget);
    await tester.tap(find.byTooltip('Leave full screen'));
    await tester.pump();
    expect(find.text('the app'), findsOneWidget);
    expect(find.byType(CallStage), findsNothing);

    tester.view.physicalSize = const Size(400, 800);
    await tester.pump();
    expect(find.text('the app'), findsOneWidget, reason: 'upright, the app as ever');
    tester.view.physicalSize = const Size(800, 400);
    await tester.pump();
    expect(find.text('the app'), findsNothing, reason: 'sideways again, the call again');

    callFullScreen.value = true;
    tester.view.physicalSize = const Size(400, 800);
    await tester.pump();
    expect(find.byType(CallStage), findsOneWidget, reason: 'asked for, upright too');
    await voice.leave();
    await tester.pump();
    expect(callFullScreen.value, isFalse, reason: 'over with the call');
    expect(find.text('the app'), findsOneWidget);
  });

  testWidgets('a phone\'s call says what it plays through, and offers the others by name', (tester) async {
    addTearDown(() => callOutputs.value = const []);
    callOutputs.value = const [
      AudioOutput(id: '1', kind: AudioOutputKind.earpiece),
      AudioOutput(id: '2', kind: AudioOutputKind.speaker),
      AudioOutput(id: '7', kind: AudioOutputKind.bluetooth, name: 'Pixel Buds', playing: true),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: Center(child: OutputButton(outputs: callOutputs.value)),
        ),
      ),
    );
    expect(find.byIcon(Icons.bluetooth_audio_rounded), findsOneWidget);
    expect(find.byTooltip('Play the call through: Pixel Buds'), findsOneWidget);
    await tester.tap(find.byType(OutputButton));
    await tester.pumpAndSettle();
    for (final name in ['Automatic', 'Phone', 'Speaker', 'Pixel Buds']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(
      find.descendant(of: find.widgetWithText(ListTile, 'Automatic'), matching: find.byIcon(Icons.check_rounded)),
      findsOneWidget,
      reason: 'nothing chosen: the best there is',
    );
    callOutputs.value = const [
      AudioOutput(id: '1', kind: AudioOutputKind.earpiece),
      AudioOutput(id: '2', kind: AudioOutputKind.speaker, playing: true, chosen: true),
      AudioOutput(id: '7', kind: AudioOutputKind.bluetooth, name: 'Pixel Buds'),
    ];
    await tester.pump();
    expect(
      find.descendant(of: find.widgetWithText(ListTile, 'Speaker'), matching: find.byIcon(Icons.check_rounded)),
      findsOneWidget,
    );
  });

  testWidgets('a computer\'s window doesn\'t go to the call when it\'s wider than tall', (tester) async {
    final backend = _Backend();
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    voice.join('!voice');
    backend.state.add(_call([_camera]));
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: SidewaysCall(voice: voice, phone: false, child: const Text('the app')),
      ),
    );
    await tester.pump();
    expect(find.text('the app'), findsOneWidget);
  });

  testWidgets('our own camera is a tile of its own, mirrored, while it\'s on', (tester) async {
    final semantics = tester.ensureSemantics();
    final backend = _Backend();
    final textures = _Textures();
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    voice.join('!voice');
    backend.state.add(_call([_camera]));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SizedBox(
            width: 800,
            child: ListenableBuilder(
              listenable: voice,
              builder: (context, _) => CallStage(voice: voice, roomId: '!voice', textures: textures),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(CallVideoView), findsOneWidget);

    await voice.setCamera(true);
    await tester.pump();
    await tester.pump();
    expect(find.byType(CallVideoView), findsNWidgets(2));
    expect(find.bySemanticsLabel(RegExp('^Your camera')), findsOneWidget);
    expect(backend.log, containsAllInOrder(['film', 'send camera true', 'show own camera on 2']));

    backend.sizes['own']!.add(const VideoSize(width: 1280, height: 720, rotation: 0));
    await tester.pump();
    final mirror = tester.widget<Transform>(
      find.ancestor(of: find.byType(Texture), matching: find.byType(Transform)).first,
    );
    expect(mirror.transform.getRow(0).x, -1, reason: 'as in a mirror');

    await voice.setCamera(false);
    await tester.pump();
    await tester.pump();
    expect(find.byType(CallVideoView), findsOneWidget);
    expect(backend.log, containsAllInOrder(['send camera false', 'stop filming', 'hide 2']));
    expect(textures.log, contains('dispose 2'));
    semantics.dispose();
  });

  testWidgets('the screen we share is a tile of its own, as it is, once picked', (tester) async {
    final semantics = tester.ensureSemantics();
    final backend = _Backend();
    final textures = _Textures();
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    voice.join('!voice');
    backend.state.add(_call([]));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SizedBox(
            width: 800,
            child: ListenableBuilder(
              listenable: voice,
              builder: (context, _) => CallStage(voice: voice, roomId: '!voice', textures: textures),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await voice.setScreen(true);
    await tester.pump();
    expect(find.byType(CallVideoView), findsNothing, reason: 'still being picked');

    backend.screen.add(const ScreenEvent.started());
    await tester.pump();
    await tester.pump();
    expect(find.bySemanticsLabel(RegExp('^Your screen')), findsOneWidget);
    expect(backend.log, containsAllInOrder(['share screen true', 'show own screen on 1']));
    backend.sizes['own screen']!.add(const VideoSize(width: 1920, height: 1080, rotation: 0));
    await tester.pump();
    expect(
      find.ancestor(
        of: find.byType(Texture),
        matching: find.byWidgetPredicate((w) => w is Transform && w.transform.getRow(0).x == -1),
      ),
      findsNothing,
      reason: 'not mirrored',
    );

    await voice.setScreen(false);
    await tester.pump();
    await tester.pump();
    expect(find.byType(CallVideoView), findsNothing);
    expect(backend.log, containsAllInOrder(['stop capturing', 'share screen false', 'hide 1']));
    semantics.dispose();
  });

  testWidgets('the call stage: everyone as a tile, the controls, and what went wrong in plain sight', (tester) async {
    final backend = _Backend()..cameraFails = 'The camera is busy';
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    voice.join('!voice');
    backend.state.add(
      CallState(
        roomId: '!voice',
        phase: CallPhase.connected,
        encrypted: true,
        audio: true,
        muted: false,
        deafened: false,
        speaking: false,
        speakingOnly: false,
        participants: const [
          CallParticipant(userId: '@ann:x', participant: '@ann:x:A', speaking: true, muted: false),
          CallParticipant(userId: '@cy:x', participant: '@cy:x:C', speaking: false, muted: true),
        ],
        videos: const [],
        camera: false,
        screen: false,
        hands: const [],
        reactions: const [],
        handRaised: false,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SizedBox(
            width: 900,
            child: ListenableBuilder(
              listenable: voice,
              builder: (context, _) => CallStage(voice: voice, roomId: '!voice', textures: _Textures()),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(CallVideoView), findsNothing, reason: 'nobody films: avatars');
    for (final name in ['me', 'ann', 'cy']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.byIcon(Icons.mic_off_rounded), findsOneWidget, reason: 'cy\'s microphone is off');

    await tester.tap(find.byTooltip('Turn on camera'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Camera: The camera is busy.'), findsOneWidget);

    await tester.tap(find.byTooltip('Disconnect'));
    await tester.pump();
    expect(backend.log, contains('leave'));
  });

  testWidgets('the pop-out keeps the call in a corner: its screen, a way back, and dragged aside', (tester) async {
    final backend = _Backend();
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    voice.join('!voice');
    backend.state.add(_call([_camera, _screen]));
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SizedBox(
            width: 1000,
            height: 700,
            child: Stack(
              children: [
                Positioned.fill(
                  child: ListenableBuilder(
                    listenable: voice,
                    builder: (context, _) => CallPopOut(
                      voice: voice,
                      place: 'Vox / Nerd & Loathing',
                      onOpen: () => opened++,
                      textures: _Textures(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Vox / Nerd & Loathing'), findsOneWidget);
    expect(backend.log, contains('show TR_screen on 1'), reason: 'a screen first');

    final before = tester.getTopLeft(find.text('Vox / Nerd & Loathing'));
    await tester.drag(find.text('Vox / Nerd & Loathing'), const Offset(-300, 200));
    await tester.pump();
    final after = tester.getTopLeft(find.text('Vox / Nerd & Loathing'));
    expect(after - before, const Offset(-300, 200));

    await tester.tap(find.byTooltip('Back to the call'));
    expect(opened, 1);
    await tester.tap(find.byTooltip('Mute'));
    await tester.pump();
    expect(voice.muted, isTrue);
    await tester.tap(find.byTooltip('Disconnect'));
    await tester.pump();
    expect(backend.log, contains('leave'));
  });

  testWidgets('a call pops out into a window of its own, and comes back', (tester) async {
    final window = CallWindow.instance
      ..supported = true
      ..fake = true;
    addTearDown(() {
      window
        ..bringBack()
        ..supported = false
        ..fake = false;
    });
    final backend = _Backend();
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    voice.join('!voice');
    backend.state.add(_call(const []));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SizedBox(
            width: 900,
            child: ListenableBuilder(
              listenable: voice,
              builder: (context, _) => CallStage(voice: voice, roomId: '!voice', textures: _Textures()),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('me'), findsOneWidget);

    await tester.tap(find.byTooltip('Pop out'));
    await tester.pump();
    expect(window.isOpen, isTrue);
    expect(find.text('The call is in its own window'), findsOneWidget);
    expect(find.text('me'), findsNothing, reason: 'its tiles are in the window');
    await tester.tap(find.byTooltip('Mute'));
    await tester.pump();
    expect(voice.muted, isTrue, reason: 'the controls stay at hand');

    await tester.tap(find.text('Bring it back'));
    await tester.pump();
    expect(window.isOpen, isFalse);
    expect(find.text('me'), findsOneWidget);

    // What the window itself shows: the call filling it, and the way back.
    window.popOut('Vox · Miscord');
    await tester.pumpWidget(
      SizedBox(
        width: 640,
        height: 400,
        child: CallWindowView(voice: voice, theme: buildTheme(Brightness.dark), place: 'Vox'),
      ),
    );
    await tester.pump();
    expect(find.text('me'), findsOneWidget);
    expect(find.byTooltip('Pop out'), findsNothing);
    await tester.tap(find.byTooltip('Back into Miscord'));
    await tester.pump();
    expect(window.isOpen, isFalse);
  });

  testWidgets('hands raised show in line on their tiles, reactions pop up, and ours are sent', (tester) async {
    final backend = _Backend();
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    voice.join('!voice');
    final people = [
      for (final who in ['@ann:x', '@bo:x'])
        CallParticipant(userId: who, participant: '$who:D', speaking: false, muted: false),
    ];
    CallState call({List<RaisedHand> hands = const [], List<CallReaction> reactions = const []}) => CallState(
      roomId: '!voice',
      phase: CallPhase.connected,
      encrypted: true,
      audio: true,
      muted: false,
      deafened: false,
      speaking: false,
      speakingOnly: false,
      participants: people,
      videos: const [],
      camera: false,
      screen: false,
      hands: hands,
      reactions: reactions,
      handRaised: hands.any((h) => h.userId == '@me:x'),
    );
    backend.state.add(call());
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SizedBox(
            width: 800,
            child: ListenableBuilder(
              listenable: voice,
              builder: (context, _) => CallStage(voice: voice, roomId: '!voice', textures: _Textures()),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byIcon(Icons.back_hand_rounded), findsOneWidget, reason: 'only the button');

    backend.state.add(
      call(
        hands: const [
          RaisedHand(userId: '@bo:x', participant: '@bo:x:D'),
          RaisedHand(userId: '@ann:x', participant: '@ann:x:D'),
        ],
        reactions: const [
          CallReaction(id: 1, userId: '@ann:x', participant: '@ann:x:D', emoji: '👏', name: 'clapping'),
        ],
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(voice.handOf('@bo:x'), 1);
    expect(voice.handOf('@ann:x'), 2);
    expect(find.byTooltip('Hand raised, number 1 in line'), findsOneWidget);
    expect(find.byTooltip('Hand raised, number 2 in line'), findsOneWidget);
    expect(find.text('👏'), findsOneWidget);

    // Shown for its while, then gone.
    backend.state.add(call());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('👏'), findsNothing);
    expect(find.byTooltip('Hand raised, number 1 in line'), findsNothing);

    await tester.tap(find.byTooltip('Raise hand'));
    await tester.tap(find.byTooltip('React'));
    await tester.pump();
    await tester.tap(find.text('🎉'));
    await tester.pump();
    expect(backend.log, containsAllInOrder(['hand true', 'react 🎉 party']));

    backend.state.add(
      call(
        hands: const [RaisedHand(userId: '@me:x', participant: '@me:x:D')],
      ),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('Lower hand'));
    expect(backend.log.last, 'hand false');
  });

  testWidgets('a stream\'s last 30 seconds is clipped from its tile and posted in the channel', (tester) async {
    final backend = _Backend()..clipFails = true;
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    voice.join('!voice');
    backend.state.add(
      const CallState(
        roomId: '!voice',
        phase: CallPhase.connected,
        encrypted: true,
        audio: true,
        muted: false,
        deafened: false,
        speaking: false,
        speakingOnly: false,
        participants: [CallParticipant(userId: '@bo:x', participant: '@bo:x:B', speaking: false, muted: false)],
        videos: [_screen],
        camera: false,
        screen: false,
        hands: [],
        reactions: [],
        handRaised: false,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SizedBox(
            width: 900,
            child: ListenableBuilder(
              listenable: voice,
              builder: (context, _) => CallStage(voice: voice, roomId: '!voice', textures: _Textures()),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.byKey(const ValueKey('screen:@bo:x:TR_screen'))));
    addTearDown(mouse.removePointer);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(voice.prefs.clips, isFalse, reason: 'off by default');
    await mouse.moveTo(tester.getCenter(find.byKey(const ValueKey('clip-stream'))));
    await tester.pump(const Duration(milliseconds: 300));

    // Clips were off: the button turns them on, and says to try again.
    await tester.tap(find.byTooltip('Clip the last 30 seconds'));
    await tester.pump();
    expect(voice.prefs.clips, isTrue);
    expect(backend.log, containsAllInOrder(['clips true', 'clip @bo:x:B']));
    expect(find.textContaining('Clips are on now'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));

    // Now it's kept: a clip, offered to save or post.
    backend.clipFails = false;
    await tester.tap(find.byTooltip('Clip the last 30 seconds'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text("Clip of bo's stream"), findsOneWidget);
    expect(find.textContaining('The last 30 seconds, 2 KB'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('post-clip')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(backend.log.last, 'post 2048 bytes in !voice as true');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Clip posted.'), findsOneWidget);
    expect(find.byType(ClipReady), findsNothing);
  });

  testWidgets('a stage shows its speakers as tiles and its audience beneath, hands first, mic held', (tester) async {
    final backend = _Backend();
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    voice.join('!voice');
    final people = [
      for (final who in ['@ann:x', '@bo:x', '@cy:x'])
        CallParticipant(userId: who, participant: '$who:D', speaking: false, muted: false),
    ];
    CallState call({
      List<String> speakers = const ['@ann:x'],
      bool moderator = false,
      List<RaisedHand> hands = const [],
    }) => CallState(
      roomId: '!voice',
      phase: CallPhase.connected,
      encrypted: true,
      audio: true,
      muted: false,
      deafened: false,
      speaking: false,
      speakingOnly: false,
      participants: people,
      videos: const [],
      camera: false,
      screen: false,
      hands: hands,
      reactions: const [],
      handRaised: hands.any((h) => h.userId == '@me:x'),
      stage: StageState(speakers: speakers, moderator: moderator),
    );
    backend.state.add(
      call(
        hands: const [RaisedHand(userId: '@cy:x', participant: '@cy:x:D')],
      ),
    );
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SizedBox(
            width: 800,
            child: ListenableBuilder(
              listenable: voice,
              builder: (context, _) => CallStage(voice: voice, roomId: '!voice', textures: _Textures()),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(voice.inAudience, isTrue);
    expect(find.text('Audience — 3'), findsOneWidget);
    // Ann speaks from a tile; the rest are listed, Cy's raised hand first.
    expect(find.byKey(const ValueKey('person:@ann:x:')), findsOneWidget);
    expect(find.byKey(const ValueKey('person:@bo:x:')), findsNothing);
    expect(find.byKey(const ValueKey('person:@me:x:')), findsNothing, reason: 'we listen');
    final cy = tester.getTopLeft(find.text('cy')).dx;
    final me = tester.getTopLeft(find.text('You')).dx;
    expect(cy, lessThan(me), reason: 'a raised hand goes first');
    // The audience can't unmute, only ask.
    expect(find.byTooltip("You're in the audience. Raise your hand to ask to speak."), findsOneWidget);
    expect(find.byTooltip('Mute'), findsNothing);
    expect(find.byTooltip('Invite to speak'), findsNothing, reason: 'not a moderator');
    await tester.tap(find.byTooltip('Ask to speak'));
    expect(backend.log.last, 'hand true');

    // A moderator brings Cy up, and may step up themselves.
    backend.state.add(
      call(
        moderator: true,
        hands: const [RaisedHand(userId: '@cy:x', participant: '@cy:x:D')],
      ),
    );
    await tester.pump();
    expect(find.byTooltip('Invite to speak'), findsNWidgets(2));
    expect(find.byTooltip('Speak'), findsOneWidget);
    await tester.tap(find.byTooltip('Invite to speak').first);
    expect(backend.log.last, 'speaker @cy:x true');

    // On stage with our hand still up: it comes down, and the mic's ours.
    backend.state.add(
      call(
        speakers: const ['@ann:x', '@me:x'],
        moderator: true,
        hands: const [RaisedHand(userId: '@me:x', participant: '@me:x:D')],
      ),
    );
    await tester.pump();
    expect(voice.inAudience, isFalse);
    expect(backend.log.last, 'hand false');
    expect(find.byTooltip('Mute'), findsOneWidget);
    expect(find.text('Audience — 2'), findsOneWidget);
  });
}
