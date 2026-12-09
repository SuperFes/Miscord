import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/mentions_inbox.dart' show MentionPlace;
import 'package:miscord/src/widgets/unreads_view.dart';

MessageNotification _msg(String room, String id, String sender, String body, int minute) => MessageNotification(
  roomId: room,
  eventId: id,
  senderId: '@$sender:x',
  senderName: sender,
  isDirect: false,
  body: body,
  highlight: false,
  invite: false,
  timestamp: BigInt.from(1700000000000 + minute * 60000),
);

class _Fake {
  _Fake(this.rooms);

  List<UnreadRoom> rooms;
  final marked = <List<String>>[];
  var loads = 0;

  UnreadsCalls get calls => UnreadsCalls(
    load: () async {
      loads++;
      return rooms;
    },
    markRead: (ids) async {
      marked.add(ids);
      rooms = [...rooms.where((r) => !ids.contains(r.roomId))];
    },
  );
}

MentionPlace _place(UnreadRoom r) => (
  name: switch (r.roomId) {
    '!a' => 'general',
    '!b' => 'Mira',
    _ => 'showcase',
  },
  server: r.roomId == '!a' ? 'Arcade' : null,
  direct: r.roomId == '!b',
);

Future<void> _show(
  WidgetTester tester,
  _Fake fake, {
  Object? refreshKey,
  List<MessageNotification>? opened,
  List<String>? openedRooms,
}) async {
  tester.view.physicalSize = const Size(1000, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
      home: Scaffold(
        body: UnreadsView(
          calls: fake.calls,
          place: _place,
          refreshKey: refreshKey,
          onOpen: (m) => opened?.add(m),
          onOpenRoom: (r) => openedRooms?.add(r),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final general = UnreadRoom(
    roomId: '!a',
    messages: [
      _msg('!a', r'$1', 'jonas', 'round tonight?', 1),
      _msg('!a', r'$2', 'jonas', '9pm in Lounge', 2),
      _msg('!a', r'$3', 'mira', 'I\'m in', 3),
    ],
    more: true,
    marked: false,
  );
  final dm = UnreadRoom(roomId: '!b', messages: [_msg('!b', r'$4', 'mira', 'hey', 9)], more: false, marked: false);
  const marked = UnreadRoom(roomId: '!c', messages: [], more: false, marked: true);

  testWidgets('every unread room, its messages under it', (tester) async {
    final opened = <MessageNotification>[];
    final openedRooms = <String>[];
    await _show(tester, _Fake([dm, general, marked]), opened: opened, openedRooms: openedRooms);
    expect(find.text('3 conversations'), findsOneWidget);
    expect(find.text('general'), findsOneWidget);
    expect(find.text('Arcade'), findsOneWidget);
    expect(find.text('Mira'), findsOneWidget);
    expect(find.text('9pm in Lounge'), findsOneWidget);
    expect(find.text('jonas'), findsOneWidget, reason: 'one name over consecutive messages');
    expect(find.text('Earlier unread messages are in the channel'), findsOneWidget);
    expect(find.text('Marked unread'), findsOneWidget);

    await tester.tap(find.text('9pm in Lounge'));
    expect(opened.single.eventId, r'$2');
    await tester.tap(find.text('Marked unread'));
    expect(openedRooms, ['!c']);
  });

  testWidgets('one room marked read, then the rest', (tester) async {
    final fake = _Fake([general, dm]);
    await _show(tester, fake);
    await tester.tap(find.text('Mark read').first);
    await tester.pumpAndSettle();
    expect(fake.marked, [
      ['!a'],
    ]);
    expect(find.text('general'), findsNothing);
    expect(find.text('1 conversation'), findsOneWidget);

    await tester.tap(find.byTooltip('Mark all read'));
    await tester.pumpAndSettle();
    expect(fake.marked.last, ['!b']);
    expect(find.text('You\'re all caught up'), findsOneWidget);
  });

  testWidgets('looks again once things change, after syncs settle', (tester) async {
    final fake = _Fake([general]);
    await _show(tester, fake, refreshKey: 1);
    expect(fake.loads, 1);
    fake.rooms = [general, dm];
    await _show(tester, fake, refreshKey: 2);
    await _show(tester, fake, refreshKey: 3);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(fake.loads, 2);
    expect(find.text('hey'), findsOneWidget);
  });
}
