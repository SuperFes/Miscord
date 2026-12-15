import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/invite_rules.dart';

import 'screenshots/fake_client.dart';

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  testWidgets('people and servers chosen are kept, and taken off again', (tester) async {
    final client = FakeClient();
    await tester.pumpWidget(_app(InviteRulesSection(client: client)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('invite-add')), findsNothing, reason: 'no list while anyone may');

    await tester.tap(find.byKey(const ValueKey('invite-chosen')));
    await tester.pumpAndSettle();
    expect(client.inviteRulesNow.mode, InviteMode.chosen);

    await tester.enterText(find.byKey(const ValueKey('invite-add')), 'ann');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('A person is @name:server.'), findsNothing, reason: 'a bare word is a server');
    expect(client.inviteRulesNow.servers, ['ann']);

    await tester.enterText(find.byKey(const ValueKey('invite-add')), '@ann');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('A person is @name:server.'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('invite-add')), '@ann:example.org');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(client.inviteRulesNow.users, ['@ann:example.org']);
    expect(find.byKey(const ValueKey('invite-allowed-@ann:example.org')), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('invite-allowed-@ann:example.org')),
        matching: find.byIcon(Icons.clear),
      ),
    );
    await tester.pumpAndSettle();
    expect(client.inviteRulesNow.users, isEmpty);

    await tester.tap(find.byKey(const ValueKey('invite-nobody')));
    await tester.pumpAndSettle();
    expect(client.inviteRulesNow.mode, InviteMode.nobody);
    expect(client.inviteRulesNow.servers, isEmpty, reason: 'lists go with the mode');
  });

  testWidgets('rules another app made are said to be kept', (tester) async {
    final client = FakeClient()..inviteRulesNow = const InviteRules(mode: InviteMode.custom, users: [], servers: []);
    await tester.pumpWidget(_app(InviteRulesSection(client: client)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('invite-custom')), findsOneWidget);
  });
}
