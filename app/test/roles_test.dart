import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/media.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/screens/roles_screen.dart';
import 'package:miscord/src/theme.dart';

import 'screenshots/fake_client.dart';

Future<void> _roles(WidgetTester tester, FakeClient client) async {
  tester.view.physicalSize = const Size(900, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: MediaScope(
        cache: MediaCache(FixtureMedia()),
        child: RolesScreen(client: client, serverId: '!haven'),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  testWidgets('roles are listed most senior first, with how many have each', (tester) async {
    await _roles(tester, FakeClient());
    expect(find.text('ROLES — 3'), findsOneWidget);
    expect(find.text('2 members'), findsWidgets);
    expect(find.text('1 member'), findsOneWidget);
    expect(find.text('Default permissions for every member'), findsOneWidget);
    final y = [
      for (final name in ['Moderator', 'Contributor', 'Event Host']) tester.getTopLeft(find.text(name)).dy,
    ];
    expect(y, orderedEquals([...y]..sort()));
  });

  testWidgets('a role is created from its name', (tester) async {
    final client = FakeClient();
    await _roles(tester, client);
    await tester.tap(find.text('Create role'));
    await _settle(tester);
    await tester.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)), ' Helpers ');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await _settle(tester);
    expect(client.serverCalls, ['role new Helpers - sendMessages,addReactions,connectVoice,invite']);
  });

  testWidgets('roles are dragged into order', (tester) async {
    final client = FakeClient();
    await _roles(tester, client);
    final handle = find.byIcon(Icons.drag_indicator_rounded);
    expect(handle, findsNWidgets(3));
    final gesture = await tester.startGesture(tester.getCenter(handle.first));
    await tester.pump(const Duration(milliseconds: 100));
    // One row down: past Contributor, not Event Host.
    final row = tester.getTopLeft(find.text('Contributor')).dy - tester.getTopLeft(find.text('Moderator')).dy;
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(Offset(0, row / 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await _settle(tester);
    expect(client.serverCalls, ['order roles !role-dev,!role-mod,!role-host']);
  });

  testWidgets('a role\'s name, colour and permissions are saved together', (tester) async {
    final client = FakeClient();
    await _roles(tester, client);
    await tester.tap(find.text('Moderator'));
    await _settle(tester);
    expect(find.byType(RoleEditor), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Moderator'), 'Mods');
    await tester.tap(find.byTooltip('#eb459e'));
    await tester.pump();
    final ban = find.widgetWithText(SwitchListTile, 'Ban members');
    await tester.scrollUntilVisible(ban, 100, scrollable: find.byType(Scrollable).first);
    await tester.tap(ban);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Save changes'));
    await _settle(tester);
    expect(client.serverCalls, [
      'role !role-mod Mods #eb459e sendMessages,addReactions,connectVoice,manageMessages,mentionEveryone,invite,kick,ban',
    ]);
  });

  testWidgets('people are given a role and have it taken away', (tester) async {
    final client = FakeClient();
    await _roles(tester, client);
    await tester.tap(find.text('Moderator'));
    await _settle(tester);
    final page = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(find.text('Delete role'), 200, scrollable: page);
    expect(find.text('MEMBERS — 2'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove from role').first);
    await _settle(tester);
    expect(client.serverCalls, ['take !role-mod @kai:example.org']);
    expect(find.text('MEMBERS — 1'), findsOneWidget);

    await tester.tap(find.text('Add members'));
    await _settle(tester);
    // Only people without the role are offered.
    expect(find.descendant(of: find.byType(Dialog), matching: find.text('Sam')), findsNothing);
    await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text('Theo')));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await _settle(tester);
    expect(client.serverCalls.last, 'give !role-mod @theo:example.org');
    expect(find.text('MEMBERS — 2'), findsOneWidget);
  });

  testWidgets('deleting a role asks first', (tester) async {
    final client = FakeClient();
    await _roles(tester, client);
    await tester.tap(find.text('Event Host'));
    await _settle(tester);
    await tester.scrollUntilVisible(find.text('Delete role'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Delete role'));
    await _settle(tester);
    expect(find.text('Delete Event Host?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await _settle(tester);
    expect(client.serverCalls, ['delete role !role-host']);
    expect(find.byType(RoleEditor), findsNothing);
  });

  testWidgets('@everyone has permissions only', (tester) async {
    final client = FakeClient();
    await _roles(tester, client);
    await tester.tap(find.text('@everyone'));
    await _settle(tester);
    expect(find.text('ROLE NAME'), findsNothing);
    expect(find.text('Administrator'), findsNothing);
    expect(find.text('Delete role'), findsNothing);
    await tester.tap(find.widgetWithText(SwitchListTile, 'Create invite'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Save changes'));
    await _settle(tester);
    expect(client.serverCalls, ['role everyone @everyone - sendMessages,addReactions,connectVoice']);
  });

  testWidgets('without the power to, roles are only looked at', (tester) async {
    final client = FakeClient()..serverRolesValue = ServerRoles(roles: sampleRoles.roles, canManage: false);
    await _roles(tester, client);
    expect(find.text('Create role'), findsNothing);
    expect(find.byIcon(Icons.drag_indicator_rounded), findsNothing);
    await tester.tap(find.text('Moderator'));
    await _settle(tester);
    expect(find.text('Add members'), findsNothing);
    expect(find.byTooltip('Remove from role'), findsNothing);
  });
}
