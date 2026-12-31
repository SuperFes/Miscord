import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/client.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/home_list.dart';
import 'package:miscord/src/widgets/new_message_dialog.dart';
import 'package:miscord/src/widgets/notify_menu.dart';
import 'package:miscord/src/widgets/roles.dart';

final _none = Unread(notifications: BigInt.zero, highlights: BigInt.zero, hasUnread: false);

RoomSummary _dm({int members = 2, LastMessage? last, Unread? unread, NotifyLevel notify = NotifyLevel.all}) =>
    RoomSummary(
      roomId: '!dm',
      name: 'Mira',
      unread: unread ?? _none,
      notify: notify,
      lastMessage: last,
      pinned: false,
      memberCount: BigInt.from(members),
    );

LastMessage _last(String body, {bool own = false}) => LastMessage(
  senderId: own ? '@me:example.org' : '@mira:example.org',
  senderName: own ? 'Me' : 'Mira',
  body: body,
  timestamp: BigInt.zero,
  own: own,
);

const _invite = Invite(
  roomId: '!cafe',
  name: 'Café',
  isServer: true,
  isDirect: false,
  inviterId: '@mira:example.org',
  inviterName: 'Mira',
  request: false,
  friendRequest: false,
  filtered: false,
);

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  home: Scaffold(body: child),
);

class _Client implements MiscordClient {
  final started = <List<String>>[];

  @override
  String? userId() => '@me:example.org';

  @override
  Future<List<Profile>> searchUsers({required String term}) async => [
    const Profile(userId: '@kai:example.org', displayName: 'Kai'),
  ];

  @override
  Future<String> startDm({required List<String> userIds}) async {
    started.add(userIds);
    return '!new';
  }

  @override
  Future<String> noteToSelf() async => '!notes';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('DM preview', () {
    test('ours say "You:", a group names the sender', () {
      expect(dmPreview(_dm(last: _last('hi', own: true))), 'You: hi');
      expect(dmPreview(_dm(members: 1, last: _last('milk', own: true)), selfNote: true), 'milk');
      expect(dmPreview(_dm(last: _last('hi'))), 'hi');
      expect(dmPreview(_dm(members: 3, last: _last('hi'))), 'Mira: hi');
      expect(dmPreview(_dm(last: _last('* Mira waves'))), '* Mira waves');
    });

    test('a quiet group shows its size', () {
      expect(dmPreview(_dm(members: 4)), '4 members');
      expect(dmPreview(_dm()), '');
    });

    test('every unread message counts, except when muted', () {
      final unread = Unread(notifications: BigInt.from(3), highlights: BigInt.one, hasUnread: true);
      expect(dmBadgeCount(_dm(unread: unread)), 3);
      expect(dmBadgeCount(_dm(unread: unread, notify: NotifyLevel.mute)), 0);
    });
  });

  testWidgets('DM times: clock today, then yesterday, weekday, date', (tester) async {
    await tester.pumpWidget(_app(const SizedBox()));
    final context = tester.element(find.byType(SizedBox));
    final now = DateTime(2026, 11, 27, 15);
    String at(DateTime t) => dmTime(context, t, now: now);
    expect(at(DateTime(2026, 11, 27, 9, 5)), '9:05 AM');
    expect(at(DateTime(2026, 11, 26, 23)), 'Yesterday');
    expect(at(DateTime(2026, 11, 23)), 'Mon');
    expect(at(DateTime(2026, 11, 3)), 'Nov 3');
    expect(at(DateTime(2025, 12, 30)), 'Dec 30, 2025');
  });

