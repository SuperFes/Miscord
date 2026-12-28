import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/server_events.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/event_repeat.dart';
import 'package:miscord/src/widgets/server_events.dart';
import 'package:miscord/src/widgets/calendar_feed.dart' show everyServerFeed, goingFeed;
import 'package:miscord/src/l10n.dart';
import 'package:miscord/src/widgets/server_setup.dart' show pickPicture;

import 'screenshots/fake_client.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Nerd Haven with its events open.
Future<FakeClient> _events(WidgetTester tester, {FakeClient? client}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final fake = client ?? FakeClient();
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
      home: HomeScreen(
        client: fake,
        media: FixtureMedia(),
        onSessionChanged: () {},
        onLogout: () {},
        initialServer: '!haven',
        initialRoom: '!miscord',
      ),
    ),
  );
  await _settle(tester);
  await tester.tap(find.text('Events'));
  await _settle(tester);
  return fake;
}

Finder _inCard(String title, Finder what) => find.descendant(
  of: find.ancestor(of: find.text(title), matching: find.byType(EventCard)),
  matching: what,
);

/// A 1x1 PNG.
const _png = [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01, //
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41, //
  0x54,
  0x78,
  0x9C,
  0x63,
  0xF8,
  0xCF,
  0xC0,
  0xF0,
  0x1F,
  0x00,
  0x05,
  0x00,
  0x01,
  0xFF,
  0x89,
  0x99,
  0x3D,
  0x1D,
  0x00,
  0x00, //
  0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];

