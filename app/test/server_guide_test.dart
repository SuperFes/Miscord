import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/screens/server_guide.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/room_view.dart';

import 'screenshots/fake_client.dart';

Server _withGuide(Server s, {required bool guide}) => Server(
  spaceId: s.spaceId,
  name: s.name,
  avatarUrl: s.avatarUrl,
  channels: s.channels,
  categories: s.categories,
  unread: s.unread,
  muted: s.muted,
  canManage: s.canManage,
  canInvite: s.canInvite,
  shareable: s.shareable,
  joinRequests: s.joinRequests,
  bannerUrl: s.bannerUrl,
  accentColor: s.accentColor,
  welcomeChannel: s.welcomeChannel,
  tagline: guide ? 'Where nerds hang out' : null,
  hasGuide: guide,
);

class _Client extends FakeClient {
  _Client({required this.guide});

  ServerGuide? guide;
  final looked = <String>[];

  @override
  Stream<ServerList> watchServers() => Stream.value(
    ServerList(
      servers: [for (final s in sampleServers.servers) _withGuide(s, guide: s.spaceId == '!haven' && guide != null)],
      orphans: sampleServers.orphans,
      directMessages: sampleServers.directMessages,
      closedDirectMessages: sampleServers.closedDirectMessages,
      pinnedDms: sampleServers.pinnedDms,
      friends: const [],
      invites: sampleServers.invites,
      appChats: const [],
    ),
  );

  @override
  Future<ServerLook> serverLook({required String serverId}) async {
    looked.add(serverId);
    return ServerLook(
      tagline: serverId == '!cafe' ? 'Coffee and code' : 'Where nerds hang out',
      splashUrl: 'mxc://example.org/landscape',
      guide: serverId == '!haven' ? guide : null,
    );
  }

  @override
  Future<void> setServerGuide({required String serverId, ServerGuide? guide}) async => this.guide = guide;
}

const _guide = ServerGuide(
  welcome: 'Welcome to the Haven!',
  rules: ['Be kind', 'No spoilers outside #spoilers'],
  channels: [GuideChannel(roomId: '!showcase', note: 'Show off what you made')],
);

Future<void> _open(WidgetTester tester, _Client client) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
      home: HomeScreen(client: client, media: FixtureMedia(), onSessionChanged: () {}, onLogout: () {}),
    ),
  );
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  testWidgets('the guide shows its welcome, rules and channels to start in', (tester) async {
    final client = _Client(guide: _guide);
    await _open(tester, client);
    await tester.tap(find.byTooltip('Nerd Haven'));
    await _settle(tester);

    await tester.tap(find.text('Server Guide'));
    await _settle(tester);
    expect(find.byType(ServerGuideView), findsOneWidget);
    expect(find.text('Where nerds hang out'), findsOneWidget);
    expect(find.text('Welcome to the Haven!'), findsOneWidget);
    expect(find.text('No spoilers outside #spoilers'), findsOneWidget);
    expect(find.text('Show off what you made'), findsOneWidget);

    await tester.tap(find.text('Show off what you made'));
    await _settle(tester);
    expect(tester.widget<RoomView>(find.byType(RoomView)).roomId, '!showcase');
  });

  testWidgets('no guide row without a guide; managers set one up from the menu', (tester) async {
    final client = _Client(guide: null);
    await _open(tester, client);
    await tester.tap(find.byTooltip('Nerd Haven'));
    await _settle(tester);
    expect(find.text('Server Guide'), findsNothing);

    await tester.tap(find.text('Nerd Haven').first);
    await _settle(tester);
    await tester.tap(find.text('Server guide'));
    await _settle(tester);
    expect(find.byType(ServerGuideEditor), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Welcome! Here\'s how things work around here…'), 'Hi all');
    await tester.enterText(find.widgetWithText(TextField, 'A rule'), 'Be kind');
    await tester.tap(find.text('# general'));
    await _settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'What #general is for'), 'Chat about anything');
    await tester.tap(find.text('Save'));
    await _settle(tester);

    expect(client.guide?.welcome, 'Hi all');
    expect(client.guide?.rules, ['Be kind']);
    expect(client.guide?.channels, [const GuideChannel(roomId: '!general', note: 'Chat about anything')]);
    // Back to the guide, as saved.
    expect(find.byType(ServerGuideView), findsOneWidget);
    expect(find.text('Chat about anything'), findsOneWidget);
  });

  testWidgets('roles members may pick are taken and dropped from the guide', (tester) async {
    final client = _Client(guide: _guide);
    await _open(tester, client);
    await tester.tap(find.byTooltip('Nerd Haven'));
    await _settle(tester);
    await tester.tap(find.text('Server Guide'));
    await _settle(tester);
    expect(find.text('Pick your roles'), findsOneWidget);
    final gamers = find.byKey(const ValueKey('pick !role-gamers'));
    expect(tester.widget<FilterChip>(gamers).selected, isFalse);
    await tester.tap(gamers);
    await _settle(tester);
    expect(client.serverCalls.last, 'pick !role-gamers');
    expect(tester.widget<FilterChip>(gamers).selected, isTrue);
    await tester.tap(gamers);
    await _settle(tester);
    expect(client.serverCalls.last, 'drop !role-gamers');
  });

  testWidgets('no roles to pick, no section', (tester) async {
    final client = _Client(guide: _guide)..pickable.clear();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: PickRoles(client: client, serverId: '!haven'),
        ),
      ),
    );
    await _settle(tester);
    expect(find.text('Pick your roles'), findsNothing);
  });

  testWidgets('a server invite shows its tagline', (tester) async {
    final client = _Client(guide: null);
    await _open(tester, client);
    await tester.tap(find.text('Open Source Café').first);
    await _settle(tester);
    expect(client.looked, contains('!cafe'));
    expect(find.text('Coffee and code'), findsOneWidget);
  });
}
