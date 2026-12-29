import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/auth.dart';
import 'package:miscord/src/rust/api/calls.dart';
import 'package:miscord/src/rust/api/camera.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/voice.dart';
import 'package:miscord/src/widgets/call_video.dart';
import 'package:miscord/src/widgets/link_device_dialog.dart';
import 'package:miscord/src/widgets/qr_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Link implements PendingLink {
  final steps = StreamController<LinkStep>();
  final codes = <int>[];
  var cancelled = false;

  @override
  Stream<LinkStep> run() => steps.stream;

  /// The new device's code, when this one was started from it.
  Uint8List? scanned;

  @override
  Stream<LinkStep> runScanned({required List<int> code}) {
    scanned = Uint8List.fromList(code);
    return steps.stream;
  }

  @override
  Future<void> sendCheckCode({required int code}) async => codes.add(code);

  @override
  void cancel() => cancelled = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Camera extends Fake implements VoiceBackend {
  final log = <String>[];
  var list = const <CameraDevice>[];

  @override
  Future<List<CameraDevice>> cameras() async => list;

  @override
  Future<void> startCamera(String? id) async => log.add('film $id');

  @override
  void stopCamera() => log.add('stop filming');

  @override
  Stream<VideoSize> showCamera(BigInt view) => const Stream.empty();

  @override
  void hideVideo(BigInt view) {}

  @override
  Future<void> setCameraBackground(CameraBackground background) async {}
}

class _Reader implements CodeReader {
  final codes$ = StreamController<Uint8List>.broadcast();
  bool stopped = false;

  @override
  Stream<Uint8List> codes() => codes$.stream;

  @override
  void stop() => stopped = true;
}

class _Textures extends VideoTextures {
  @override
  Future<VideoTexture?> create() async => (texture: 1, view: 1, key: 1);

  @override
  Future<void> dispose(VideoTexture texture) async {}
}

void main() {
  Future<(_Link, List<String>, List<bool?>)> open(
    WidgetTester tester, {
    List<_Link>? links,
    Voice? voice,
    bool scanFirst = false,
  }) async {
    final link = _Link();
    final queue = links ?? [link];
    final opened = <String>[];
    final results = <bool?>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => results.add(
              await showDialog<bool>(
                context: context,
                builder: (_) => LinkDeviceDialog(
                  start: () => queue.removeAt(0),
                  openPage: (url) async => opened.add(url),
                  voice: voice,
                  scanFirst: scanFirst,
                ),
              ),
            ),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pump();
    return (link, opened, results);
  }

  testWidgets('shows the code, takes the check code, opens the approval page, and closes when linked', (tester) async {
    final (link, opened, results) = await open(tester);
    link.steps.add(LinkStep.show_(modules: List.filled(21 * 21, true), width: 21));
    await tester.pump();
    expect(find.textContaining('scan this'), findsOneWidget);

    link.steps.add(const LinkStep.enterCheckCode());
    await tester.pump();
    await tester.enterText(find.byType(TextField), '42');
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(link.codes, [42]);

    link.steps.add(const LinkStep.approve(url: 'https://auth.example.org/link?code=1'));
    await tester.pump();
    expect(opened, ['https://auth.example.org/link?code=1']);
    expect(find.textContaining('Approve the new device'), findsOneWidget);

    link.steps.add(const LinkStep.done());
    await tester.pumpAndSettle();
    expect(results, [true]);
    expect(find.byType(LinkDeviceDialog), findsNothing);
  });

  testWidgets('cancelled, it stops', (tester) async {
    final (link, _, results) = await open(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(link.cancelled, isTrue);
    expect(results, [false]);
  });

  testWidgets('an error says so', (tester) async {
    final (link, _, _) = await open(tester);
    link.steps.addError('no rendezvous here');
    await tester.pump();
    expect(find.text('Couldn\'t link it: No rendezvous here.'), findsOneWidget);
    expect(find.text('Close'), findsOneWidget);
  });

  group('scanning the new device\'s code', () {
    late _Camera camera;
    late Voice voice;
    late _Reader reader;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      camera = _Camera();
      voice = Voice(camera, ownId: '@me:x');
      reader = _Reader();
      QrScanner.defaultReader = reader;
      QrScanner.defaultTextures = _Textures();
    });

    tearDown(() {
      voice.dispose();
      QrScanner.defaultReader = const CoreCodeReader();
      QrScanner.defaultTextures = const VideoTextures();
    });

    testWidgets('offered where there\'s a camera, it links from the code read and shows the digits', (tester) async {
      camera.list = const [CameraDevice(id: 'back', name: 'Back camera')];
      final shown = _Link();
      final scanned = _Link();
      final (_, _, results) = await open(tester, links: [shown, scanned], voice: voice);
      shown.steps.add(LinkStep.show_(modules: List.filled(21 * 21, true), width: 21));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('Scan the new device\'s code instead'));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('qr scanner')), findsOneWidget);
      expect(camera.log, ['film back']);

      reader.codes$.add(Uint8List.fromList('MATRIX'.codeUnits));
      await tester.pump();
      await tester.pump();
      expect(shown.cancelled, isTrue, reason: 'the code shown is given up');
      expect(scanned.scanned, 'MATRIX'.codeUnits);
      expect(find.byKey(const ValueKey('qr scanner')), findsNothing);
      expect(camera.log, ['film back', 'stop filming']);

      scanned.steps.add(const LinkStep.showCheckCode(code: 7));
      await tester.pump();
      expect(find.text('07'), findsOneWidget);
      expect(find.textContaining('enter these two digits'), findsOneWidget);

      scanned.steps.add(const LinkStep.done());
      await tester.pumpAndSettle();
      expect(results, [true]);
    });

    testWidgets('not offered without a camera', (tester) async {
      final (link, _, _) = await open(tester, voice: voice);
      link.steps.add(LinkStep.show_(modules: List.filled(21 * 21, true), width: 21));
      await tester.pump();
      await tester.pump();
      expect(find.text('Scan the new device\'s code instead'), findsNothing);
    });

    testWidgets('from Settings it opens on the camera, and shows a code instead when asked', (tester) async {
      camera.list = const [CameraDevice(id: 'back', name: 'Back camera')];
      final (link, _, _) = await open(tester, voice: voice, scanFirst: true);
      link.steps.add(LinkStep.show_(modules: List.filled(21 * 21, true), width: 21));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('qr scanner')), findsOneWidget);
      await tester.tap(find.text('Show a code instead'));
      await tester.pump();
      expect(find.byKey(const ValueKey('qr scanner')), findsNothing);
      expect(find.byType(CustomPaint), findsWidgets);
    });

    testWidgets('from Settings without a camera it shows a code', (tester) async {
      final (link, _, _) = await open(tester, voice: voice, scanFirst: true);
      link.steps.add(LinkStep.show_(modules: List.filled(21 * 21, true), width: 21));
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('qr scanner')), findsNothing);
    });
  });
}