void main() {
  testWidgets('the sidebar says how many events are coming, and opens them', (tester) async {
    await _events(tester);
    expect(find.byType(ServerEventsView), findsOneWidget);
    expect(find.text('Game night: co-op chaos'), findsOneWidget);
    expect(find.text('Rust reading group, chapter 9'), findsOneWidget);
    expect(find.text('2 going · 1 interested'), findsOneWidget);
    expect(find.text('Hacking Hangout'), findsWidgets, reason: 'the voice channel, by name');
  });

  testWidgets('going and interested are answered at once, and taken back', (tester) async {
    final client = await _events(tester);
    await tester.tap(_inCard('Rust reading group, chapter 9', find.text('Going')));
    await _settle(tester);
    expect(client.eventAnswers, [('reading-group', Going.going)]);
    expect(find.text('1 going · 1 interested'), findsOneWidget, reason: 'counted before the server says so');

    await tester.tap(_inCard('Rust reading group, chapter 9', find.text('Going')));
    await _settle(tester);
    expect(client.eventAnswers.last, ('reading-group', null), reason: 'tapped again, not going after all');
  });

  testWidgets('an event is made in a voice channel and announced in the announcements channel', (tester) async {
    final client = await _events(tester);
    await tester.tap(find.text('Create event').first);
    await _settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Game night'), 'Movie night');
    await tester.tap(find.widgetWithText(FilledButton, 'Create event').last);
    await _settle(tester);
    final (id, draft, announceIn) = client.savedEvents.single;
    expect(id, isNull);
    expect(draft.title, 'Movie night');
    expect(draft.place, const EventPlace.channel('!hangout'));
    final start = DateTime.fromMillisecondsSinceEpoch(draft.startMs.toInt());
    expect(start.hour, 19, reason: 'tomorrow evening, unless changed');
    expect(announceIn, '!announcements');
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('an event gets a cover picture, shown on its card', (tester) async {
    pickEventCover = () async => (Uint8List.fromList(_png), 'cover.png');
    addTearDown(() => pickEventCover = pickPicture);
    final fake = FakeClient();
    final first = fake.serverEventsValue.first;
    fake.serverEventsValue = [
      ServerEvent(
        id: first.id,
        serverId: first.serverId,
        title: first.title,
        startMs: first.startMs,
        firstStartMs: first.firstStartMs,
        endMs: first.endMs,
        place: first.place,
        cancelled: false,
        creator: first.creator,
        cover: 'mxc://fake/old.png',
      ),
    ];
    await _events(tester, client: fake);
    expect(_inCard(first.title, find.byKey(const ValueKey('event-cover'))), findsOneWidget);

    await tester.tap(find.text('Create event').first);
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('event-cover-add')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('event-cover-remove')), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Game night'), 'Movie night');
    await tester.tap(find.widgetWithText(FilledButton, 'Create event').last);
    await _settle(tester);
    expect(fake.savedEvents.single.$2.cover, 'mxc://fake/cover.png');
  });

  testWidgets('an event needs a name', (tester) async {
    final client = await _events(tester);
    await tester.tap(find.text('Create event').first);
    await _settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Create event').last);
    await _settle(tester);
    expect(find.text('Give it a name.'), findsOneWidget);
    expect(client.savedEvents, isEmpty);
  });

  testWidgets('cancelling asks first', (tester) async {
    final client = await _events(tester);
    await tester.tap(_inCard('Game night: co-op chaos', find.byTooltip('More')));
    await _settle(tester);
    await tester.tap(find.text('Cancel event'));
    await _settle(tester);
    expect(find.text('Cancel Game night: co-op chaos?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Cancel event'));
    await _settle(tester);
    expect(client.cancelledEvents, ['game-night']);
  });

  testWidgets('who may not manage events can answer them, but not make them', (tester) async {
    await _events(tester, client: FakeClient()..canManageEvents = false);
    expect(find.text('Create event'), findsNothing);
    expect(find.byTooltip('More'), findsNothing);
    expect(_inCard('Game night: co-op chaos', find.text('Going')), findsOneWidget);
  });

  testWidgets('an announcement in a channel is the event\'s card, its text while it loads', (tester) async {
    final client = FakeClient();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: EventAnnouncementCard(
            client: client,
            serverId: '!haven',
            eventId: 'game-night',
            body: '📅 Game night: co-op chaos\nTomorrow at 8 PM',
            channelName: (_) => 'Hacking Hangout',
          ),
        ),
      ),
    );
    expect(find.text('📅 Game night: co-op chaos\nTomorrow at 8 PM'), findsOneWidget);
    await _settle(tester);
    expect(find.byType(EventCard), findsOneWidget);
    expect(find.text('Game night: co-op chaos'), findsOneWidget);
    await tester.tap(find.text('Interested'));
    await _settle(tester);
    expect(client.eventAnswers, [('game-night', Going.interested)]);
  });

  test('an event as an iCalendar file: UTC times, its text escaped, long lines folded', () {
    final event = ServerEvent(
      id: 'game-night',
      serverId: '!haven:example.org',
      title: 'Game night; co-op, chaos',
      description: 'Bring a headset.\nAnd snacks.',
      startMs: BigInt.from(DateTime.utc(2026, 12, 13, 3).millisecondsSinceEpoch),
      firstStartMs: BigInt.from(DateTime.utc(2026, 12, 13, 3).millisecondsSinceEpoch),
      endMs: BigInt.from(DateTime.utc(2026, 12, 13, 6).millisecondsSinceEpoch),
      cancelled: true,
      creator: '@mira:example.org',
    );
    final ics = eventIcs(event, place: '🔊 Hacking Hangout', serverName: 'Nerd Haven', now: DateTime.utc(2026, 12, 7));
    final lines = ics.split('\r\n');
    expect(lines.first, 'BEGIN:VCALENDAR');
    expect(lines, contains('DTSTART:20261213T030000Z'));
    expect(lines, contains('DTEND:20261213T060000Z'));
    expect(lines, contains(r'SUMMARY:Game night\; co-op\, chaos'));
    expect(lines, contains('STATUS:CANCELLED'));
    expect(lines, contains('UID:game-night@haven.example.org'));
    expect(ics, contains('LOCATION:🔊 Hacking Hangout'));
    expect(
      ics.replaceAll('\r\n ', ''),
      contains('DESCRIPTION:Bring a headset.\\nAnd snacks.\\n\\nIn Nerd Haven on Miscord'),
    );
    expect(lines.every((l) => l.length <= 75), isTrue, reason: 'folded');
  });

  testWidgets('an event can be made to repeat, every other week say', (tester) async {
    final client = await _events(tester);
    await tester.tap(find.text('Create event').first);
    await _settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Game night'), 'Movie night');
    await tester.ensureVisible(find.byKey(const ValueKey('repeat')));
    await tester.tap(find.byKey(const ValueKey('repeat')));
    await _settle(tester);
    await tester.tap(find.textContaining('Every other').last);
    await _settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Create event').last);
    await _settle(tester);
    expect(sameRepeat(client.savedEvents.single.$2.repeat, makeRepeat(RepeatEvery.week, interval: 2)), isTrue);
  });

  testWidgets('an event can repeat on the second Saturday of every month, from the start it has', (tester) async {
    final client = await _events(tester);
    await tester.tap(find.text('Create event').first);
    await _settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Game night'), 'Board games');
    await tester.ensureVisible(find.byKey(const ValueKey('repeat')));
    await tester.tap(find.byKey(const ValueKey('repeat')));
    await _settle(tester);
    // The fixtures' tomorrow evening is a weekday; its suggestion names it,
    // or calls it the last one when it's a fifth (as on Dec 29, 2026).
    final start = DateTime.fromMillisecondsSinceEpoch(client.serverEventsValue.first.startMs.toInt());
    final want = nthInMonth(start) > 4 ? -1 : nthInMonth(start);
    final nth = want < 0 ? 'last' : ['first', 'second', 'third', 'fourth'][want - 1];
    final label = 'Monthly on the $nth ${repeatWeekdays[start.weekday - 1]}';
    await tester.tap(find.text(label).last);
    await _settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Create event').last);
    await _settle(tester);
    final saved = client.savedEvents.single.$2.repeat!;
    expect(saved.every, RepeatEvery.month);
    expect(saved.days, [RepeatDay(weekday: start.weekday, nth: want)]);
  });

  testWidgets('a custom repeat: the first and third Monday of every other month, ten times', (tester) async {
    final client = await _events(tester);
    await tester.tap(find.text('Create event').first);
    await _settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Game night'), 'Planning');
    await tester.ensureVisible(find.byKey(const ValueKey('repeat')));
    await tester.tap(find.byKey(const ValueKey('repeat')));
    await _settle(tester);
    await tester.tap(find.text('Custom…').last);
    await _settle(tester);
    await tester.enterText(find.byKey(const ValueKey('repeat-interval')), '2');
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('repeat-every')));
    await _settle(tester);
    await tester.tap(find.byWidgetPredicate((w) => w is Text && (w.data ?? '').startsWith('month')).last);
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('repeat-by-weekday')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('repeat-weekday')));
    await _settle(tester);
    await tester.tap(find.text('Monday').last);
    await _settle(tester);
    for (final n in [1, 2, 3, 4, -1]) {
      final chip = find.byKey(ValueKey('repeat-nth-$n'));
      final on = tester.widget<FilterChip>(chip).selected;
      if (on != (n == 1 || n == 3)) {
        await tester.ensureVisible(chip);
        await tester.tap(chip);
        await _settle(tester);
      }
    }
    await tester.ensureVisible(find.byKey(const ValueKey('repeat-after')));
    await tester.tap(find.byKey(const ValueKey('repeat-after')));
    await _settle(tester);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('repeat-summary'))).data,
      'Every other month on the first and third Monday, 10 times',
    );
    await tester.tap(find.byKey(const ValueKey('repeat-done')));
    await _settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Create event').last);
    await _settle(tester);
    final saved = client.savedEvents.single.$2.repeat!;
    expect((saved.every, saved.interval, saved.count), (RepeatEvery.month, 2, 10));
    expect(saved.days, const [RepeatDay(weekday: 1, nth: 1), RepeatDay(weekday: 1, nth: 3)]);
  });

  testWidgets('one time of a repeating event can be skipped', (tester) async {
    final fake = FakeClient();
    final first = fake.serverEventsValue.first;
    fake.serverEventsValue = [
      ServerEvent(
        id: first.id,
        serverId: first.serverId,
        title: first.title,
        startMs: first.startMs,
        firstStartMs: first.firstStartMs,
        endMs: first.endMs,
        place: first.place,
        cancelled: false,
        creator: first.creator,
        repeat: makeRepeat(RepeatEvery.week),
      ),
    ];
    await _events(tester, client: fake);
    await tester.tap(find.byTooltip('More').first);
    await _settle(tester);
    await tester.tap(find.text('Skip this one'));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('skip-event-confirm')));
    await _settle(tester);
    expect(fake.skippedEventTimes, [(first.id, first.startMs)]);
  });

  FakeClient weekly() {
    final fake = FakeClient();
    final first = fake.serverEventsValue.first;
    fake.serverEventsValue = [
      ServerEvent(
        id: first.id,
        serverId: first.serverId,
        title: first.title,
        startMs: first.startMs,
        firstStartMs: first.firstStartMs,
        endMs: first.endMs,
        place: first.place,
        cancelled: false,
        creator: first.creator,
        repeat: makeRepeat(RepeatEvery.week),
      ),
    ];
    return fake;
  }

  testWidgets('a repeating event is answered for every time, or just the one showing', (tester) async {
    final fake = weekly();
    final e = fake.serverEventsValue.first;
    await _events(tester, client: fake);
    await tester.tap(_inCard(e.title, find.text('Going')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('answer-once')));
    await _settle(tester);
    expect(fake.eventAnswersOnce, [(e.id, Going.going, e.startMs)]);

    await tester.tap(_inCard(e.title, find.text('Interested')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('answer-every-time')));
    await _settle(tester);
    expect(fake.eventAnswers.last, (e.id, Going.interested));
    expect(fake.eventAnswersOnce, hasLength(1), reason: 'for every time');
  });

  testWidgets('one time of a repeating event can be moved', (tester) async {
    final fake = weekly();
    final e = fake.serverEventsValue.first;
    await _events(tester, client: fake);
    await tester.tap(find.byTooltip('More').first);
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('move-event-time')));
    await _settle(tester);
    // The day it's on, then an hour later.
    await tester.tap(find.text('OK'));
    await _settle(tester);
    final at = DateTime.fromMillisecondsSinceEpoch(e.startMs.toInt());
    final dial = find.byType(TimePickerDialog);
    expect(dial, findsOneWidget);
    await tester.tap(find.byIcon(Icons.keyboard_outlined));
    await _settle(tester);
    final later = (at.hour + 1) % 24;
    final hour = later % 12 == 0 ? 12 : later % 12;
    await tester.enterText(find.descendant(of: dial, matching: find.byType(TextField)).first, '$hour');
    if (later >= 12 != at.hour >= 12) {
      await tester.tap(find.text(later >= 12 ? 'PM' : 'AM'));
    }
    await tester.tap(find.text('OK'));
    await _settle(tester);
    final (id, from, to) = fake.movedEventTimes.single;
    expect((id, from), (e.id, e.startMs));
    expect(DateTime.fromMillisecondsSinceEpoch(to.toInt()).hour, later);
  });

  testWidgets('a server\'s events can be subscribed to in a calendar app, the link renewed or stopped', (tester) async {
    final client = await _events(tester);
    await tester.tap(find.byKey(const ValueKey('calendar-feed')));
    await _settle(tester);
    expect(find.text('Subscribe in your calendar'), findsOneWidget);
    expect(find.text('https://matrix.example.org/calendar/f/s3cr3tS3cr3tS3cr3t.ics'), findsOneWidget);
    expect(find.byKey(const ValueKey('calendar-google')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('calendar-reset')));
    await _settle(tester);
    expect(find.text('https://matrix.example.org/calendar/f/n3wS3cr3tN3wS3cr3t.ics'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('calendar-stop')));
    await _settle(tester);
    expect(find.textContaining('The feed is stopped'), findsOneWidget);
    expect(client.calendarFeedsAsked, [('!haven', false), ('!haven', true)]);
    expect(client.calendarFeedsStopped, ['!haven']);
  });

  testWidgets('every server\'s events, or just what you\'re going to, in one calendar feed', (tester) async {
    final client = FakeClient();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        localizationsDelegates: L.localizationsDelegates,
        home: Scaffold(
          body: UpcomingEventsView(client: client, servers: const [], me: '@me:example.org'),
        ),
      ),
    );
    await _settle(tester);
    for (final (key, scope, says) in [
      ('feed-every-server', everyServerFeed, 'every server you\'re in'),
      ('feed-going', goingFeed, 'going to or interested in'),
    ]) {
      await tester.tap(find.byKey(const ValueKey('calendar-feed')));
      await _settle(tester);
      await tester.tap(find.byKey(ValueKey(key)));
      await _settle(tester);
      expect(find.textContaining(says), findsOneWidget);
      expect(client.calendarFeedsAsked.last, (scope, false));
      await tester.tap(find.text('Done'));
      await _settle(tester);
    }
  });

  testWidgets('without a calendar service, there\'s nothing to subscribe to', (tester) async {
    await _events(tester, client: FakeClient()..calendarFeeds = false);
    expect(find.byKey(const ValueKey('calendar-feed')), findsNothing);
  });

  test('how often an event repeats, said as people say it', () {
    final saturday = DateTime(2026, 12, 12, 20);
    String label(RepeatEvery every, [int interval = 1]) => repeatLabel(makeRepeat(every, interval: interval), saturday);
    expect(label(RepeatEvery.week), 'Every Saturday');
    expect(label(RepeatEvery.week, 2), 'Every other Saturday');
    expect(label(RepeatEvery.week, 3), 'Every 3 weeks on Saturday');
    expect(label(RepeatEvery.month), 'Monthly on the 12th');
    expect(repeatLabel(makeRepeat(RepeatEvery.month), DateTime(2027, 1, 31)), 'Monthly on the 31st');
    expect(label(RepeatEvery.day), 'Every day');
    expect(label(RepeatEvery.year), 'Every year on December 12');
    expect(
      repeatLabel(makeRepeat(RepeatEvery.month, days: const [RepeatDay(weekday: 6, nth: 3)]), saturday),
      'Monthly on the third Saturday',
    );
    expect(
      repeatLabel(makeRepeat(RepeatEvery.month, days: const [RepeatDay(weekday: 5, nth: -1)]), saturday),
      'Monthly on the last Friday',
    );
    expect(
      repeatLabel(
        makeRepeat(RepeatEvery.week, days: const [RepeatDay(weekday: 2, nth: 0), RepeatDay(weekday: 4, nth: 0)]),
        saturday,
      ),
      'Every Tuesday and Thursday',
    );
    expect(repeatLabel(makeRepeat(RepeatEvery.month, monthDays: const [-1]), saturday), 'Monthly on the last day');
    expect(
      repeatLabel(
        makeRepeat(RepeatEvery.week, untilMs: BigInt.from(DateTime(2027, 3, 1).millisecondsSinceEpoch)),
        saturday,
      ),
      'Every Saturday, until Mar 1, 2027',
    );
  });

  test('the usual repeats for a start: its weekday in the month, the last one when it is', () {
    String labels(DateTime at) => repeatSuggestions(at).map((r) => repeatLabel(r, at)).join(' | ');
    // 12 December 2026 is the second Saturday.
    expect(labels(DateTime(2026, 12, 12, 20)), contains('Monthly on the second Saturday'));
    expect(labels(DateTime(2026, 12, 12, 20)), isNot(contains('last')));
    // 25 December 2026 is the fourth and last Friday.
    expect(labels(DateTime(2026, 12, 25, 20)), allOf(contains('fourth Friday'), contains('last Friday')));
    // 31 January: the last day too.
    expect(labels(DateTime(2027, 1, 31, 9)), contains('Monthly on the last day'));
    expect(labels(DateTime(2026, 12, 7, 9)), contains('Every weekday'));
  });

  test('a repeating event goes to a calendar with its rule, on the wall clock', () {
    final start = DateTime(2026, 12, 12, 20);
    final ics = eventIcs(
      ServerEvent(
        id: 'game-night',
        serverId: '!haven:example.org',
        title: 'Game night',
        startMs: BigInt.from(start.millisecondsSinceEpoch),
        firstStartMs: BigInt.from(start.millisecondsSinceEpoch),
        cancelled: false,
        creator: '@mira:example.org',
        repeat: makeRepeat(RepeatEvery.week, interval: 2),
      ),
    );
    final lines = ics.split('\r\n');
    expect(lines, contains('DTSTART:20261212T200000'));
    expect(lines, contains('DTEND:20261212T210000'));
    expect(lines, contains('RRULE:FREQ=WEEKLY;INTERVAL=2'));
    final third = eventIcs(
      ServerEvent(
        id: 'board-games',
        serverId: '!haven:example.org',
        title: 'Board games',
        startMs: BigInt.from(DateTime(2026, 12, 19, 19).millisecondsSinceEpoch),
        firstStartMs: BigInt.from(DateTime(2026, 12, 19, 19).millisecondsSinceEpoch),
        cancelled: false,
        creator: '@mira:example.org',
        repeat: makeRepeat(
          RepeatEvery.month,
          days: const [RepeatDay(weekday: 6, nth: 3)],
          count: 6,
          skipped: [BigInt.from(DateTime(2027, 1, 16, 19).millisecondsSinceEpoch)],
        ),
      ),
    ).split('\r\n');
    expect(third, contains('RRULE:FREQ=MONTHLY;BYDAY=3SA;COUNT=6'));
    expect(third, contains('EXDATE:20270116T190000'));
  });

  test('the Events row counts what\'s still on or to come, as time goes', () {
    ServerEvent event(String id, DateTime start, {bool cancelled = false}) => ServerEvent(
      id: id,
      serverId: '!s',
      title: id,
      startMs: BigInt.from(start.millisecondsSinceEpoch),
      firstStartMs: BigInt.from(start.millisecondsSinceEpoch),
      endMs: BigInt.from(start.add(const Duration(hours: 1)).millisecondsSinceEpoch),
      cancelled: cancelled,
      creator: '@a:x',
    );
    final events = [
      event('tonight', DateTime(2026, 12, 9, 20)),
      event('called off', DateTime(2026, 12, 10, 20), cancelled: true),
    ];
    expect(upcomingOf(events, DateTime(2026, 12, 9, 12)), (count: 1, live: false));
    expect(upcomingOf(events, DateTime(2026, 12, 9, 20, 30)), (count: 1, live: true));
    expect(upcomingOf(events, DateTime(2026, 12, 9, 21, 1)), (count: 0, live: false), reason: 'it\'s over');
  });
}
