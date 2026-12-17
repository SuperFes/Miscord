import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/catch_up.dart';
import 'package:miscord/src/widgets/mentions_inbox.dart' show MentionPlace;
import 'package:shared_preferences/shared_preferences.dart';

MessageNotification _msg(String room, String id, String sender, String body, int minute, {bool highlight = false}) =>
    MessageNotification(
      roomId: room,
      eventId: id,
      senderId: '@$sender:x',
      senderName: sender,
      isDirect: room == '!b',
      body: body,
      highlight: highlight,
      invite: false,
      timestamp: BigInt.from(1700000000000 + minute * 60000),
    );

class _Fake {
  _Fake(this.rooms);

  List<UnreadRoom> rooms;
  final marked = <List<String>>[];
  var loads = 0;

  CatchUpCalls get calls => CatchUpCalls(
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
    '!d' => 'art-share',
    _ => 'showcase',
  },
  server: switch (r.roomId) {
    '!a' => 'Arcade',
    '!d' => 'Art Club',
    _ => null,
  },
  direct: r.roomId == '!b',
);

Future<void> _show(
  WidgetTester tester,
  _Fake fake, {
  Object? refreshKey,
  List<MessageNotification>? opened,
  List<String>? openedRooms,
  TargetPlatform platform = TargetPlatform.linux,
}) async {
  tester.view.physicalSize = const Size(1000, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: platform),
      home: Scaffold(
        body: CatchUpView(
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
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final dm = UnreadRoom(
    roomId: '!b',
    messages: [_msg('!b', r'$4', 'mira', 'hey', 9)],
    more: false,
    marked: false,
    unseen: 0,
    reason: UnreadReason.direct,
  );
  final general = UnreadRoom(
    roomId: '!a',
    messages: [
      _msg('!a', r'$1', 'jonas', 'round tonight?', 1),
      _msg('!a', r'$2', 'jonas', '9pm in Lounge', 2),
      _msg('!a', r'$3', 'mira', 'I\'m in', 3),
    ],
    more: true,
    marked: false,
    unseen: 0,
    reason: UnreadReason.channel,
  );
  final art = UnreadRoom(
    roomId: '!d',
    messages: [_msg('!d', r'$5', 'sol', 'new sketch, @you?', 4, highlight: true)],
    more: false,
    marked: false,
    unseen: 0,
    reason: UnreadReason.mention,
  );
  const marked = UnreadRoom(
    roomId: '!c',
    messages: [],
    more: false,
    marked: true,
    unseen: 0,
    reason: UnreadReason.marked,
  );

  testWidgets('every unread room, its messages under it, under why it comes there', (tester) async {
    final opened = <MessageNotification>[];
    final openedRooms = <String>[];
    await _show(tester, _Fake([dm, general, marked]), opened: opened, openedRooms: openedRooms);
    expect(find.text('3 conversations · J / K to move, E when done'), findsOneWidget);
    expect(find.text('DIRECT MESSAGES'), findsOneWidget);
    expect(find.text('ARCADE'), findsOneWidget);
    expect(find.text('MARKED UNREAD'), findsOneWidget);
    expect(find.text('general'), findsOneWidget);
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

  testWidgets('a room unread with nothing to show here is listed all the same, to open or be done with', (
    tester,
  ) async {
    const unseen = UnreadRoom(
      roomId: '!u',
      messages: [],
      more: false,
      marked: false,
      unseen: 3,
      reason: UnreadReason.unseen,
    );
    final openedRooms = <String>[];
    await _show(tester, _Fake([unseen]), openedRooms: openedRooms);
    expect(find.text("CAN'T SHOW HERE"), findsOneWidget);
    expect(find.text("3 new messages Miscord can't show here. Open it to see, or mark it done."), findsOneWidget);
    await tester.tap(find.textContaining("can't show here."));
    expect(openedRooms, ['!u']);
  });

  testWidgets('done hides a room, and marks it read once Undo has run out', (tester) async {
    final fake = _Fake([general, dm]);
    await _show(tester, fake);
    await tester.tap(find.text('Done').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('general'), findsNothing);
    expect(find.text('Marked #general read'), findsOneWidget);
    expect(fake.marked, isEmpty, reason: 'Undo is still on offer');

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('general'), findsOneWidget);
    await tester.pump(undoFor * 2);
    expect(fake.marked, isEmpty);

    await tester.tap(find.text('Done').first);
    await tester.pump();
    await tester.pump(undoFor);
    await tester.pumpAndSettle();
    expect(fake.marked, [
      ['!a'],
    ]);
    expect(find.text('1 conversation · J / K to move, E when done'), findsOneWidget);

    await tester.tap(find.byTooltip('Mark all read'));
    await tester.pump();
    expect(find.text('You\'re all caught up'), findsOneWidget);
    await tester.pump(undoFor);
    await tester.pumpAndSettle();
    expect(fake.marked.last, ['!b']);
    // Its time counts from when it's finished coming in, after the last.
    await tester.pump(undoFor);
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing, reason: 'gone with its Undo, tapped or not');
  });

  testWidgets('leaving marks what was done read straight away', (tester) async {
    final fake = _Fake([general]);
    await _show(tester, fake);
    await tester.tap(find.text('Done'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    expect(fake.marked, [
      ['!a'],
    ]);
  });

  testWidgets('J and K move between rooms, E is done with one', (tester) async {
    final fake = _Fake([dm, art, general]);
    await _show(tester, fake);
    // The first J picks the first room.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.pump();
    expect(find.text('art-share'), findsNothing, reason: 'the second room had the focus');
    expect(find.text('Marked #art-share read'), findsOneWidget);
    // The focus moved on to the next one.
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await tester.pump();
    expect(find.text('general'), findsNothing);
    expect(find.text('Mira'), findsOneWidget);
    await tester.pump(undoFor);
    await tester.pumpAndSettle();
    expect(fake.marked.expand((m) => m), containsAll(['!d', '!a']));
  });

  testWidgets('chips show one server, DMs or mentions only', (tester) async {
    await _show(tester, _Fake([dm, art, general]));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Art Club'));
    await tester.pumpAndSettle();
    expect(find.text('art-share'), findsOneWidget);
    expect(find.text('general'), findsNothing);
    expect(find.text('Mira'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'DMs'));
    await tester.pumpAndSettle();
    expect(find.text('Mira'), findsOneWidget);
    expect(find.text('art-share'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Mentions'));
    await tester.pumpAndSettle();
    expect(find.text('art-share'), findsOneWidget);
    expect(find.text('Mira'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Arcade'));
    await tester.pumpAndSettle();
    expect(find.text('general'), findsOneWidget);
  });

  testWidgets('on a phone, a room swipes away', (tester) async {
    final fake = _Fake([general, dm]);
    await _show(tester, fake, platform: TargetPlatform.android);
    expect(find.text('2 conversations'), findsOneWidget);
    await tester.drag(find.text('general'), const Offset(-800, 0));
    await tester.pumpAndSettle();
    expect(find.text('general'), findsNothing);
    expect(find.text('Marked #general read'), findsOneWidget);
  });

  testWidgets('scrolled past, rooms are marked read where chosen, and stay put', (tester) async {
    await setReadOnScroll(true);
    addTearDown(() => readOnScroll.value = false);
    final many = [
      for (var i = 0; i < 8; i++)
        UnreadRoom(
          roomId: '!r$i',
          messages: [for (var j = 0; j < 4; j++) _msg('!r$i', '\$$i-$j', 'p$j', 'line $j of room $i', j * 10)],
          more: false,
          marked: false,
          unseen: 0,
          reason: UnreadReason.channel,
        ),
    ];
    final fake = _Fake(many);
    await _show(tester, fake);
    await tester.drag(find.byType(ListView).last, const Offset(0, -900));
    await tester.pumpAndSettle();
    final read = fake.marked.expand((m) => m).toList();
    expect(read, contains('!r0'));
    expect(read, isNot(contains('!r7')));
    // Back up, they're still there, read.
    await tester.drag(find.byType(ListView).last, const Offset(0, 1800));
    await tester.pumpAndSettle();
    expect(find.text('line 0 of room 0'), findsOneWidget);
    expect(find.text('Read'), findsWidgets);
    expect((await SharedPreferences.getInstance()).getBool('catch_up_read_on_scroll'), isTrue);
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

  test('welcome back says how long, how much and where', () {
    expect(
      welcomeBackText(const Duration(days: 3, hours: 2), (
        dms: 2,
        channels: 14,
        mentions: 3,
        servers: ['Arcade', 'Art Club', 'Books', 'Pets'],
      )),
      'You were away 3 days: new messages in 2 DMs and 14 channels in Arcade, Art Club and 2 more, 3 mentions of you.',
    );
    expect(
      welcomeBackText(const Duration(hours: 9), (dms: 1, channels: 0, mentions: 1, servers: const [])),
      'You were away 9 hours: new messages in 1 DM, 1 mentioning you.',
    );
    expect(awayFor(const Duration(days: 20)), '2 weeks');
  });

  testWidgets('the welcome back leads into Catch up', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Scaffold(
          body: WelcomeBack(
            away: const Duration(days: 1),
            news: (dms: 0, channels: 3, mentions: 0, servers: const ['Arcade']),
            onCatchUp: () => opened++,
          ),
        ),
      ),
    );
    expect(find.text('You were away 1 day: new messages in 3 channels in Arcade.'), findsOneWidget);
    await tester.tap(find.text('Catch up'));
    expect(opened, 1);
  });

  test('which rooms each chip lets through, and the headings', () {
    final dmPlace = _place(dm);
    expect(passes(const DmsOnly(), dm, dmPlace), isTrue);
    expect(passes(const DmsOnly(), general, _place(general)), isFalse);
    expect(passes(const MentionsOnly(), art, _place(art)), isTrue);
    expect(passes(const OneServer('Arcade'), general, _place(general)), isTrue);
    expect(sectionTitle(UnreadReason.channel, _place(general)), 'Arcade');
    expect(sectionTitle(UnreadReason.channel, dmPlace), 'Other conversations');
    expect(sectionTitle(UnreadReason.thread, dmPlace), 'Threads you follow');
  });
}
