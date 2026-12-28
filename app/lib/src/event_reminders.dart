import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'clock.dart';
import 'l10n.dart';
import 'notifications.dart';
import 'quiet_hours.dart';
import 'rust/api/client.dart' show MiscordClient;
import 'rust/api/server_events.dart';
import 'rust/api/types.dart';

/// How long before an event its reminder comes, until someone picks.
const defaultReminderLead = Duration(minutes: 15);

/// What can be picked: no reminder (null), or how long before.
const reminderLeads = <Duration?>[
  null,
  Duration.zero,
  Duration(minutes: 5),
  Duration(minutes: 15),
  Duration(minutes: 30),
  Duration(hours: 1),
  Duration(days: 1),
];

/// When to be reminded of events: for all of them on this device, and
/// for one in particular, which wins (kept by the event, not its time, so
/// a moved event keeps it).
abstract final class ReminderChoices {
  static const _allKey = 'event_reminder_lead';
  static const _eachKey = 'event_reminder_each';

  /// Ticks when a choice changes, to look again.
  static final changed = ValueNotifier<int>(0);

  static Duration? _of(int minutes) => minutes < 0 ? null : Duration(minutes: minutes);
  static int _minutes(Duration? lead) => lead?.inMinutes ?? -1;

  /// For every event; [defaultReminderLead] until picked.
  static Future<Duration?> all() async {
    final prefs = await SharedPreferences.getInstance();
    final minutes = prefs.getInt(_allKey);
    return minutes == null ? defaultReminderLead : _of(minutes);
  }

  static Future<void> setAll(Duration? lead) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_allKey, _minutes(lead));
    changed.value++;
  }

  static Future<Map<String, int>> _each() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      return Map<String, int>.from(jsonDecode(prefs.getString(_eachKey) ?? '{}') as Map);
    } catch (_) {
      return {};
    }
  }

  /// Picked for this event, if anything was: `(lead,)`, its lead being
  /// null for none.
  static Future<(Duration?,)?> forEvent(String serverId, String eventId) async {
    final minutes = (await _each())['$serverId $eventId'];
    return minutes == null ? null : (_of(minutes),);
  }

  /// When this event's reminder comes: its own choice, else [all]'s.
  static Future<Duration?> leadFor(String serverId, String eventId) async =>
      switch (await forEvent(serverId, eventId)) {
        (final lead,) => lead,
        null => await all(),
      };

  static Future<void> setForEvent(String serverId, String eventId, Duration? lead) async {
    final each = await _each();
    each['$serverId $eventId'] = _minutes(lead);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_eachKey, jsonEncode(each));
    changed.value++;
  }
}

/// What a reminder [lead] before says: "Starts in 15 minutes".
String reminderText(L l, Duration lead) => switch (lead) {
  Duration.zero => l.startingNow,
  _ when lead.inDays >= 1 => l.startsTomorrow,
  _ when lead.inHours >= 1 => l.startsInHours(lead.inHours),
  _ => l.startsInMinutes(lead.inMinutes),
};

/// A choice in [reminderLeads], as picked: "15 minutes before".
String reminderChoice(L l, Duration? lead) => switch (lead) {
  null => l.noReminder,
  Duration.zero => l.remindAtStart,
  _ when lead.inDays >= 1 => l.remindDayBefore,
  _ when lead.inHours >= 1 => l.remindHoursBefore(lead.inHours),
  _ => l.remindMinutesBefore(lead.inMinutes),
};

/// [due]'s reminder as a notification, given at [at], in [server].
MessageNotification eventReminder(DueEvent due, DateTime at, Server? server) {
  final e = due.event;
  final place = switch (e.place) {
    EventPlace_Channel(:final field0) =>
      server?.channels.where((c) => c.roomId == field0).firstOrNull?.name ?? 'a voice channel',
    EventPlace_Somewhere(:final field0) => field0,
    EventPlace_Link() => 'online',
    null => null,
  };
  return MessageNotification(
    roomId: due.serverId,
    senderId: '',
    senderName: e.title,
    roomName: server?.name,
    // Its own title, not someone's message.
    isDirect: true,
    body: [reminderText(words, due.lead), ?place, ?server?.name].join(' · '),
    highlight: true,
    invite: false,
    timestamp: BigInt.from(at.millisecondsSinceEpoch),
    conversationAvatar: server?.avatarUrl,
  );
}