  testWidgets('invites accept, decline and open from the home list', (tester) async {
    final calls = <String>[];
    await tester.pumpWidget(
      _app(
        SizedBox(
          width: 300,
          child: HomeList(
            list: ServerList(
              servers: const [],
              orphans: const [],
              directMessages: const [],
              closedDirectMessages: const [],
              pinnedDms: const [],
              friends: const [],
              invites: const [_invite],
              appChats: const [],
            ),
            selected: null,
            onOpen: (_) {},
            onInvite: (i) => calls.add('open ${i.roomId}'),
            onAccept: (i) async => calls.add('accept ${i.roomId}'),
            onDecline: (i) async => calls.add('decline ${i.roomId}'),
            onNewMessage: () => calls.add('new'),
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
    expect(find.text('INVITES — 1'), findsOneWidget);
    expect(find.text('Server invite from Mira'), findsOneWidget);
    await tester.tap(find.text('Café'));
    await tester.tap(find.byTooltip('Accept'));
    await tester.pump();
    await tester.tap(find.byTooltip('Decline'));
    await tester.pump();
    await tester.tap(find.text('Find or start a conversation'));
    expect(calls, ['open !cafe', 'accept !cafe', 'decline !cafe', 'new']);
  });

  testWidgets('Catch up is offered only while something is unread, or it\'s open', (tester) async {
    Widget list({required int unread, bool open = false}) => _app(
      SizedBox(
        width: 300,
        child: HomeList(
          list: ServerList(
            servers: const [],
            orphans: const [],
            directMessages: const [],
            closedDirectMessages: const [],
            pinnedDms: const [],
            friends: const [],
            invites: const [],
            appChats: const [],
          ),
          selected: null,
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
          onUnreads: () {},
          unreadRooms: unread,
          unreadsSelected: open,
        ),
      ),
    );
    await tester.pumpWidget(list(unread: 2));
    expect(find.text('Catch up'), findsOneWidget);
    await tester.pumpWidget(list(unread: 0, open: true));
    expect(find.text('Catch up'), findsOneWidget, reason: 'still where it was while it\'s open');
    await tester.pumpWidget(list(unread: 0));
    expect(find.text('Catch up'), findsNothing);
  });

  testWidgets('new message: pick someone and start the DM', (tester) async {
    final client = _Client();
    StartedDm? started;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => started = await showNewMessageDialog(context, client),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);

    // A full ID the directory doesn't list is offered as well.
    await tester.enterText(find.byType(TextField), '@far:elsewhere.org');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('@far:elsewhere.org'), findsNWidgets(2));
    expect(find.text('Kai'), findsOneWidget);

    await tester.tap(find.text('Kai'));
    await tester.pump();
    await tester.tap(find.text('Message'));
    await tester.pumpAndSettle();
    expect(client.started, [
      ['@kai:example.org'],
    ]);
    expect(started, (roomId: '!new', name: 'Kai', group: false, selfNote: false));
  });

  test('the note to self is the DM whose person is us', () {
    final notes = RoomSummary(
      roomId: '!notes',
      name: 'Note to self',
      unread: _none,
      notify: NotifyLevel.all,
      pinned: false,
      memberCount: BigInt.one,
      dmPartner: '@me:example.org',
    );
    expect(isNoteToSelf(notes, '@me:example.org'), isTrue);
    expect(isNoteToSelf(notes, '@kai:example.org'), isFalse);
    expect(isNoteToSelf(notes, null), isFalse);
  });

  testWidgets('new message: the note to self is offered before searching', (tester) async {
    final client = _Client();
    StartedDm? started;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => started = await showNewMessageDialog(context, client),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('Note to self'), findsOneWidget);

    // Searching hides it; clearing brings it back.
    await tester.enterText(find.byType(TextField), 'ka');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Note to self'), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();

    await tester.tap(find.text('Note to self'));
    await tester.pumpAndSettle();
    expect(started, (roomId: '!notes', name: 'Note to self', group: false, selfNote: true));
    expect(client.started, isEmpty);
  });

  testWidgets('members can be messaged from their menu, but not ourselves', (tester) async {
    final messaged = <String>[];
    Member member(String id, String name) => Member(userId: id, name: name);
    await tester.pumpWidget(
      _app(
        MemberList(
          me: '@me:example.org',
          onMessage: (m) => messaged.add(m.userId),
          groups: [
            MemberGroup(name: 'Members', members: [member('@kai:example.org', 'Kai'), member('@me:example.org', 'Me')]),
          ],
        ),
      ),
    );
    await tester.tap(find.text('Kai'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Message'));
    await tester.pumpAndSettle();
    expect(messaged, ['@kai:example.org']);

    await tester.tap(find.text('Me'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('Message'), findsNothing);
  });
}
