import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/verify_session.dart';

import 'screenshots/fake_client.dart';

/// A client whose server asks for [auth] before resetting, and takes
/// only [password].
class _ResettingClient extends FakeClient {
  _ResettingClient(this.auth);

  final IdentityResetAuth auth;
  static const password = 'hunter2';
  final asked = <String>[];

  @override
  Future<IdentityResetAuth> startIdentityReset() async {
    asked.add('start');
    return auth;
  }

  @override
  Future<void> finishIdentityReset({String? password}) async {
    asked.add('finish ${password ?? '-'}');
    if (auth is IdentityResetAuth_Password && password != _ResettingClient.password) {
      throw Exception('Invalid password');
    }
  }

  @override
  Future<void> cancelIdentityReset() async => asked.add('cancel');

  @override
  Future<String> enableRecovery({String? passphrase}) async {
    asked.add('recovery');
    return 'EsTc NeWk eyAb CdEf';
  }
}

Future<void> _open(WidgetTester tester, FakeClient client) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => VerifyDialog(client: client),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Lost your recovery key and every other session?'));
  await tester.pumpAndSettle();
  expect(find.text('Reset your identity'), findsOneWidget);
  expect(find.textContaining('can\'t be read again'), findsOneWidget);
}

void main() {
  testWidgets('a lost identity is reset with the password, then gets a new recovery key', (tester) async {
    final client = _ResettingClient(const IdentityResetAuth.password());
    await _open(tester, client);
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'wrong');
    await tester.pump();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(find.textContaining('That password didn\'t work'), findsOneWidget);

    await tester.enterText(find.byType(TextField), _ResettingClient.password);
    await tester.pump();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(find.text('Your identity is new: set up backup'), findsOneWidget);
    await tester.tap(find.text('Set up'));
    await tester.pumpAndSettle();
    expect(find.text('EsTc NeWk eyAb CdEf'), findsOneWidget);
    expect(client.asked, ['start', 'finish wrong', 'finish hunter2', 'recovery']);
  });

  testWidgets('cancelling before the reset asks nothing of the server, after it gives up', (tester) async {
    final client = _ResettingClient(const IdentityResetAuth.password());
    await _open(tester, client);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(client.asked, isEmpty);

    await _open(tester, client);
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Reset your identity'), findsNothing);
    expect(client.asked, ['start', 'cancel']);
  });

  testWidgets('a server that can\'t be answered here says so', (tester) async {
    final client = _ResettingClient(const IdentityResetAuth.unsupported());
    await _open(tester, client);
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(find.textContaining('in a way Miscord can\'t offer here'), findsOneWidget);
  });

  testWidgets('one that asks nothing goes straight to the new key', (tester) async {
    final client = _ResettingClient(const IdentityResetAuth.none());
    await _open(tester, client);
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(find.text('Your identity is new: set up backup'), findsOneWidget);
  });
}
