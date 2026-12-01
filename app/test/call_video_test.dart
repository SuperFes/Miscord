import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/calls.dart';
import 'package:miscord/src/rust/api/screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/voice.dart';
import 'package:miscord/src/widgets/call_video.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Backend extends Fake implements VoiceBackend {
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
  }) => state.stream;

  @override
  Stream<VideoSize> showVideo(BigInt view, String trackSid) {
    log.add('show $trackSid on $view');
    return (sizes[trackSid] = StreamController<VideoSize>()).stream;
  }

  @override
  void hideVideo(BigInt view) => log.add('hide $view');

  @override
  Stream<VideoSize> showCamera(BigInt view) {
    log.add('show own camera on $view');
    return (sizes['own'] = StreamController<VideoSize>()).stream;
  }

  @override
  Future<void> startCamera(String? id) async => log.add('film');

  @override
  void stopCamera() => log.add('stop filming');

  @override
  Future<void> setCamera(bool on) async => log.add('send camera $on');

  final screen = StreamController<ScreenEvent>();

  @override
  Stream<ScreenEvent> captureScreen() => screen.stream;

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
  Future<void> leave() async {}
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
  level: -60,
  participants: const [],
  videos: videos,
  camera: false,
  screen: false,
);

const _camera = CallVideo(userId: '@ann:x', participant: '@ann:x:A', trackSid: 'TR_cam', screen: false);
const _screen = CallVideo(userId: '@bo:x', participant: '@bo:x:B', trackSid: 'TR_screen', screen: true);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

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
              builder: (context, _) => CallVideos(voice: voice, textures: textures),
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
    expect(find.text('bo'), findsOneWidget);
    expect(find.byIcon(Icons.screen_share_rounded), findsOneWidget);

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
              builder: (context, _) => CallVideos(voice: voice, textures: _Textures()),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    // A camera has no sound of its own to turn.
    await tester.tap(find.byKey(const ValueKey('TR_cam')), buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Stream volume'), findsNothing);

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
              builder: (context, _) => CallVideos(voice: voice, textures: textures),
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
              builder: (context, _) => CallVideos(voice: voice, textures: textures),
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
      find.ancestor(of: find.byType(Texture), matching: find.byType(Transform)),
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
}
