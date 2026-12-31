import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/channel_list.dart' show ServerHeader;
import 'package:miscord/src/widgets/join_requests.dart';
import 'package:miscord/src/widgets/server_rail.dart' show MentionBadge, railBadge;
import 'package:miscord/src/widgets/server_setup.dart' show InviteDialog;
import 'package:shared_preferences/shared_preferences.dart';

import 'screenshots/fake_client.dart';

/// Nerd Haven with two people asking to join.
class _AskedClient extends FakeClient {
  @override
  Stream<ServerList> watchServers() {
    final haven = sampleServers.servers.first;
    return Stream.value(
      ServerList(
        servers: [
          Server(
            spaceId: haven.spaceId,
            name: haven.name,
            avatarUrl: haven.avatarUrl,
            channels: haven.channels,
            categories: haven.categories,
            unread: haven.unread,
            muted: haven.muted,
            canManage: haven.canManage,
            canInvite: true,
            shareable: true,
            joinRequests: 2,
            bannerUrl: haven.bannerUrl,
            accentColor: haven.accentColor,
          ),
          ...sampleServers.servers.skip(1),
        ],
        orphans: sampleServers.orphans,
        directMessages: sampleServers.directMessages,
        closedDirectMessages: sampleServers.closedDirectMessages,
        pinnedDms: sampleServers.pinnedDms,
        friends: const [],
        invites: sampleServers.invites,
        appChats: const [],
      ),
    );
  }
}

Future<void> _open(WidgetTester tester, FakeClient client, {String? server = '!haven'}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
      home: HomeScreen(
        client: client,
        media: FixtureMedia(),
        onSessionChanged: () {},
        onLogout: () {},
        initialServer: server,
        initialRoom: server == null ? null : '!miscord',
      ),
    ),
  );
  await _settle(tester);
}

// Not pumpAndSettle: the typing dots in an open channel never stop.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('people asking to join are counted, then let in or turned away', (tester) async {
    final client = _AskedClient()
      ..joinRequestsNow = [
        const JoinRequest(userId: '@ava:example.org', name: 'Ava', reason: 'Friend of Mira'),
        const JoinRequest(userId: '@spam:example.org'),
      ];
    await _open(tester, client);
    expect(
      find.descendant(of: find.byType(ServerHeader), matching: find.widgetWithText(MentionBadge, '2')),
      findsOneWidget,
    );
    await tester.tap(find.text('Nerd Haven'));
    await _settle(tester);
    await tester.tap(find.text('Requests to join'));
    await _settle(tester);
    expect(find.byType(JoinRequestsDialog), findsOneWidget);
    expect(find.text('Ava'), findsOneWidget);
    expect(find.text('“Friend of Mira”'), findsOneWidget);
    await tester.tap(find.byTooltip('Let in').first);
    await _settle(tester);
    expect(find.text('Ava'), findsNothing);
    await tester.tap(find.byTooltip('Turn away'));
    await _settle(tester);
    expect(find.text('Nobody is asking to join right now.'), findsOneWidget);
    expect(client.answered, ['let in @ava:example.org', 'turned away @spam:example.org']);
  });

  testWidgets('people asking to join can\'t be missed: a banner over the channels and the server\'s count', (
    tester,
  ) async {
    final client = _AskedClient()..joinRequestsNow = [const JoinRequest(userId: '@ava:example.org', name: 'Ava')];
    await _open(tester, client);
    expect(find.text('2 people are asking to join'), findsOneWidget);
    final haven = (await client.watchServers().first).servers.first;
    expect(railBadge(haven), haven.unread.highlights.toInt() + 2);
    await tester.tap(
      find.descendant(of: find.byKey(const ValueKey('join-requests-banner')), matching: find.text('Review')),
    );
    await _settle(tester);
    expect(find.byType(JoinRequestsDialog), findsOneWidget);
  });

  testWidgets('the invite answering our knock is accepted for us, and only that one', (tester) async {
    final client = FakeClient();
    SharedPreferences.setMockInitialValues({
      'knocked_rooms.${client.userId()}': ['!cafe'],
    });
    await _open(tester, client);
    expect(client.accepted, ['!cafe']);
    expect(find.text('You\'ve been let into Open Source Café'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('knocked_rooms.${client.userId()}'), isEmpty);
  });

  testWidgets('another account here asking to join doesn\'t accept this one\'s invite', (tester) async {
    SharedPreferences.setMockInitialValues({
      'knocked_rooms.@other:example.org': ['!cafe'],
    });
    final client = FakeClient();
    await _open(tester, client);
    expect(client.accepted, isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('knocked_rooms.@other:example.org'), ['!cafe'], reason: 'still theirs');
  });

  testWidgets('a group DM\'s menu invites people to it', (tester) async {
    await _open(tester, FakeClient(), server: null);
    await tester.tap(find.text('Kai, Lena, Theo'), buttons: kSecondaryButton);
    await _settle(tester);
    await tester.tap(find.text('Invite people'));
    await _settle(tester);
    expect(find.byType(InviteDialog), findsOneWidget);
    expect(find.text('Invite friends to Kai, Lena, Theo'), findsOneWidget);
  });
}
