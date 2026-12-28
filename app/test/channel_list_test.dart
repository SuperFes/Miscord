import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:miscord/src/appearance_sync.dart';
import 'package:miscord/src/clock.dart';
import 'package:miscord/src/followed_threads.dart';
import 'package:miscord/src/server_folders.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/themes.dart';
import 'package:miscord/src/widgets/channel_list.dart';
import 'package:miscord/src/widgets/server_rail.dart';
import 'package:miscord/src/widgets/server_setup.dart';

import 'screenshots/fake_client.dart';

final _none = Unread(notifications: BigInt.zero, highlights: BigInt.zero, hasUnread: false);

Channel _channel(String id, {bool unread = false, int mentions = 0, bool joined = true}) => Channel(
  roomId: id,
  name: id.substring(1),
  kind: ChannelKind.text,
  joined: joined,
  suggested: false,
  via: const [],
  unread: Unread(notifications: BigInt.from(mentions), highlights: BigInt.from(mentions), hasUnread: unread),
  notify: NotifyLevel.all,
  private: false,
  announcement: false,
  nsfw: false,
  stage: false,
);

Server _server({bool manage = false, List<Channel> loose = const []}) => Server(
  spaceId: '!server',
  name: 'Rustaceans',
  channels: [_channel('!rules'), ...loose],
  categories: [
    Category(
      spaceId: '!text',
      name: 'Text',
      unread: _none,
      canManage: manage,
      private: false,
      channels: [_channel('!general'), _channel('!memes', unread: true, mentions: 3)],
    ),
    if (manage)
      Category(
        spaceId: '!voice',
        name: 'Voice',
        unread: _none,
        canManage: true,
        private: true,
        channels: [_channel('!lounge')],
      ),
  ],
  unread: _none,
  muted: false,
  canManage: manage,
  canInvite: false,
  shareable: false,
  joinRequests: 0,
);

/// Everything in order, categories' channels in braces.
String _layout(Server s) => [
  ...s.channels.map((c) => c.name),
  for (final cat in s.categories) '${cat.name}{${cat.channels.map((c) => c.name).join(' ')}}',
].join(' ');

ServerActions _actions(Future<void> Function(Server, String, {String? into, String? before}) arrange) => ServerActions(
  invite: (_) {},
  createChannel: (_, _) {},
  createCategory: (_) {},
  deleteChannel: (_, _, _) {},
  deleteCategory: (_, _) {},
  leave: (_) {},
  settings: (_) {},
  editChannel: (_, _, _) {},
  editCategory: (_, _) {},
  arrange: arrange,
);

/// Drags [from] with the mouse and lets go [dy] pixels into the row [to].
Future<void> _drag(WidgetTester tester, String from, String to, double dy) async {
  final gesture = await tester.startGesture(tester.getCenter(find.text(from)), kind: PointerDeviceKind.mouse);
  await gesture.moveBy(const Offset(0, 20));
  await tester.pump();
  final target = tester.getRect(
    find.ancestor(of: find.text(to), matching: find.byWidgetPredicate((w) => w is DragTarget)).first,
  );
  await gesture.moveTo(Offset(target.center.dx, target.top + dy));
  await tester.pump();
  await gesture.up();
  await tester.pump();
}

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    theme: buildTheme(Brightness.dark),
    home: Scaffold(body: SizedBox(width: 300, child: child)),
  ),
);

