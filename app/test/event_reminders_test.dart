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
}
