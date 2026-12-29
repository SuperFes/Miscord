import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/calls.dart';
import 'package:miscord/src/rust/api/camera.dart';
import 'package:miscord/src/rust/api/verification.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/voice.dart';
import 'package:miscord/src/widgets/call_stage.dart' show onPhone;
import 'package:miscord/src/widgets/call_video.dart';
import 'package:miscord/src/widgets/emoji_verification.dart';
import 'package:miscord/src/widgets/qr_scanner.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeFlow implements VerificationFlow {
  @override
  String? get flowId => null;

  final controller = StreamController<VerificationStep>.broadcast();
  final log = <String>[];

  @override
  Stream<VerificationStep> get steps => controller.stream;

  @override
  Future<void> accept() async => log.add('accept');

  @override
  Future<void> confirm() async => log.add('confirm');

  @override
  Future<void> mismatch() async => log.add('mismatch');

  @override
  Future<void> compareEmoji() async => log.add('compareEmoji');

  /// What scanning a code does: nothing, or throws.
  Future<void> Function(Uint8List code) onScan = (_) async {};

  @override
  Future<void> scanQr(Uint8List code) async {
    log.add('scan ${String.fromCharCodes(code)}');
    await onScan(code);
  }

  @override
  Future<void> cancel() async => log.add('cancel');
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

const emoji = [
  VerificationEmoji(symbol: '🐶', name: 'Dog'),
  VerificationEmoji(symbol: '🔑', name: 'Key'),
  VerificationEmoji(symbol: '🎸', name: 'Guitar'),
  VerificationEmoji(symbol: '🌵', name: 'Cactus'),
  VerificationEmoji(symbol: '🚀', name: 'Rocket'),
  VerificationEmoji(symbol: '🍄', name: 'Mushroom'),
  VerificationEmoji(symbol: '⚓', name: 'Anchor'),
];

Future<_FakeFlow> _open(WidgetTester tester, {Stream<bool>? trusted, Future<bool>? canVouch, Voice? voice}) async {
  final flow = _FakeFlow();
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      builder: (context, child) => voice == null ? child! : VoiceScope(voice: voice, child: child!),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) =>
                EmojiVerificationDialog(flow: Future.value(flow), other: 'Pixel', trusted: trusted, canVouch: canVouch),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  // The waiting spinner never settles.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  return flow;
}

