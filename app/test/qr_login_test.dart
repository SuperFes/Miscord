import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge.dart' show AnyhowException;
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/clock.dart';
import 'package:miscord/src/rust/api/auth.dart';
import 'package:miscord/src/rust/api/calls.dart' show VideoSize;
import 'package:miscord/src/rust/api/camera.dart' show CameraDevice;
import 'package:miscord/src/rust/api/client.dart';
import 'package:miscord/src/screens/qr_login_dialog.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/voice.dart' show ScanCamera;
import 'package:miscord/src/widgets/call_video.dart' show VideoTexture, VideoTextures;
import 'package:miscord/src/widgets/qr_scanner.dart';

import 'screenshots/fake_client.dart';

class _Login implements PendingQrLogin {
  final steps = StreamController<QrStep>();
  final codes = <int>[];
  final signedIn = FakeClient();
  var cancelled = false;

  @override
  Stream<QrStep> run() => steps.stream;

  @override
  Future<void> sendCheckCode({required int code}) async => codes.add(code);

  @override
  MiscordClient? client() => signedIn;

  @override
  void cancel() => cancelled = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A camera, with nothing to show.
class _Camera implements ScanCamera {
  final using = <Object>{};

  @override
  Future<List<CameraDevice>> cameras() async => [CameraDevice(id: 'back', name: 'Back camera')];

  @override
  Future<bool> useCamera(Object user, {String? camera}) async => using.add(user);

  @override
  Future<bool> switchCamera(Object user, String camera) async => true;

  @override
  void releaseCamera(Object user) => using.remove(user);

  @override
  String? get cameraError => null;

  @override
  Stream<VideoSize> showCamera(BigInt view) => const Stream.empty();

  @override
  void hideVideo(BigInt view) {}

  @override
  void videoShownAt(BigInt view, int height) {}
}

class _Reader implements CodeReader {
  final codes$ = StreamController<Uint8List>.broadcast();

  @override
  Stream<Uint8List> codes() => codes$.stream;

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
  testWidgets('signing in by QR code can scan the other device\'s code instead', (tester) async {
    final shown = _Login();
    final scanned = _Login();
    final camera = _Camera();
    final reader = _Reader();
    QrScanner.defaultReader = reader;
    QrScanner.defaultTextures = _Textures();
    addTearDown(() {
      QrScanner.defaultReader = const CoreCodeReader();
      QrScanner.defaultTextures = const VideoTextures();
    });
    Uint8List? started;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: QrLoginDialog(
          start: () async => shown,
          startScanned: (code) async {
            started = code;
            return scanned;
          },
          camera: camera,
        ),
      ),
    );
    await tester.pump();
    shown.steps.add(QrStep.show_(modules: List.generate(21 * 21, (i) => i.isEven), width: 21));
    await tester.pump();
    await tester.pump();

    await tester.tap(find.text('Scan a code instead'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(QrScanner), findsOneWidget);
    expect(camera.using, isNotEmpty, reason: 'filming to scan');

    reader.codes$.add(Uint8List.fromList([1, 2, 3]));
    await tester.pump();
    await tester.pump();
    expect(started, [1, 2, 3]);
    expect(shown.cancelled, isTrue, reason: 'the shown code is given up');
    expect(find.byType(QrScanner), findsNothing);
    expect(camera.using, isEmpty, reason: 'the camera is let go');

    scanned.steps.add(const QrStep.showCheckCode(code: 7));
    await tester.pump();
    expect(find.text('On your other device, enter these two digits.'), findsOneWidget);
    expect(find.text('07'), findsOneWidget);
  });

  testWidgets('without a camera, signing in by QR code only shows a code', (tester) async {
    final login = _Login();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: QrLoginDialog(start: () async => login),
      ),
    );
    await tester.pump();
    login.steps.add(QrStep.show_(modules: List.generate(21 * 21, (i) => i.isEven), width: 21));
    await tester.pump();
    await tester.pump();
    expect(find.text('Scan a code instead'), findsNothing);
  });

  testWidgets('signing in by QR code shows the code, takes the check code, then signs in', (tester) async {
    final login = _Login();
    MiscordClient? result;
    final saved = <MiscordClient>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => result = await showDialog<MiscordClient>(
              context: context,
              builder: (_) => QrLoginDialog(start: () async => login, onSignedIn: (c) async => saved.add(c)),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    login.steps.add(QrStep.show_(modules: List.generate(21 * 21, (i) => i.isEven), width: 21));
    await tester.pump();
    expect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is QrPainter), findsOneWidget);

    login.steps.add(const QrStep.enterCheckCode());
    await tester.pump();
    await tester.enterText(find.byType(TextField), '42');
    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(login.codes, [42]);

    login.steps.add(const QrStep.waitingForApproval(userCode: 'ABCD'));
    await tester.pump();
    expect(find.text('ABCD'), findsOneWidget);

    login.steps.add(const QrStep.done());
    await tester.pumpAndSettle();
    expect(result, same(login.signedIn));
    expect(saved, [login.signedIn]);
  });

  testWidgets('a server that can\'t do it says so', (tester) async {
    final login = _Login();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: QrLoginDialog(start: () async => login),
      ),
    );
    await tester.pump();
    login.steps.addError(AnyhowException("This server doesn't offer signing in with a QR code."));
    await tester.pump();
    expect(find.textContaining('Sign in in the browser instead'), findsOneWidget);
    expect(find.textContaining('AnyhowException'), findsNothing);
  });

  testWidgets('a code that runs out unscanned is replaced by a new one; other failures can be tried again', (
    tester,
  ) async {
    final logins = <_Login>[];
    var now = DateTime(2026, 12, 28, 12);
    clock = () => now;
    addTearDown(() => clock = DateTime.now);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: QrLoginDialog(start: () async => (logins..add(_Login())).last),
      ),
    );
    await tester.pump();
    final code = QrStep.show_(modules: List.generate(21 * 21, (i) => i.isEven), width: 21);
    logins.last.steps.add(code);
    await tester.pump();

    now = now.add(const Duration(minutes: 2));
    logins.last.steps.addError(AnyhowException('sign-in: The rendezvous session was not found and might have expired'));
    await tester.pump();
    await tester.pump();
    expect(logins, hasLength(2), reason: 'started over');
    expect(logins.first.cancelled, isTrue);
    expect(find.textContaining('rendezvous'), findsNothing);
    logins.last.steps.add(code);
    await tester.pump();
    expect(find.byType(CustomPaint), findsWidgets);

    // Failing at once isn't running out: it says why, and can be tried again.
    logins.last.steps.addError(AnyhowException('sign-in: The rendezvous session was not found and might have expired'));
    await tester.pump();
    expect(find.textContaining('The rendezvous session was not found'), findsOneWidget);
    expect(find.textContaining('Stack backtrace'), findsNothing);
    await tester.tap(find.text('Try again'));
    await tester.pump();
    await tester.pump();
    expect(logins, hasLength(3));
    expect(find.textContaining('rendezvous'), findsNothing);
  });
}
