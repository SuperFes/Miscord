import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/calls.dart';
import 'package:miscord/src/rust/api/camera.dart';
import 'package:miscord/src/screens/voice_settings.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/voice.dart';
import 'package:miscord/src/widgets/call_video.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Backend extends Fake implements VoiceBackend {
  final log = <String>[];

  @override
  Future<List<CameraDevice>> cameras() async => const [
    CameraDevice(id: '/dev/video0', name: 'Integrated Camera'),
    CameraDevice(id: '/dev/video2', name: 'Logitech StreamCam'),
  ];

  @override
  Future<void> startCamera(String? id) async => log.add('film $id');

  @override
  void stopCamera() => log.add('stop filming');

  @override
  Stream<VideoSize> showCamera(BigInt view) {
    log.add('show own camera');
    return const Stream.empty();
  }

  @override
  void hideVideo(BigInt view) {}

  @override
  Future<void> listenTo(List<String> roomIds) async {}
}

class _Mic implements MicListener {
  @override
  Stream<MicLevel> get levels => const Stream.empty();

  @override
  void update(VoiceSettings settings) {}

  @override
  void stop() {}
}

class _Textures extends VideoTextures {
  @override
  Future<VideoTexture?> create() async => (texture: 1, view: 1, key: 1);

  @override
  Future<void> dispose(VideoTexture texture) async {}
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the camera is picked and tried in Voice & Video, and let go of on leaving', (tester) async {
    // Tall enough for the whole page.
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final backend = _Backend();
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: VoiceSettingsScreen(
          voice: voice,
          supported: true,
          devices: () async => const AudioDevices(inputs: [], outputs: []),
          listen: (settings, {required loopback}) => _Mic(),
          textures: _Textures(),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Default (Integrated Camera)'), findsOneWidget);
    expect(find.byType(CallVideoView), findsNothing);

    await tester.tap(find.text('Test video'));
    await tester.pump();
    await tester.pump();
    expect(backend.log, ['film null', 'show own camera']);
    expect(find.byType(CallVideoView), findsOneWidget);
    expect(find.text('Stop video test'), findsOneWidget);

    // Another camera: filmed with at once.
    await tester.tap(find.text('Default (Integrated Camera)'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Logitech StreamCam').last);
    await tester.pump(const Duration(milliseconds: 500));
    expect(voice.prefs.camera, '/dev/video2');
    expect(backend.log, contains('film /dev/video2'));

    // Leaving the page lets the camera go.
    await tester.pumpWidget(const SizedBox());
    expect(backend.log.last, 'stop filming');
  });
}
