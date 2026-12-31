import 'dart:async';

import 'package:flutter/gestures.dart' show kSecondaryButton;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/appearance_sync.dart';
import 'package:miscord/src/chat_folders.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/home_list.dart';
import 'package:miscord/src/widgets/notify_menu.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _read = Unread(notifications: BigInt.zero, highlights: BigInt.zero, hasUnread: false);
final _new = Unread(notifications: BigInt.one, highlights: BigInt.zero, hasUnread: true);

RoomSummary _room(String id, String name, {int members = 2, bool unread = false, bool muted = false}) => RoomSummary(
  roomId: id,
  name: name,
  unread: unread ? _new : _read,
  notify: muted ? NotifyLevel.mute : NotifyLevel.all,
  pinned: false,
  memberCount: BigInt.from(members),
);

/// Account data kept in memory, as another device would see it.
class _Account implements AccountSettings {
  final saved = <String>[];
  final _changes = StreamController<String>.broadcast();

  @override
  Stream<String> watch() => _changes.stream;

  @override
  Future<void> save(String json) async {
    saved.add(json);
    _changes.add(json);
  }
}

void main() {
  final mira = _room('!mira', 'Mira', unread: true);
  final boss = _room('!boss', 'Boss');
  final team = _room('!team', 'Team', members: 5, unread: true);
  final quiet = _room('!quiet', 'Quiet', members: 4, muted: true, unread: true);
  final lounge = _room('!lounge', 'Lounge', members: 30);

  test('a folder takes its own, whole kinds, and leaves out muted or read', () {
    final work = const ChatFolder(id: 'w', name: 'Work', rooms: ['!boss']);
    expect(work.has(boss, ChatKind.people), isTrue);
    expect(work.has(mira, ChatKind.people), isFalse);
    final groups = const ChatFolder(id: 'g', name: 'Groups', kinds: {ChatKind.groups});
    expect(groups.has(team, ChatKind.groups), isTrue);
    expect(groups.has(quiet, ChatKind.groups), isTrue);
    expect(groups.copyWith(exclude: {ChatExclusion.muted}).has(quiet, ChatKind.groups), isFalse);
    final unreadOnly = const ChatFolder(
      id: 'u',
      name: 'Unread',
      kinds: {ChatKind.people, ChatKind.groups, ChatKind.rooms},
      exclude: {ChatExclusion.read},
    );
    expect(unreadOnly.has(mira, ChatKind.people), isTrue);
    expect(unreadOnly.has(boss, ChatKind.people), isFalse);
    expect(work.withRoom('!mira', true).rooms, ['!boss', '!mira']);
    expect(work.withRoom('!boss', false).rooms, isEmpty);
  });

  test('folders are read as written, and nonsense is left out', () {
    const folders = [
      ChatFolder(id: 'w', name: 'Work', emoji: '💼', rooms: ['!boss'], exclude: {ChatExclusion.muted}),
      ChatFolder(id: 'f', name: 'Family', kinds: {ChatKind.groups}),
    ];
    expect(parseChatFolders(encodeChatFolders(folders)), folders);
    expect(parseChatFolders('nope'), isEmpty);
    expect(
      parseChatFolders(
        '{"folders":[{"id":"a","name":" "},{"id":"b","name":"B","kinds":["people","bots"]},'
        '{"id":"b","name":"Again"}]}',
      ),
      [
        const ChatFolder(id: 'b', name: 'B', kinds: {ChatKind.people}),
      ],
    );
  });

  testWidgets('Home shows a folder\'s conversations, and one is put in from its menu', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final account = _Account();
    final folders = ChatFolders(account);
    addTearDown(folders.dispose);
    await folders.change(const [
      ChatFolder(id: 'w', name: 'Work', rooms: ['!boss']),
      ChatFolder(id: 'g', name: 'Groups', kinds: {ChatKind.groups}, exclude: {ChatExclusion.muted}),
    ]);
    addTearDown(() => openChatFolder.value = null);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: HomeList(
            list: ServerList(
              servers: const [],
              orphans: [lounge],
              directMessages: [mira, boss, team, quiet],
              closedDirectMessages: const [],
              pinnedDms: const [],
              friends: const [],
              invites: const [],
              appChats: const [],
            ),
            selected: null,
            chatFolders: folders,
            onOpen: (_) {},
            onInvite: (_) {},
            onAccept: (_) async {},
            onDecline: (_) async {},
            onNewMessage: () {},
            notify: NotifyActions(
              setLevel: (_, _) {},
              markRead: (_) {},
              setServerLevel: (_, _) {},
              markServerRead: (_) {},
            ),
          ),
        ),
      ),
    );
    // All: everything; the groups folder counts its one unread.
    for (final name in ['Mira', 'Boss', 'Team', 'Quiet', 'Lounge']) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    expect(find.descendant(of: find.byKey(const ValueKey('folder-g')), matching: find.text('1')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('folder-g')));
    await tester.pumpAndSettle();
    expect(find.text('Team'), findsOneWidget);
    expect(find.text('Quiet'), findsNothing, reason: 'muted, left out');
    expect(find.text('Mira'), findsNothing);
    expect(find.text('Lounge'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('folder-w')));
    await tester.pumpAndSettle();
    expect(find.text('Boss'), findsOneWidget);
    expect(find.text('Mira'), findsNothing);

    // Mira, put in Work from her menu, in All.
    await tester.tap(find.byKey(const ValueKey('folder-all')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mira'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('in-folder-w')));
    await tester.pumpAndSettle();
    expect(folders.value.first.rooms, ['!boss', '!mira']);
    expect(account.saved.last, contains('!mira'));
    await tester.tap(find.byKey(const ValueKey('folder-w')));
    await tester.pumpAndSettle();
    expect(find.text('Mira'), findsOneWidget);
  });

  testWidgets('a folder is made with a name and its conversations', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final account = _Account();
    final folders = ChatFolders(account);
    addTearDown(folders.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: HomeList(
            list: ServerList(
              servers: const [],
              orphans: const [],
              directMessages: [mira, boss],
              closedDirectMessages: const [],
              pinnedDms: const [],
              friends: const [],
              invites: const [],
              appChats: const [],
            ),
            selected: null,
            chatFolders: folders,
            onOpen: (_) {},
            onInvite: (_) {},
            onAccept: (_) async {},
            onDecline: (_) async {},
            onNewMessage: () {},
            notify: NotifyActions(
              setLevel: (_, _) {},
              markRead: (_) {},
              setServerLevel: (_, _) {},
              markServerRead: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('folder-new')));
    await tester.pumpAndSettle();
    final save = find.byKey(const ValueKey('folder-save'));
    expect(tester.widget<FilledButton>(save).onPressed, isNull, reason: 'no name or conversations yet');
    await tester.enterText(find.byKey(const ValueKey('folder-name')), 'Family');
    await tester.tap(find.byKey(const ValueKey('folder-room-!mira')));
    await tester.pump();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(folders.value, hasLength(1));
    expect(folders.value.single.name, 'Family');
    expect(folders.value.single.rooms, ['!mira']);
    expect(find.byKey(ValueKey('folder-${folders.value.single.id}')), findsOneWidget);

    // Changed with a right click, then deleted.
    await tester.tap(find.byKey(ValueKey('folder-${folders.value.single.id}')), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('Change folder'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('folder-delete')));
    await tester.pumpAndSettle();
    expect(folders.value, isEmpty);
  });
}
