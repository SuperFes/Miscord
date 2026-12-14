import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/delete_account.dart';

/// Opens the dialog with [delete], keeping what it came back with.
Future<List<DeleteAccountOutcome?>> _open(
  WidgetTester tester, {
  required Future<SignOut> Function(String? password, bool erase) delete,
  List<Uri>? opened,
  bool onServicePage = false,
}) async {
  final outcomes = <DeleteAccountOutcome?>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => outcomes.add(
            await showDialog<DeleteAccountOutcome>(
              context: context,
              builder: (_) => DeleteAccountDialog(
                userId: '@kai:example.org',
                delete: delete,
                open: (url) async => opened?.add(url),
                onServicePage: onServicePage,
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return outcomes;
}

FilledButton _button(WidgetTester tester, String label) =>
    tester.widget<FilledButton>(find.widgetWithText(FilledButton, label));

void main() {
  testWidgets('says what goes and stays, and waits for the name', (tester) async {
    final asked = <(String?, bool)>[];
    final outcomes = await _open(
      tester,
      delete: (password, erase) async {
        asked.add((password, erase));
        return switch (password) {
          null => const SignOut.needsPassword(),
          'right' => const SignOut.done(),
          _ => const SignOut.wrongPassword(),
        };
      },
    );
    expect(find.text('Delete your account?'), findsOneWidget);
    expect(find.text('WHAT GOES'), findsOneWidget);
    expect(find.text('WHAT STAYS'), findsOneWidget);
    expect(_button(tester, 'Delete account').onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'someone');
    await tester.pump();
    expect(_button(tester, 'Delete account').onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'Kai ');
    await tester.ensureVisible(find.byKey(const ValueKey('erase')));
    await tester.tap(find.byKey(const ValueKey('erase')));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete account'));
    await tester.pumpAndSettle();

    // Then the password: a wrong one stays, the right one deletes it.
    expect(find.text('Enter your password to delete your account. This is the last step.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'wrong');
    await tester.tap(find.widgetWithText(FilledButton, 'Delete account').last);
    await tester.pumpAndSettle();
    expect(find.text('That password isn\'t right.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'right');
    await tester.tap(find.widgetWithText(FilledButton, 'Delete account').last);
    await tester.pumpAndSettle();

    expect(asked, [(null, true), ('wrong', true), ('right', true)]);
    expect(outcomes, [DeleteAccountOutcome.deleted]);
    expect(find.byType(DeleteAccountDialog), findsNothing);
  });

  testWidgets('an account on an authentication service finishes on its page', (tester) async {
    final opened = <Uri>[];
    final outcomes = await _open(
      tester,
      onServicePage: true,
      opened: opened,
      delete: (_, _) async => const SignOut.accountPage('https://auth.example.org/account?action=x'),
    );
    // Its page asks about messages itself.
    expect(find.byKey(const ValueKey('erase')), findsNothing);
    await tester.enterText(find.byType(TextField), 'kai');
    await tester.pump();
    await tester.tap(find.text('Continue on your account page'));
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse('https://auth.example.org/account?action=x')]);
    expect(outcomes, [DeleteAccountOutcome.onAccountPage]);
  });

  testWidgets('a failure is said, and it can be tried again', (tester) async {
    var tries = 0;
    await _open(
      tester,
      delete: (_, _) async {
        tries++;
        throw Exception('server down');
      },
    );
    await tester.enterText(find.byType(TextField), 'kai');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete account'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Couldn\'t delete it'), findsOneWidget);
    expect(_button(tester, 'Delete account').onPressed, isNotNull);
    expect(tries, 1);
  });
}
