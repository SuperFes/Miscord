import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge.dart' show AnyhowException;
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/auth.dart';
import 'package:miscord/src/rust/api/client.dart';
import 'package:miscord/src/screens/qr_login_dialog.dart';
import 'package:miscord/src/theme.dart';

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

void main() {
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
}
