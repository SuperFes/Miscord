import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/screens/reauth_screen.dart';
import 'package:miscord/src/theme.dart';

void main() {
  testWidgets('signing back in asks for the password, and says when it\'s wrong', (tester) async {
    final tried = <String>[];
    var signedOut = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: ReauthScreen(
          userId: '@sam:example.org',
          onPassword: (p) async {
            tried.add(p);
            if (p != 'right') throw 'Invalid password';
          },
          onSignOut: () => signedOut = true,
        ),
      ),
    );
    expect(find.textContaining('@sam:example.org'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'wrong');
    await tester.tap(find.text('Sign in'));
    await tester.pump();
    expect(find.text('Couldn\'t sign in: Invalid password.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'right');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(tried, ['wrong', 'right']);
    expect(find.textContaining('Couldn\'t sign in'), findsNothing);
    await tester.tap(find.text('Sign out instead'));
    expect(signedOut, isTrue);
  });
}
