import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/server_events.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/server_events.dart';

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
    expect(client.savedEvents.single.$2.repeat, const EventRepeat(every: RepeatEvery.week, interval: 2));
  });

  test('how often an event repeats, said as people say it', () {
    final saturday = DateTime(2026, 12, 12, 20);
    String label(RepeatEvery every, [int interval = 1]) =>
        repeatLabel(EventRepeat(every: every, interval: interval), saturday);
    expect(label(RepeatEvery.week), 'Every Saturday');
    expect(label(RepeatEvery.week, 2), 'Every other Saturday');
    expect(label(RepeatEvery.week, 3), 'Every 3 weeks on Saturday');
    expect(label(RepeatEvery.month), 'Monthly on the 12th');
    expect(
      repeatLabel(const EventRepeat(every: RepeatEvery.month, interval: 1), DateTime(2027, 1, 31)),
      'Monthly on the 31st',
    );
    expect(label(RepeatEvery.day), 'Every day');
    expect(label(RepeatEvery.year), 'Every year on Dec 12');
  });

  test('a repeating event is on each of its days, a month without its day skipped', () {
    ServerEvent event(DateTime start, EventRepeat? repeat) => ServerEvent(
      id: 'e',
      serverId: '!s',
      title: 'Game night',
      startMs: BigInt.from(start.millisecondsSinceEpoch),
      cancelled: false,
      creator: '@a:x',
      repeat: repeat,
    );
    final fortnightly = event(DateTime(2026, 12, 12, 20), const EventRepeat(every: RepeatEvery.week, interval: 2));
    expect(eventStarts(fortnightly, DateTime(2027, 1, 31)), [
      DateTime(2026, 12, 12, 20),
      DateTime(2026, 12, 26, 20),
      DateTime(2027, 1, 9, 20),
      DateTime(2027, 1, 23, 20),
    ]);
    expect(eventOn(fortnightly, DateTime(2027, 1, 9)), isTrue);
    expect(eventOn(fortnightly, DateTime(2027, 1, 16)), isFalse);
    final monthly = event(DateTime(2027, 1, 31, 19), const EventRepeat(every: RepeatEvery.month, interval: 1));
    expect(eventStarts(monthly, DateTime(2027, 5, 1)), [DateTime(2027, 1, 31, 19), DateTime(2027, 3, 31, 19)]);
    expect(eventStarts(event(DateTime(2026, 12, 12, 20), null), DateTime(2027, 5, 1)), hasLength(1));
  });

  test('a repeating event goes to a calendar with its rule, on the wall clock', () {
    final start = DateTime(2026, 12, 12, 20);
    final ics = eventIcs(
      ServerEvent(
        id: 'game-night',
        serverId: '!haven:example.org',
        title: 'Game night',
        startMs: BigInt.from(start.millisecondsSinceEpoch),
        cancelled: false,
        creator: '@mira:example.org',
        repeat: const EventRepeat(every: RepeatEvery.week, interval: 2),
      ),
    );
    final lines = ics.split('\r\n');
    expect(lines, contains('DTSTART:20261212T200000'));
    expect(lines, contains('DTEND:20261212T210000'));
    expect(lines, contains('RRULE:FREQ=WEEKLY;INTERVAL=2'));
  });

  test('the Events row counts what\'s still on or to come, as time goes', () {
    ServerEvent event(String id, DateTime start, {bool cancelled = false}) => ServerEvent(
      id: id,
      serverId: '!s',
      title: id,
      startMs: BigInt.from(start.millisecondsSinceEpoch),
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