/// The reminders the system gives with Miscord closed (Android's), made
/// again from the background check: an event moved, called off or newly
/// answered on another device since Miscord was last open is reminded of
/// at its time, not at the old one. At most hourly; a reminder due now
/// that never was handed over is given.
Future<void> rescheduleRemindersInBackground(
  MiscordClient client,
  SystemNotifier notifier, {
  required String account,
  String? label,
}) async {
  final prefs = await SharedPreferences.getInstance();
  final key = 'event_reminders_refreshed.$account';
  final now = clock();
  final last = prefs.getInt(key);
  if (last != null && now.difference(DateTime.fromMillisecondsSinceEpoch(last)) < const Duration(hours: 1)) return;
  final ServerList list;
  try {
    list = await client.watchServers().first.timeout(const Duration(seconds: 30));
  } catch (e) {
    debugPrint('event reminders in the background: $e');
    return;
  }
  final me = client.userId();
  Server? server(String id) => list.servers.where((s) => s.spaceId == id).firstOrNull;
  final quiet = await QuietHours.load();
  final reminders = EventReminders(
    servers: () => [for (final s in list.servers) s.spaceId],
    events: (id) async => (await client.serverEvents(serverId: id, all: false)).events,
    mine: (serverId, id) async =>
        (await client.serverEventRsvps(serverId: serverId, id: id)).where((r) => r.userId == me).firstOrNull?.going,
    remind: (due) => unawaited(
      notifier.showFor(
        eventReminder(due, clock(), server(due.serverId)),
        (channel: null, server: server(due.serverId)?.name),
        account: account,
        label: label,
      ),
    ),
    schedule: (coming) => notifier.scheduleRemindersFor(
      [
        for (final d in coming)
          if (reminderTime(d) case final at when !quiet.covers(at))
            (
              key: '${d.serverId} ${d.event.id} ${d.event.startMs}',
              at: at,
              n: eventReminder(d, at, server(d.serverId)),
            ),
      ],
      account: account,
      label: label,
    ),
  );
  try {
    await reminders.check();
    await prefs.setInt(key, now.millisecondsSinceEpoch);
  } finally {
    reminders.dispose();
  }
}

/// An event to be reminded of, which server it's in, and how long before.
typedef DueEvent = ({String serverId, ServerEvent event, Duration lead});

/// When [d]'s reminder is due.
DateTime reminderTime(DueEvent d) => DateTime.fromMillisecondsSinceEpoch(d.event.startMs.toInt()).subtract(d.lead);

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
    Future<Duration?> Function(String serverId, String eventId)? lead,
    this.prefsKey = 'event_reminders_given',
  }) : lead = lead ?? ReminderChoices.leadFor;

  /// How long before an event to remind of it; null for not at all.
  final Future<Duration?> Function(String serverId, String eventId) lead;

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

  /// Starts looking, and again every half hour (events change) and when
  /// a choice of when changes.
  Future<void> start() async {
    ReminderChoices.changed.addListener(_chosen);
    await check();
    _refresh = Timer.periodic(const Duration(minutes: 30), (_) => unawaited(check()));
  }

  void _chosen() => unawaited(check());

  /// Looks again now, as after answering an event.
  Future<void> check() async {
    final now = clock();
    final found = <DueEvent>[];
    for (final serverId in servers()) {
      try {
        for (final e in await events(serverId)) {
          final start = DateTime.fromMillisecondsSinceEpoch(e.startMs.toInt());
          if (e.cancelled || start.isBefore(now) || start.difference(now) > ahead) continue;
          if (await mine(serverId, e.id) == null) continue;
          if (await lead(serverId, e.id) case final lead?) found.add((serverId: serverId, event: e, lead: lead));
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

  /// Changes with the event's time, and with when to be reminded.
  static String _key(DueEvent d) => '${d.serverId} ${d.event.id} ${d.event.startMs} ${d.lead.inMinutes}';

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
    ReminderChoices.changed.removeListener(_chosen);
    _disposed = true;
    _timer?.cancel();
    _refresh?.cancel();
  }
}
