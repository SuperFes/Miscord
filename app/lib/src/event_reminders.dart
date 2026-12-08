import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'clock.dart';
import 'rust/api/server_events.dart';

/// How long before an event its reminder comes.
const eventReminderLead = Duration(minutes: 15);

/// An event to be reminded of, and which server it's in.
typedef DueEvent = ({String serverId, ServerEvent event});

/// When [d]'s reminder is due.
DateTime reminderTime(DueEvent d) =>
    DateTime.fromMillisecondsSinceEpoch(d.event.startMs.toInt()).subtract(eventReminderLead);

/// Reminds you of the events you're going to or interested in, a little
/// before they start, while Miscord is running (on every device that is,
/// as saved messages' reminders are). Which it gave are kept, so a restart
/// doesn't give them again. Where the system can put them up itself
/// ([schedule], on Android), those still to come are handed to it, so they
/// come with Miscord closed too.
class EventReminders {
  EventReminders({
    required this.servers,
    required this.events,
    required this.mine,
    required this.remind,
    this.schedule,
    this.prefsKey = 'event_reminders_given',
  });

  /// The servers to look in.
  final List<String> Function() servers;

  /// A server's events.
  final Future<List<ServerEvent>> Function(String serverId) events;

  /// Our answer to one, if any.
  final Future<Going?> Function(String serverId, String eventId) mine;

  /// Gives a reminder.
  final void Function(DueEvent due) remind;

  /// Has the system give the reminders of these events, coming up, at
  /// their time, in place of those it was given before; false where it
  /// can't.
  final Future<bool> Function(List<DueEvent> coming)? schedule;

  /// How far ahead events are looked for.
  static const ahead = Duration(days: 7);

  final String prefsKey;

  /// Events coming within a day that we answered, by start.
  final _coming = <DueEvent>[];
  Timer? _timer;
  Timer? _refresh;
  bool _disposed = false;

  /// Starts looking, and again every half hour (events change).
  Future<void> start() async {
    await check();
    _refresh = Timer.periodic(const Duration(minutes: 30), (_) => unawaited(check()));
  }

  /// Looks again now, as after answering an event.
  Future<void> check() async {
    final now = clock();
    final found = <DueEvent>[];
    for (final serverId in servers()) {
      try {
        for (final e in await events(serverId)) {
          final start = DateTime.fromMillisecondsSinceEpoch(e.startMs.toInt());
          if (e.cancelled || start.isBefore(now) || start.difference(now) > ahead) continue;
          if (await mine(serverId, e.id) != null) found.add((serverId: serverId, event: e));
        }
      } catch (err) {
        debugPrint('event reminders in $serverId: $err');
      }
    }
    if (_disposed) return;
    _coming
      ..clear()
      ..addAll(found..sort((a, b) => a.event.startMs.compareTo(b.event.startMs)));
    if (schedule case final schedule?) {
      final later = [
        for (final d in _coming)
          if (reminderTime(d).isAfter(now)) d,
      ];
      try {
        // The system has them: not given here as well.
        if (await schedule(later) && later.isNotEmpty) {
          final prefs = await SharedPreferences.getInstance();
          final given = {...?prefs.getStringList(prefsKey), ...later.map(_key)};
          await prefs.setStringList(prefsKey, given.toList());
        }
      } catch (err) {
        debugPrint('scheduling event reminders: $err');
      }
      if (_disposed) return;
    }
    await _next();
  }

  static String _key(DueEvent d) => '${d.serverId} ${d.event.id} ${d.event.startMs}';

  Future<void> _next() async {
    _timer?.cancel();
    if (_disposed || _coming.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final given = {...?prefs.getStringList(prefsKey)};
    final now = clock();
    final due = <DueEvent>[];
    DateTime? soonest;
    for (final d in _coming) {
      if (given.contains(_key(d))) continue;
      final at = reminderTime(d);
      if (!at.isAfter(now)) {
        due.add(d);
      } else if (soonest == null || at.isBefore(soonest)) {
        soonest = at;
      }
    }
    if (due.isNotEmpty) {
      due.forEach(remind);
      // Only events still to come are worth keeping.
      final keep = {for (final d in _coming) _key(d)};
      await prefs.setStringList(prefsKey, [...given.where(keep.contains), ...due.map(_key)]);
    }
    if (soonest != null && !_disposed) {
      _timer = Timer(soonest.difference(now) + const Duration(seconds: 1), () => unawaited(_next()));
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _refresh?.cancel();
  }
}
