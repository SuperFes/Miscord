import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/media.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/screens/roles_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/profile_card.dart';
import 'package:miscord/src/widgets/roles.dart';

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

const _kai = '@kai:example.org';

Future<void> _card(WidgetTester tester, FakeClient client, {String userId = _kai, MemberRole? role}) async {
  tester.view.physicalSize = const Size(900, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(
        body: MediaScope(
          cache: MediaCache(FixtureMedia()),
          child: Center(
            child: ProfileCard(
              user: (userId: userId, name: null, avatarUrl: null, role: role),
              load: () => client.userCard(userId: userId),
              loadRoles: () => client.serverRoles(serverId: '!haven'),
              loadMemberSince: () => client.memberSince(serverId: '!haven', userId: userId),
              setRole: (roleId, has) =>
                  client.setRoleMembers(serverId: '!haven', roleId: roleId, userIds: [userId], has: has),
            ),
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
}

Future<void> _memberList(WidgetTester tester, FakeClient client, List<String> calls) async {
  tester.view.physicalSize = const Size(900, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(
        body: MediaScope(
          cache: MediaCache(FixtureMedia()),
          child: Align(
            alignment: Alignment.centerRight,
            child: MemberList(
              groups: const [
                MemberGroup(
                  name: 'Members',
                  members: [Member(userId: _kai, name: 'Kai')],
                ),
              ],
              roles: client.serverRolesValue,
              onSetRole: (m, role, has) => calls.add('${has ? 'give' : 'take'} ${role.id} ${m.userId}'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('a profile card lists someone\'s roles, and gives and takes them', (tester) async {
    final client = FakeClient();
    await _card(tester, client);
    expect(find.text('ROLES'), findsOneWidget);
    expect(find.text('Moderator'), findsOneWidget);

    await tester.tap(find.byTooltip('Add role'));
    await _settle(tester);
    // Only roles they don't have are offered.
    expect(find.widgetWithText(MenuItemButton, 'Moderator'), findsNothing);
    await tester.tap(find.widgetWithText(MenuItemButton, 'Event Host'));
    await _settle(tester);
    expect(client.serverCalls, ['give !role-host $_kai']);
    expect(find.byType(ServerRoleChip), findsNWidgets(2));

    await tester.tap(find.widgetWithText(ServerRoleChip, 'Moderator'));
    await _settle(tester);
    expect(client.serverCalls.last, 'take !role-mod $_kai');
    expect(find.text('Moderator'), findsNothing);
  });

  testWidgets('a card in a server says when they joined it, or nothing when that can\'t be told', (tester) async {
    final client = FakeClient();
    await _card(tester, client);
    expect(find.text('MEMBER SINCE'), findsOneWidget);
    expect(find.text('Mar 3, 2025'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _card(tester, FakeClient()..memberSinceValue = null, userId: '@mira:example.org');
    expect(find.text('MEMBER SINCE'), findsNothing);
  });

  testWidgets('without roles, a card shows their power in the room beside "+"', (tester) async {
    final client = FakeClient();
    await _card(
      tester,
      client,
      userId: '@mira:example.org',
      role: MemberRole(name: 'Owner', rank: 100),
    );
    expect(find.text('ROLES'), findsOneWidget);
    expect(find.text('ROLE'), findsNothing);
    expect(find.text('Owner'), findsOneWidget);
    expect(find.byTooltip('Add role'), findsOneWidget);
  });

  testWidgets('without the power to, a card only lists roles', (tester) async {
    final client = FakeClient()..serverRolesValue = ServerRoles(roles: sampleRoles.roles, canManage: false);
    await _card(tester, client);
    expect(find.text('Moderator'), findsOneWidget);
    expect(find.byTooltip('Add role'), findsNothing);
    await tester.tap(find.text('Moderator'));
    await _settle(tester);
    expect(client.serverCalls, isEmpty);
  });

  testWidgets('roles are given and taken from a member\'s menu', (tester) async {
    final calls = <String>[];
    await _memberList(tester, FakeClient(), calls);
    await tester.tap(find.text('Kai'), buttons: kSecondaryButton);
    await _settle(tester);
    await tester.tap(find.text('Roles'));
    await _settle(tester);
    // Kai is a moderator: ticked.
    expect(
      find.descendant(of: find.widgetWithText(MenuItemButton, 'Moderator'), matching: find.byIcon(Icons.check_rounded)),
      findsOneWidget,
    );
    expect(find.text('@everyone'), findsNothing);
    await tester.tap(find.text('Contributor'));
    await _settle(tester);
    expect(calls, ['give !role-dev $_kai']);

    await tester.tap(find.text('Kai'), buttons: kSecondaryButton);
    await _settle(tester);
    await tester.tap(find.text('Roles'));
    await _settle(tester);
    await tester.tap(find.text('Moderator'));
    await _settle(tester);
    expect(calls.last, 'take !role-mod $_kai');
  });

  testWidgets('a member\'s menu has no roles without the power to give them', (tester) async {
    final client = FakeClient()..serverRolesValue = ServerRoles(roles: sampleRoles.roles, canManage: false);
    await _memberList(tester, client, []);
    await tester.tap(find.text('Kai'), buttons: kSecondaryButton);
    await _settle(tester);
    expect(find.text('Roles'), findsNothing);
  });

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
    // Clear of the save bar.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
    await tester.pump();
    await tester.tap(ban);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Save changes'));
    await _settle(tester);
    expect(client.serverCalls, [
      'role !role-mod Mods #eb459e sendMessages,addReactions,connectVoice,manageMessages,mentionEveryone,invite,kick,ban',
    ]);
  });

  testWidgets('a role is made one members can pick', (tester) async {
    final client = FakeClient();
    await _roles(tester, client);
    await tester.tap(find.text('Moderator'));
    await _settle(tester);
    final pickable = find.byKey(const ValueKey('role-pickable'));
    await tester.scrollUntilVisible(pickable, 100, scrollable: find.byType(Scrollable).first);
    await tester.tap(pickable);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Save changes'));
    await _settle(tester);
    expect(client.serverCalls.last, 'pickable !role-mod true');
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
