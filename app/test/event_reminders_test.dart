import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/clock.dart';
import 'package:miscord/src/event_reminders.dart';
import 'package:miscord/src/rust/api/server_events.dart';
import 'package:shared_preferences/shared_preferences.dart';

ServerEvent _event(String id, DateTime start, {bool cancelled = false}) => ServerEvent(
  id: id,
  serverId: '!s',
  title: id,
  startMs: BigInt.from(start.millisecondsSinceEpoch),
  firstStartMs: BigInt.from(start.millisecondsSinceEpoch),
  cancelled: cancelled,
  creator: '@a:x',
);

void main() {
  test('reminders come a little before events we answered, once, and not for the rest', () async {
    SharedPreferences.setMockInitialValues({});
    var now = DateTime(2026, 12, 8, 19, 40);
    final previous = clock;
    clock = () => now;
    addTearDown(() => clock = previous);
    final events = [
      _event('soon', DateTime(2026, 12, 8, 19, 50)),
      _event('later', DateTime(2026, 12, 8, 22)),
      _event('unanswered', DateTime(2026, 12, 8, 19, 45)),
      _event('called off', DateTime(2026, 12, 8, 19, 45), cancelled: true),
      _event('next week', DateTime(2026, 12, 15, 19)),
    ];
    final given = <String>[];
    EventReminders make() => EventReminders(
      servers: () => ['!s'],
      events: (_) async => events,
      mine: (_, id) async => id == 'unanswered' ? null : Going.interested,
      remind: (d) => given.add(d.event.id),
    );
    final reminders = make();
    await reminders.check();
    expect(given, ['soon'], reason: 'ten minutes off; the others are further, cancelled or unanswered');

    // Starting again (a restart) doesn't remind again.
    final again = make();
    await again.check();
    expect(given, ['soon']);

    now = DateTime(2026, 12, 8, 21, 46);
    await again.check();
    expect(given, ['soon', 'later']);
    reminders.dispose();
    again.dispose();
  });

  test('where the system takes them, those to come are scheduled with it, not given here as well', () async {
    SharedPreferences.setMockInitialValues({});
    var now = DateTime(2026, 12, 8, 19, 40);
    final previous = clock;
    clock = () => now;
    addTearDown(() => clock = previous);
    final events = [
      _event('soon', DateTime(2026, 12, 8, 19, 50)),
      _event('later', DateTime(2026, 12, 8, 22)),
      _event('saturday', DateTime(2026, 12, 12, 20)),
      _event('next month', DateTime(2027, 1, 8, 20)),
    ];
    final given = <String>[];
    final scheduled = <List<String>>[];
    EventReminders make() => EventReminders(
      servers: () => ['!s'],
      events: (_) async => events,
      mine: (_, _) async => Going.going,
      remind: (d) => given.add(d.event.id),
      schedule: (coming) async {
        scheduled.add([for (final d in coming) d.event.id]);
        return true;
      },
    );
    final reminders = make();
    await reminders.check();
    expect(scheduled.single, ['later', 'saturday'], reason: 'its reminder still to come, within the week');
    expect(given, ['soon'], reason: 'too late for the system: given here, now');

    now = DateTime(2026, 12, 8, 21, 46);
    await reminders.check();
    expect(given, ['soon'], reason: 'the system gives that one');
    expect(scheduled.last, ['saturday']);
    reminders.dispose();
  });

  test('each event is reminded of when picked for it, else when picked for all, or not at all', () async {
    SharedPreferences.setMockInitialValues({});
    var now = DateTime(2026, 12, 8, 18);
    final previous = clock;
    clock = () => now;
    addTearDown(() => clock = previous);
    final events = [
      _event('quiz', DateTime(2026, 12, 8, 20)),
      _event('raid', DateTime(2026, 12, 8, 20)),
      _event('movie', DateTime(2026, 12, 8, 20)),
    ];
    expect(await ReminderChoices.leadFor('!s', 'quiz'), defaultReminderLead);
    await ReminderChoices.setAll(const Duration(minutes: 30));
    await ReminderChoices.setForEvent('!s', 'raid', const Duration(hours: 1));
    await ReminderChoices.setForEvent('!s', 'movie', null);
    expect(await ReminderChoices.forEvent('!s', 'movie'), (null,));
    expect(await ReminderChoices.forEvent('!s', 'quiz'), isNull);

    final given = <String>[];
    final reminders = EventReminders(
      servers: () => ['!s'],
      events: (_) async => events,
      mine: (_, _) async => Going.going,
      remind: (d) => given.add('${d.event.id} ${d.lead.inMinutes}'),
    );
    await reminders.check();
    expect(given, isEmpty);
    now = DateTime(2026, 12, 8, 19, 1);
    await reminders.check();
    expect(given, ['raid 60']);
    now = DateTime(2026, 12, 8, 19, 31);
    await reminders.check();
    expect(given, ['raid 60', 'quiz 30'], reason: 'the movie has none');

    // Picking again for one already given reminds again at the new time.
    await ReminderChoices.setForEvent('!s', 'quiz', Duration.zero);
    now = DateTime(2026, 12, 8, 20);
    await reminders.check();
    expect(given, ['raid 60', 'quiz 30', 'quiz 0']);
    reminders.dispose();
  });
}