void main() {
  testWidgets('a forum\'s followed posts are folded under it until opened, but for the one open', (tester) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => SharedPreferences.setMockInitialValues({}));
    resetOpenedForums();
    addTearDown(resetOpenedForums);
    final newest = sampleThreads.first.latest!.timestampMs.toInt();
    clock = () => DateTime.fromMillisecondsSinceEpoch(newest);
    addTearDown(() => clock = DateTime.now);
    final client = FakeClient()
      ..accountSettings[FollowedThreads.kind] = jsonEncode({
        'rooms': {
          '!miscord': [r'$lena-icon'],
        },
      });
    final followed = FollowedThreads(client, ClientAccountSettings(client, FollowedThreads.kind));
    addTearDown(followed.dispose);
    final c = _channel('!miscord');
    final forum = Channel(
      roomId: c.roomId,
      name: 'showcase',
      kind: ChannelKind.forum,
      joined: true,
      suggested: false,
      via: const [],
      unread: c.unread,
      notify: c.notify,
      private: false,
      announcement: false,
      nsfw: false,
      stage: false,
    );
    final plain = _server();
    final server = Server(
      spaceId: plain.spaceId,
      name: plain.name,
      channels: [forum],
      categories: const [],
      unread: plain.unread,
      muted: false,
      canManage: false,
      canInvite: false,
      shareable: false,
      joinRequests: 0,
    );
    final shown = ValueNotifier<ShownThread?>(null);
    addTearDown(shown.dispose);
    Widget list(String? selected) => ChannelList(
      server: server,
      selected: selected,
      onSelect: (_) {},
      activitySelected: false,
      onActivity: () {},
      followed: followed,
      shownThread: shown,
    );
    await _pump(tester, list(null));
    followed.of('!miscord');
    await tester.pumpAndSettle();
    expect(followed.of('!miscord'), hasLength(1));
    expect(find.byType(FollowedThreadRow), findsNothing);

    await tester.tap(find.byKey(const ValueKey('forum-fold-!miscord')));
    await tester.pumpAndSettle();
    expect(find.byType(FollowedThreadRow), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getStringList('opened_forums'), ['!miscord']);

    await tester.tap(find.byKey(const ValueKey('forum-fold-!miscord')));
    await tester.pumpAndSettle();
    expect(find.byType(FollowedThreadRow), findsNothing);

    // Folded, the post open beside the forum still shows.
    shown.value = (roomId: '!miscord', rootId: r'$lena-icon');
    await _pump(tester, list('!miscord'));
    await tester.pumpAndSettle();
    expect(find.byType(FollowedThreadRow), findsOneWidget);
  });

  testWidgets('a server\'s accent colour fills its selected channel', (tester) async {
    final plain = _server();
    final tinted = Server(
      spaceId: plain.spaceId,
      name: plain.name,
      channels: plain.channels,
      categories: plain.categories,
      unread: plain.unread,
      muted: false,
      canManage: false,
      canInvite: false,
      shareable: false,
      joinRequests: 0,
      accentColor: '#eb459e',
    );
    await _pump(
      tester,
      ChannelList(server: tinted, selected: '!general', onSelect: (_) {}, activitySelected: false, onActivity: () {}),
    );
    final row = tester.widget<AnimatedContainer>(
      find.ancestor(of: find.text('general'), matching: find.byType(AnimatedContainer)).first,
    );
    // In a shade suited to the theme: still pink, and nearer its accent.
    final shown = (row.decoration! as ShapeDecoration).color!;
    final theme = legibleColors(MiscordColors.dark);
    expect(shown, legibleAccent(serverColor(const Color(0xFFEB459E), theme)).$1);
    expect(hueDistance(shown, const Color(0xFFEB459E)), lessThan(10));
  });

  testWidgets('renders loose channels, category headers and mention badges', (tester) async {
    await _pump(
      tester,
      ChannelList(server: _server(), selected: null, onSelect: (_) {}, activitySelected: false, onActivity: () {}),
    );
    expect(find.text('Rustaceans'), findsOneWidget);
    expect(find.text('rules'), findsOneWidget);
    expect(find.text('Text'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('Activity'), findsOneWidget);
  });

  testWidgets('a temporary channel shows a timer saying when it goes', (tester) async {
    final ends = DateTime.now().add(const Duration(hours: 2));
    final temporary = _server(
      loose: [
        Channel(
          roomId: '!party',
          name: 'party',
          kind: ChannelKind.voice,
          joined: true,
          suggested: false,
          via: const [],
          unread: _none,
          notify: NotifyLevel.all,
          private: false,
          announcement: false,
          nsfw: false,
          stage: false,
          expires: BigInt.from(ends.millisecondsSinceEpoch),
        ),
      ],
    );
    await _pump(
      tester,
      ChannelList(server: temporary, selected: null, onSelect: (_) {}, activitySelected: false, onActivity: () {}),
    );
    expect(find.byKey(const ValueKey('temporary-!party')), findsOneWidget);
    expect(find.byKey(const ValueKey('temporary-!rules')), findsNothing);
  });

  testWidgets('collapsing a category keeps unread and selected channels visible', (tester) async {
    await _pump(
      tester,
      ChannelList(server: _server(), selected: null, onSelect: (_) {}, activitySelected: false, onActivity: () {}),
    );
    await tester.tap(find.text('Text'));
    await tester.pumpAndSettle();
    expect(find.text('general'), findsNothing);
    expect(find.text('memes'), findsOneWidget);
  });

  testWidgets('a collapsed category stays so when the list comes back, and after a restart', (tester) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => SharedPreferences.setMockInitialValues({}));
    Widget list() =>
        ChannelList(server: _server(), selected: null, onSelect: (_) {}, activitySelected: false, onActivity: () {});
    await _pump(tester, list());
    await tester.tap(find.text('Text'));
    await tester.pumpAndSettle();
    await _pump(tester, const SizedBox());
    await _pump(tester, list());
    await tester.pumpAndSettle();
    expect(find.text('general'), findsNothing);
    // A restart: read from the device.
    resetCollapsedCategories();
    await _pump(tester, const SizedBox());
    await _pump(tester, list());
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pumpAndSettle();
    expect(find.text('general'), findsNothing);
  });

  testWidgets('tapping a channel reports it', (tester) async {
    Channel? picked;
    await _pump(
      tester,
      ChannelList(
        server: _server(),
        selected: null,
        onSelect: (c) => picked = c,
        activitySelected: false,
        onActivity: () {},
      ),
    );
    await tester.tap(find.text('general'));
    expect(picked?.roomId, '!general');
  });

  test('server initials', () {
    expect(initials('Rust Programming Language'), 'RPL');
    expect(initials('matrix'), 'M');
    expect(initials('!abc:server'), 'AS');
    expect(initials('Nieminen (Joseph, he/him)'), 'NJH');
  });

  testWidgets('a private category has a lock by its name', (tester) async {
    await _pump(
      tester,
      ChannelList(
        server: _server(manage: true),
        selected: null,
        onSelect: (_) {},
        activitySelected: false,
        onActivity: () {},
      ),
    );
    final lock = find.byIcon(Icons.lock_rounded);
    expect(lock, findsOneWidget);
    expect(tester.getCenter(lock).dy, closeTo(tester.getCenter(find.text('Voice')).dy, 2));
  });

  group('rearrange', () {
    final s = _server(manage: true);
    test('moves a channel within its category', () {
      expect(
        _layout(rearrange(s, '!memes', into: '!text', before: '!general')),
        'rules Text{memes general} Voice{lounge}',
      );
    });
    test('moves a channel between categories and out of them', () {
      expect(_layout(rearrange(s, '!general', into: '!voice')), 'rules Text{memes} Voice{lounge general}');
      expect(_layout(rearrange(s, '!lounge', before: '!rules')), 'lounge rules Text{general memes} Voice{}');
    });
    test('moves categories among themselves', () {
      expect(_layout(rearrange(s, '!voice', before: '!text')), 'rules Voice{lounge} Text{general memes}');
    });
  });

  group('dragging', () {
    // Dragging is for desktops.
    final desktop = TargetPlatformVariant.only(TargetPlatform.linux);

    Future<List<String>> pumpList(WidgetTester tester, {required bool manage, Completer<void>? done}) async {
      final calls = <String>[];
      await tester.binding.setSurfaceSize(const Size(300, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await _pump(
        tester,
        ChannelList(
          server: _server(manage: manage),
          selected: null,
          onSelect: (_) {},
          activitySelected: false,
          onActivity: () {},
          actions: _actions((server, item, {into, before}) {
            calls.add('$item ${into ?? '-'} ${before ?? '-'}');
            return done?.future ?? Future.value();
          }),
        ),
      );
      return calls;
    }

    List<String> shown(WidgetTester tester) => [
      for (final e in find.byType(Text).evaluate())
        if ((e.widget as Text).data case final t?
            when const {'rules', 'general', 'memes', 'lounge', 'Text', 'Voice'}.contains(t))
          t,
    ];

    testWidgets('a channel dropped on the top half of another goes before it, at once', (tester) async {
      final done = Completer<void>();
      final calls = await pumpList(tester, manage: true, done: done);
      await _drag(tester, 'memes', 'general', 4);
      expect(calls, ['!memes !text !general']);
      // Shown moved before the server confirms it.
      expect(shown(tester), ['rules', 'Text', 'memes', 'general', 'Voice', 'lounge']);
      done.complete();
      await tester.pumpAndSettle();
    }, variant: desktop);

    testWidgets('the bottom half goes after, and a category header takes it to the top', (tester) async {
      final calls = await pumpList(tester, manage: true);
      await _drag(tester, 'rules', 'general', 30);
      await _drag(tester, 'lounge', 'Text', 4);
      expect(calls, ['!rules !text !memes', '!lounge !text !general']);
    }, variant: desktop);

    testWidgets('categories go before or after one another', (tester) async {
      final calls = await pumpList(tester, manage: true);
      await _drag(tester, 'Voice', 'Text', 2);
      expect(calls, ['!voice - !text']);
    }, variant: desktop);

    testWidgets('dropping a channel where it already is does nothing', (tester) async {
      final calls = await pumpList(tester, manage: true);
      await _drag(tester, 'memes', 'general', 30);
      expect(calls, isEmpty);
    }, variant: desktop);

    testWidgets('on a phone, channels move in arrange mode, picked up with a press', (tester) async {
      final calls = await pumpList(tester, manage: true);
      expect(find.byWidgetPredicate((w) => w is Draggable), findsNothing, reason: 'long press opens menus');
      await tester.tap(find.byType(SidebarHeader));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Arrange channels'));
      await tester.pumpAndSettle();
      expect(find.text('Press and drag channels and categories to move them'), findsOneWidget);
      expect(find.byWidgetPredicate((w) => w is LongPressDraggable), findsWidgets);

      final gesture = await tester.startGesture(tester.getCenter(find.text('memes')));
      await tester.pump(const Duration(milliseconds: 300));
      await gesture.moveBy(const Offset(0, 10));
      await tester.pump();
      final target = tester.getRect(
        find.ancestor(of: find.text('general'), matching: find.byWidgetPredicate((w) => w is DragTarget)).first,
      );
      await gesture.moveTo(Offset(target.center.dx, target.top + 4));
      await tester.pump();
      await gesture.up();
      await tester.pump();
      expect(calls, ['!memes !text !general']);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byWidgetPredicate((w) => w is Draggable), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('nothing drags without permission', (tester) async {
      final calls = await pumpList(tester, manage: false);
      expect(find.byWidgetPredicate((w) => w is Draggable), findsNothing);
      await _drag(tester, 'memes', 'general', 4);
      expect(calls, isEmpty);
    }, variant: desktop);
  });
}