void main() {
  testWidgets('verifying this session: a match says so once it\'s trusted, and why not when it isn\'t', (tester) async {
    final trust = StreamController<bool>.broadcast();
    final flow = await _open(tester, trusted: trust.stream);
    flow.controller.add(const VerificationStep.done());
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Waiting for your other session to vouch'), findsOneWidget);
    trust.add(false);
    trust.add(true);
    await tester.pump();
    expect(find.textContaining('Your sessions trust each other'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // Never trusted: the recovery key is the way.
    final again = await _open(tester, trusted: const Stream.empty());
    again.controller.add(const VerificationStep.done());
    await tester.pump();
    await tester.pump(EmojiVerificationDialog.trustWait);
    expect(find.textContaining('still isn\'t trusted'), findsOneWidget);
    expect(find.textContaining('recovery key'), findsOneWidget);
  });

  testWidgets('a request that came in: accepted, compared, confirmed, done', (tester) async {
    final flow = await _open(tester);
    flow.controller.add(const VerificationStep.incoming());
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('Accept'));
    await tester.pump();
    expect(flow.log, ['accept']);

    flow.controller.add(const VerificationStep.emojis(emoji));
    await tester.pump();
    await tester.pump();
    for (final e in emoji) {
      expect(find.text(e.symbol), findsOneWidget);
      expect(find.text(e.name), findsOneWidget);
    }
    await tester.tap(find.text('They match'));
    await tester.pump();
    expect(flow.log, ['accept', 'confirm']);

    flow.controller.add(const VerificationStep.confirmed());
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Waiting for Pixel'), findsOneWidget);
    flow.controller.add(const VerificationStep.done());
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Verified.'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(EmojiVerificationDialog), findsNothing);
    expect(flow.log, ['accept', 'confirm'], reason: 'nothing cancelled after it was done');
  });

  testWidgets('a QR code for their phone to scan: confirmed once scanned, or emoji instead', (tester) async {
    final flow = await _open(tester);
    flow.controller.add(
      VerificationStep.showQr(
        modules: List.generate(21 * 21, (i) => i.isEven),
        width: 21,
        canScan: false,
        theyScan: true,
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('verification qr')), findsOneWidget);
    // They can't show one: nothing to scan.
    expect(find.text('Scan their code'), findsNothing);
    expect(find.textContaining('Scan this code with Pixel'), findsOneWidget);
    await tester.tap(find.text('Compare emoji instead'));
    await tester.pump();
    expect(flow.log, ['compareEmoji']);

    flow.controller.add(const VerificationStep.qrScanned());
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Does Pixel say it worked?'), findsOneWidget);
    await tester.tap(find.text('It worked'));
    await tester.pump();
    expect(flow.log, ['compareEmoji', 'confirm']);
  });

  group('scanning their code', () {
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
      EmojiVerificationView.scanFirstHere = () => false;
    });

    tearDown(() {
      EmojiVerificationView.scanFirstHere = () => onPhone;
      voice.dispose();
      QrScanner.defaultReader = const CoreCodeReader();
      QrScanner.defaultTextures = const VideoTextures();
    });

    testWidgets('a code read is taken, the camera let go, and their side waited on', (tester) async {
      final flow = await _open(tester, voice: voice);
      flow.controller.add(const VerificationStep.scanQr());
      await tester.pump();
      await tester.pump();
      // Only they show a code: the camera's up at once.
      expect(find.byKey(const ValueKey('qr scanner')), findsOneWidget);
      expect(find.textContaining('Point your camera at the code Pixel shows'), findsOneWidget);
      expect(camera.log, ['film null']);

      reader.codes$.add(Uint8List.fromList('MATRIX'.codeUnits));
      await tester.pump();
      await tester.pump();
      expect(flow.log, ['scan MATRIX']);
      expect(find.byKey(const ValueKey('qr scanner')), findsNothing);
      expect(camera.log, ['film null', 'stop filming']);
      expect(reader.stopped, isTrue);

      flow.controller.add(const VerificationStep.qrReciprocated());
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('Code scanned. Waiting for Pixel to confirm'), findsOneWidget);
    });

    testWidgets('a code that isn\'t theirs says why and goes on scanning; one that stops it says why', (tester) async {
      final flow = await _open(tester, voice: voice);
      flow.onScan = (_) async => throw Exception('that code is for another verification');
      flow.controller.add(
        VerificationStep.showQr(
          modules: List.generate(21 * 21, (i) => i.isEven),
          width: 21,
          canScan: true,
          theyScan: true,
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.tap(find.text('Scan their code'));
      await tester.pump();
      await tester.pump();
      reader.codes$.add(Uint8List.fromList('other'.codeUnits));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('another verification'), findsOneWidget);
      expect(find.byKey(const ValueKey('qr scanner')), findsOneWidget);

      // Back to our code, and the camera let go.
      await tester.tap(find.text('Show my code instead'));
      await tester.pump();
      expect(find.byKey(const ValueKey('verification qr')), findsOneWidget);
      expect(camera.log.last, 'stop filming');

      await tester.tap(find.text('Scan their code'));
      await tester.pump();
      await tester.pump();
      flow.onScan = (_) async => throw Exception('the keys in that code aren\'t theirs');
      reader.codes$.add(Uint8List.fromList('liar'.codeUnits));
      await tester.pump();
      await tester.pump();
      flow.controller.add(const VerificationStep.cancelled('The user cancelled the verification.'));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('aren\'t theirs'), findsOneWidget);
      expect(find.textContaining('user cancelled'), findsNothing);
    });

    testWidgets('on a phone, the back camera first, and the other a tap away', (tester) async {
      camera.list = const [CameraDevice(id: '1', name: 'Front camera'), CameraDevice(id: '0', name: 'Back camera')];
      final flow = await _open(tester, voice: voice);
      flow.controller.add(const VerificationStep.scanQr());
      await tester.pump();
      await tester.pump();
      expect(camera.log, ['film 0']);
      await tester.tap(find.byTooltip('Switch camera'));
      await tester.pump();
      expect(camera.log, ['film 0', 'film 1']);
    });

    Future<_FakeFlow> showing(WidgetTester tester, {required bool theyScan}) async {
      final flow = await _open(tester, voice: voice);
      flow.controller.add(
        VerificationStep.showQr(
          modules: List.generate(21 * 21, (i) => i.isEven),
          width: 21,
          canScan: true,
          theyScan: theyScan,
        ),
      );
      await tester.pump();
      await tester.pump();
      return flow;
    }

    testWidgets('when they can\'t scan ours, the camera\'s up at once, our code a tap away', (tester) async {
      await showing(tester, theyScan: false);
      expect(find.byKey(const ValueKey('qr scanner')), findsOneWidget);
      await tester.tap(find.text('Show my code instead'));
      await tester.pump();
      expect(find.byKey(const ValueKey('verification qr')), findsOneWidget);
    });

    testWidgets('both able to scan, a phone scans', (tester) async {
      EmojiVerificationView.scanFirstHere = () => true;
      await showing(tester, theyScan: true);
      expect(find.byKey(const ValueKey('qr scanner')), findsOneWidget);
    });

    testWidgets('both able to scan, a computer shows its code, scanning theirs the main button', (tester) async {
      await showing(tester, theyScan: true);
      expect(find.byKey(const ValueKey('verification qr')), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Scan their code'), findsOneWidget);
    });

    testWidgets('without a camera to hand, only emoji', (tester) async {
      final flow = await _open(tester);
      flow.controller.add(const VerificationStep.scanQr());
      await tester.pump();
      await tester.pump();
      expect(find.text('Scan their code'), findsNothing);
      await tester.tap(find.text('Compare emoji instead'));
      await tester.pump();
      expect(flow.log, ['compareEmoji']);
    });
  });

  testWidgets('a scan that didn\'t work stops it', (tester) async {
    final flow = await _open(tester);
    flow.controller.add(const VerificationStep.qrScanned());
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('It didn\'t'));
    await tester.pump();
    expect(flow.log, ['mismatch']);
  });

  testWidgets('emoji that don\'t match stop it', (tester) async {
    final flow = await _open(tester);
    flow.controller.add(const VerificationStep.emojis(emoji));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('They don\'t match'));
    await tester.pump();
    expect(flow.log, ['mismatch']);
    flow.controller.add(const VerificationStep.cancelled('The short auth string did not match'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('did not match'), findsOneWidget);
  });

  testWidgets('closing while it waits cancels it, so the other side knows', (tester) async {
    final waiting = await _open(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(waiting.log, ['cancel']);
  });

  testWidgets('a request this session can\'t vouch for says so, rather than matching emoji for nothing', (
    tester,
  ) async {
    final flow = await _open(tester, canVouch: Future.value(false));
    flow.controller.add(const VerificationStep.incoming());
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('can\'t vouch for it'), findsOneWidget);
    expect(find.text('Accept'), findsNothing);
    await tester.tap(find.text('Decline'));
    await tester.pump();
    expect(flow.log, ['cancel']);
  });
}
