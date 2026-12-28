import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../event_reminders.dart';
import '../clock.dart';
import 'fit_segments.dart';
import '../errors.dart';
import '../rust/api/client.dart';
import '../rust/api/server_events.dart';
import '../rust/api/types.dart';
import '../theme.dart';

import 'package:open_filex/open_filex.dart';

import '../timeline/room_view.dart' show RoomHeader;
import '../timeline/send_later.dart' show formatSendAt;
import 'avatar.dart';
import '../media.dart' show MxcImage;
import '../picture_edit/edit.dart' show PictureFrame;
import '../picture_edit/editor.dart' show fitPicture;
import 'server_setup.dart' show PickImage, pickPicture;
import 'calendar_feed.dart';
import 'event_repeat.dart';
import '../l10n.dart';

/// The icon for a server's events.
const eventsIcon = Icons.event_rounded;

/// A server's channels of one kind, categories included.
List<Channel> serverChannels(Server s, ChannelKind kind) => [
  for (final ch in [...s.channels, ...s.categories.expand((c) => c.channels)])
    if (ch.kind == kind) ch,
];

/// When an event is, as people say it: "Today at 8:00 PM", "Fri 12 Dec at
/// 8:00 PM"; with its end on the same day, "– 10:00 PM".
String eventTime(BuildContext context, ServerEvent e) {
  final start = DateTime.fromMillisecondsSinceEpoch(e.startMs.toInt());
  final text = _when(context, start);
  final endMs = e.endMs;
  if (endMs == null) return text;
  final end = DateTime.fromMillisecondsSinceEpoch(endMs.toInt());
  final l = MaterialLocalizations.of(context);
  final sameDay = end.year == start.year && end.month == start.month && end.day == start.day;
  final endTime = l.formatTimeOfDay(
    TimeOfDay.fromDateTime(end),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return sameDay ? '$text – $endTime' : '$text – ${_when(context, end)}';
}

/// "Today at 8:00 PM", "Tomorrow at…", then "Sat, Dec 12 at…" (with the
/// year when it isn't this one).
String _when(BuildContext context, DateTime at) {
  final now = clock();
  final days = DateTime(at.year, at.month, at.day).difference(DateTime(now.year, now.month, now.day)).inDays;
  if (days >= 0 && days <= 1) {
    final s = formatSendAt(context, at);
    return s[0].toUpperCase() + s.substring(1);
  }
  final l = MaterialLocalizations.of(context);
  final time = l.formatTimeOfDay(
    TimeOfDay.fromDateTime(at),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  final day = at.year == now.year ? l.formatMediumDate(at) : l.formatShortDate(at);
  return '$day at $time';
}

/// A calendar page: the month over the day.
class _DateTile extends StatelessWidget {
  const _DateTile({required this.at, required this.dim});

  final DateTime at;
  final bool dim;

  static const _months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: 52,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: ShapeDecoration(
        color: c.chatFill,
        shape: context.shapes.control(8).copyWith(side: BorderSide(color: c.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _months[at.month - 1],
            style: TextStyle(
              color: dim ? c.textFaint : c.mention,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          Text(
            '${at.day}',
            style: TextStyle(color: dim ? c.textFaint : c.text, fontSize: 22, height: 1.1, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// Happening now: started, and not over (an hour, without an end).
/// What a server's Events row shows at [now]: how many of [events] are on
/// or still to come, and whether one's on.
({int count, bool live}) upcomingOf(Iterable<ServerEvent> events, DateTime now) {
  final coming = events.where(
    (e) => !e.cancelled && (eventLive(e, now) || e.startMs.toInt() > now.millisecondsSinceEpoch),
  );
  return (count: coming.length, live: coming.any((e) => eventLive(e, now)));
}

bool eventLive(ServerEvent e, [DateTime? now]) {
  final t = (now ?? clock()).millisecondsSinceEpoch;
  final end = e.endMs?.toInt() ?? e.startMs.toInt() + 3600000;
  return !e.cancelled && t >= e.startMs.toInt() && t < end;
}

/// What each event's RSVPs come to, for its card.
typedef EventAnswers = ({int going, int interested, Going? mine, List<String> faces});

EventAnswers answersOf(List<EventRsvp> rsvps, String? me) => (
  going: rsvps.where((r) => r.going == Going.going).length,
  interested: rsvps.where((r) => r.going == Going.interested).length,
  mine: rsvps.where((r) => r.userId == me).firstOrNull?.going,
  faces: [
    for (final r in rsvps.where((r) => r.going == Going.going)) r.userId,
    for (final r in rsvps.where((r) => r.going == Going.interested)) r.userId,
  ].take(5).toList(),
);

/// A server's events: what's coming up, as cards, with Interested and
/// Going on each; those who may also make, change and cancel them.
class ServerEventsView extends StatefulWidget {
  const ServerEventsView({
    super.key,
    required this.client,
    required this.server,
    required this.me,
    this.onOpenChannel,
    this.onBack,
    this.onChanged,
    this.onLoaded,
  });

  final MiscordClient client;
  final Server server;
  final String? me;
  final ValueChanged<String>? onOpenChannel;
  final VoidCallback? onBack;

  /// Events were made, changed, cancelled or answered here.
  final VoidCallback? onChanged;

  /// The events as loaded, for the server's Events row to count.
  final ValueChanged<List<ServerEvent>>? onLoaded;

  @override
  State<ServerEventsView> createState() => _ServerEventsViewState();
}

class _ServerEventsViewState extends State<ServerEventsView> {
  ServerEvents? _events;
  bool _month = false;
  DateTime? _day;
  Object? _error;
  final _answers = <String, EventAnswers>{};

  /// Whether our homeserver makes calendar feeds to subscribe to.
  bool _feeds = false;

  @override
  void initState() {
    super.initState();
    _load();
    widget.client.canSubscribeCalendar().then((can) {
      if (mounted) setState(() => _feeds = can);
    }, onError: (_) {});
  }

  Future<void> _load() async {
    try {
      final events = await widget.client.serverEvents(serverId: widget.server.spaceId, all: false);
      if (!mounted) return;
      setState(() {
        _events = events;
        _error = null;
      });
      widget.onLoaded?.call(events.events);
      for (final e in events.events) {
        unawaited(_loadAnswers(e));
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _loadAnswers(ServerEvent e) async {
    try {
      final rsvps = await widget.client.serverEventRsvps(
        serverId: widget.server.spaceId,
        id: e.id,
        atMs: e.repeat == null ? null : e.startMs,
      );
      if (mounted) setState(() => _answers[e.id] = answersOf(rsvps, widget.me));
    } catch (_) {}
  }

  Future<void> _answer(ServerEvent e, Going? going, {bool once = false}) async {
    final before = _answers[e.id];
    // At once, as Discord does; back if it didn't go.
    setState(() => _answers[e.id] = _withMine(before, going));
    try {
      await widget.client.rsvpServerEvent(
        serverId: widget.server.spaceId,
        id: e.id,
        going: going,
        atMs: once ? e.startMs : null,
      );
      unawaited(_loadAnswers(e));
      widget.onChanged?.call();
    } catch (err) {
      if (!mounted) return;
      setState(() => before == null ? _answers.remove(e.id) : _answers[e.id] = before);
      _toast(context.l.couldntAnswer(errorText(err)));
    }
  }

  EventAnswers _withMine(EventAnswers? a, Going? going) {
    final was = a?.mine;
    int adjust(int n, Going kind) => n - (was == kind ? 1 : 0) + (going == kind ? 1 : 0);
    return (
      going: adjust(a?.going ?? 0, Going.going),
      interested: adjust(a?.interested ?? 0, Going.interested),
      mine: going,
      faces: [
        if (going != null && widget.me != null) widget.me!,
        ...?a?.faces.where((f) => f != widget.me),
      ].take(5).toList(),
    );
  }

  void _toast(String message) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(message)));

  Future<void> _edit([ServerEvent? existing]) async {
    final saved = await showEventEditor(context, client: widget.client, server: widget.server, existing: existing);
    if (saved == true) {
      widget.onChanged?.call();
      await _load();
    }
  }

  Future<void> _cancel(ServerEvent e) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(context.l.cancel2(e.title)),
        content: Text(context.l.itStaysOnEveryonesListFor),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(context.l.keepIt)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: dialog.colors.mention, minimumSize: const Size(0, 40)),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(context.l.cancelEvent),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await widget.client.cancelServerEvent(serverId: widget.server.spaceId, id: e.id);
      widget.onChanged?.call();
      await _load();
    } catch (err) {
      _toast(words.couldntCancelIt2(errorText(err)));
    }
  }

  /// Leaves out the time of a repeating event that's showing.
  Future<void> _skip(ServerEvent e) async {
    final l = MaterialLocalizations.of(context);
    final at = DateTime.fromMillisecondsSinceEpoch(e.startMs.toInt());
    final when = '${l.formatMediumDate(at)}, ${l.formatTimeOfDay(TimeOfDay.fromDateTime(at))}';
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(context.l.skipOn(e.title, l.formatMediumDate(at))),
        content: Text(context.l.justIsLeftOutTheTimes(when)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(context.l.keepIt)),
          FilledButton(
            key: const ValueKey('skip-event-confirm'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(context.l.skipThisOne),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await widget.client.skipServerEventTime(serverId: widget.server.spaceId, id: e.id, startMs: e.startMs);
      widget.onChanged?.call();
      await _load();
    } catch (err) {
      _toast(words.couldntSkipIt(errorText(err)));
    }
  }

  /// Moves the time of a repeating event that's showing.
  Future<void> _move(ServerEvent e) async {
    final at = DateTime.fromMillisecondsSinceEpoch(e.startMs.toInt());
    final day = await showDatePicker(
      context: context,
      initialDate: at,
      firstDate: DateTime.now().subtract(const Duration(days: 1)),
      lastDate: at.add(const Duration(days: 366)),
      helpText: context.l.moveThisTime,
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(at));
    if (time == null || !mounted) return;
    final to = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    try {
      await widget.client.moveServerEventTime(
        serverId: widget.server.spaceId,
        id: e.id,
        startMs: e.startMs,
        toMs: BigInt.from(to.millisecondsSinceEpoch),
      );
      widget.onChanged?.call();
      await _load();
    } catch (err) {
      if (mounted) _toast(context.l.couldntMoveIt(errorText(err)));
    }
  }

  bool _onDay(ServerEvent e, DateTime day) => eventOn(widget.client, e, day);

  String? _channelName(String roomId) =>
      serverChannels(widget.server, ChannelKind.voice).where((c) => c.roomId == roomId).firstOrNull?.name;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final events = _events;
    final canManage = events?.canManage ?? false;
    return Container(
      color: c.chatFill,
      child: Column(
        children: [
          RoomHeader(
            name: 'Events',
            icon: eventsIcon,
            subtitle: widget.server.name,
            onBack: widget.onBack,
            actions: [
              _ListOrMonth(month: _month, onChanged: (m) => setState(() => _month = m)),
              if (_feeds)
                IconButton(
                  key: const ValueKey('calendar-feed'),
                  tooltip: context.l.subscribeInYourCalendar,
                  onPressed: () => showCalendarFeed(
                    context,
                    widget.client,
                    serverId: widget.server.spaceId,
                    serverName: widget.server.name,
                  ),
                  icon: const Icon(Icons.event_available_rounded),
                ),
              if (canManage)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  // A phone's header has room for its icon alone.
                  child: MediaQuery.sizeOf(context).width < 600
                      ? IconButton.filled(
                          tooltip: context.l.createEvent,
                          onPressed: _edit,
                          icon: const Icon(Icons.add_rounded),
                        )
                      : FilledButton.icon(
                          style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
                          onPressed: _edit,
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: Text(context.l.createEvent),
                        ),
                ),
            ],
          ),
          Expanded(
            child: switch ((events, _error)) {
              (null, final error?) => _Message(
                icon: Icons.cloud_off_rounded,
                title: context.l.couldntLoadTheEvents,
                detail: errorText(error),
                action: TextButton(onPressed: _load, child: Text(context.l.tryAgain)),
              ),
              (null, _) => const Center(child: CircularProgressIndicator()),
              (final events?, _) when events.events.isEmpty => _Message(
                icon: eventsIcon,
                title: context.l.nothingPlannedYet,
                detail: canManage ? context.l.planAGameNightAWatch : context.l.whenSomethingsPlannedItShowsHere,
                action: canManage
                    ? FilledButton(
                        style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                        onPressed: _edit,
                        child: Text(context.l.createEvent),
                      )
                    : null,
              ),
              (final events?, _) => RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  children: [
                    if (_month)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 640),
                            child: EventsMonth(
                              client: widget.client,
                              events: events.events,
                              selected: _day,
                              onSelect: (d) => setState(() => _day = d),
                            ),
                          ),
                        ),
                      ),
                    for (final e in events.events)
                      if (_day == null || _onDay(e, _day!))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 640),
                              child: EventCard(
                                event: e,
                                answers: _answers[e.id],
                                channelName: switch (e.place) {
                                  EventPlace_Channel(:final field0) => _channelName(field0),
                                  _ => null,
                                },
                                onGoing: (going) => _answer(e, going),
                                onGoingOnce: e.repeat == null ? null : (going) => _answer(e, going, once: true),
                                onJoin: switch (e.place) {
                                  EventPlace_Channel(:final field0) when widget.onOpenChannel != null =>
                                    () => widget.onOpenChannel!(field0),
                                  _ => null,
                                },
                                onEdit: canManage ? () => _edit(e) : null,
                                onCancel: canManage ? () => _cancel(e) : null,
                                onSkip: canManage && e.repeat != null ? () => _skip(e) : null,
                                onMove: canManage && e.repeat != null ? () => _move(e) : null,
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            },
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.title, required this.detail, this.action});

  final IconData icon;
  final String title;
  final String detail;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(color: c.panel, shape: BoxShape.circle),
                child: Icon(icon, size: 34, color: c.textFaint),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: TextStyle(color: c.text, fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                detail,
                textAlign: TextAlign.center,
                style: TextStyle(color: c.textMuted, fontSize: 14),
              ),
              if (action case final action?) ...[const SizedBox(height: 16), action],
            ],
          ),
        ),
      ),
    );
  }
}

/// [e] as an iCalendar file, for any calendar app: its times in UTC.
String eventIcs(ServerEvent e, {String? place, String? serverName, DateTime? now}) {
  String utc(int ms) {
    final t = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year}${two(t.month)}${two(t.day)}T${two(t.hour)}${two(t.minute)}${two(t.second)}Z';
  }

  String local(int ms) {
    final t = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year}${two(t.month)}${two(t.day)}T${two(t.hour)}${two(t.minute)}${two(t.second)}';
  }

  String text(String s) =>
      s.replaceAll('\\', '\\\\').replaceAll(';', '\\;').replaceAll(',', '\\,').replaceAll('\n', '\\n');
  // Lines longer than 75 octets go on in the next, after a space.
  String fold(String line) {
    final out = StringBuffer();
    var count = 0;
    for (final ch in line.runes.map(String.fromCharCode)) {
      final size = ch.codeUnits.length > 1 || ch.codeUnitAt(0) > 0x7f ? 4 : 1;
      if (count + size > 74) {
        out.write('\r\n ');
        count = 1;
      }
      out.write(ch);
      count += size;
    }
    return out.toString();
  }

  final start = e.startMs.toInt();
  final lines = [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Miscord//Events//EN',
    'BEGIN:VEVENT',
    'UID:${e.id}@${e.serverId.replaceAll(':', '.').replaceAll(RegExp('[^A-Za-z0-9.-]'), '')}',
    'DTSTAMP:${utc((now ?? clock()).millisecondsSinceEpoch)}',
    // A repeat keeps to the wall clock, as UTC times wouldn't over a clock
    // change: floating, in this device's time.
    if (e.repeat case final r?) ...[
      'DTSTART:${local(start)}',
      'DTEND:${local(e.endMs?.toInt() ?? start + 3600000)}',
      'RRULE:${[
        'FREQ=${switch (r.every) {
          RepeatEvery.day => 'DAILY',
          RepeatEvery.week => 'WEEKLY',
          RepeatEvery.month => 'MONTHLY',
          RepeatEvery.year => 'YEARLY',
        }}',
        if (r.interval > 1) 'INTERVAL=${r.interval}',
        if (r.days.isNotEmpty) 'BYDAY=${r.days.map((d) => '${d.nth == 0 ? '' : d.nth}${const ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'][d.weekday.clamp(1, 7) - 1]}').join(',')}',
        if (r.monthDays.isNotEmpty) 'BYMONTHDAY=${r.monthDays.join(',')}',
        if (r.months.isNotEmpty) 'BYMONTH=${r.months.join(',')}',
        if (r.count case final count?) 'COUNT=$count',
        if (r.untilMs case final until?) 'UNTIL=${local(until.toInt())}',
      ].join(';')}',
      if (r.skipped.isNotEmpty) 'EXDATE:${r.skipped.map((t) => local(t.toInt())).join(',')}',
    ] else ...[
      'DTSTART:${utc(start)}',
      'DTEND:${utc(e.endMs?.toInt() ?? start + 3600000)}',
    ],
    'SUMMARY:${text(e.title)}',
    if ([e.description, if (serverName != null) words.inOnMiscord(serverName)].nonNulls.join('\n\n') case final d
        when d.isNotEmpty)
      'DESCRIPTION:${text(d)}',
    if (place != null) 'LOCATION:${text(place)}',
    if (e.cancelled) 'STATUS:CANCELLED',
    'END:VEVENT',
    // A time moved: that one, by when it would have been.
    for (final m in e.repeat?.moved ?? const <MovedTime>[]) ...[
      'BEGIN:VEVENT',
      'UID:${e.id}@${e.serverId.replaceAll(':', '.').replaceAll(RegExp('[^A-Za-z0-9.-]'), '')}',
      'DTSTAMP:${utc((now ?? clock()).millisecondsSinceEpoch)}',
      'RECURRENCE-ID:${local(m.fromMs.toInt())}',
      'DTSTART:${local(m.toMs.toInt())}',
      'DTEND:${local(m.toMs.toInt() + (e.endMs ?? e.startMs + BigInt.from(3600000)).toInt() - e.startMs.toInt())}',
      'SUMMARY:${text(e.title)}',
      if (place != null) 'LOCATION:${text(place)}',
      'END:VEVENT',
    ],
    'END:VCALENDAR',
  ];
  return '${lines.map(fold).join('\r\n')}\r\n';
}

/// Where [e] is, said for a calendar: its channel's name with the speaker.
String? placeLabel(ServerEvent e, String? channelName) => switch (e.place) {
  EventPlace_Channel() => channelName == null ? words.voiceChannel : '🔊 $channelName',
  EventPlace_Somewhere(:final field0) => field0,
  EventPlace_Link(:final field0) => field0,
  null => null,
};

/// Hands [e] to the system's calendar app, as an `.ics` file it opens.
Future<void> addToCalendar(BuildContext context, ServerEvent e, {String? place, String? serverName}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    final name = e.title.replaceAll(RegExp(r'[^\w\- ]+'), '').trim();
    final file = File('${Directory.systemTemp.path}${Platform.pathSeparator}${name.isEmpty ? 'event' : name}.ics');
    await file.writeAsString(eventIcs(e, place: place, serverName: serverName));
    final result = await OpenFilex.open(file.path, type: 'text/calendar');
    if (result.type != ResultType.done) {
      messenger?.showSnackBar(SnackBar(content: Text(words.noCalendarAppHereTakesEvents)));
    }
  } catch (err) {
    messenger?.showSnackBar(SnackBar(content: Text(words.couldntAddItToYourCalendar(errorText(err)))));
  }
}

/// One event: when, what, where, who's coming, and your answer.
class EventCard extends StatelessWidget {
  const EventCard({
    super.key,
    required this.event,
    this.answers,
    this.channelName,
    this.onGoing,
    this.onJoin,
    this.onEdit,
    this.onCancel,
    this.onSkip,
    this.onMove,
    this.onGoingOnce,
    this.compact = false,
    this.serverName,
    this.onCalendar,
  });

  /// Moves the time showing, for a repeating event.
  final VoidCallback? onMove;

  /// Going, interested, or neither, to the time showing only, for a
  /// repeating event: with it, answering asks which.
  final ValueChanged<Going?>? onGoingOnce;

  /// Adds it to the device's calendar.
  final VoidCallback? onCalendar;

  final ServerEvent event;

  /// The server it's in, said above it where events of many are listed.
  final String? serverName;
  final EventAnswers? answers;

  /// The voice channel's name, when it's in one.
  final String? channelName;

  /// Going, interested, or neither (null).
  final ValueChanged<Going?>? onGoing;

  /// Opens its voice channel.
  final VoidCallback? onJoin;
  final VoidCallback? onEdit;
  final VoidCallback? onCancel;

  /// Leaves out the time showing, for a repeating event.
  final VoidCallback? onSkip;

  /// In a channel, as an announcement: no description.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final e = event;
    final live = eventLive(e);
    final a = answers;
    final place = switch (e.place) {
      EventPlace_Channel() => (Icons.volume_up_rounded, channelName ?? context.l.voiceChannel),
      EventPlace_Somewhere(:final field0) => (Icons.place_outlined, field0),
      EventPlace_Link(:final field0) => (Icons.link_rounded, field0),
      null => null,
    };
    final when = Row(
      children: [
        if (live) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: ShapeDecoration(color: c.online, shape: context.shapes.control(4)),
            child: Text(
              context.l.live,
              style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.5),
            ),
          ),
          const SizedBox(width: 8),
        ],
        Icon(Icons.schedule_rounded, size: 15, color: e.cancelled ? c.textFaint : c.accent),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            e.cancelled ? 'Cancelled · ${eventTime(context, e)}' : eventTime(context, e),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: e.cancelled ? c.textFaint : c.accent,
              fontWeight: FontWeight.w600,
              fontSize: 13,
              decoration: e.cancelled ? TextDecoration.lineThrough : null,
            ),
          ),
        ),
      ],
    );
    return Container(
      decoration: ShapeDecoration(
        color: c.panel,
        shape: context.shapes.surface(12).copyWith(side: BorderSide(color: live ? c.online : c.border)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (e.cover case final cover?)
            Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 12),
              child: ClipRRect(
                key: const ValueKey('event-cover'),
                borderRadius: BorderRadius.circular(8),
                child: AspectRatio(
                  aspectRatio: eventCoverAspect,
                  child: Opacity(
                    opacity: e.cancelled ? 0.5 : 1,
                    child: MxcImage(
                      mxc: cover,
                      size: 640,
                      placeholder: ColoredBox(color: c.border),
                    ),
                  ),
                ),
              ),
            ),
          if (serverName case final name?)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          Row(
            children: [
              Expanded(child: when),
              if (onEdit != null || onCancel != null || onCalendar != null || onSkip != null || onMove != null)
                PopupMenuButton<String>(
                  tooltip: context.l.more,
                  icon: Icon(Icons.more_horiz_rounded, color: c.textMuted, size: 20),
                  onSelected: (choice) => switch (choice) {
                    'edit' => onEdit?.call(),
                    'cancel' => onCancel?.call(),
                    'skip' => onSkip?.call(),
                    'move' => onMove?.call(),
                    _ => onCalendar?.call(),
                  },
                  itemBuilder: (_) => [
                    if (onCalendar != null && !e.cancelled)
                      PopupMenuItem(value: 'calendar', child: Text(context.l.addToCalendar)),
                    if (onEdit != null && !e.cancelled) PopupMenuItem(value: 'edit', child: Text(context.l.editEvent)),
                    if (onMove != null && !e.cancelled)
                      PopupMenuItem(
                        key: const ValueKey('move-event-time'),
                        value: 'move',
                        child: Text(context.l.moveThisTime),
                      ),
                    if (onSkip != null && !e.cancelled)
                      PopupMenuItem(value: 'skip', child: Text(context.l.skipThisOne)),
                    if (onCancel != null && !e.cancelled)
                      PopupMenuItem(
                        value: 'cancel',
                        child: Text(context.l.cancelEvent, style: TextStyle(color: c.mention)),
                      ),
                  ],
                )
              else
                const SizedBox(height: 40),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DateTile(at: DateTime.fromMillisecondsSinceEpoch(e.startMs.toInt()), dim: e.cancelled),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.title,
                        style: TextStyle(
                          color: e.cancelled ? c.textMuted : c.text,
                          fontSize: compact ? 16 : 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (e.description case final description? when !compact) ...[
                        const SizedBox(height: 4),
                        Text(description, style: TextStyle(color: c.textMuted, fontSize: 14, height: 1.35)),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (place case (final icon, final label))
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 16, color: c.textMuted),
                      const SizedBox(width: 4),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260),
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.textMuted, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                if (e.repeat case final r? when !e.cancelled)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.repeat_rounded, size: 16, color: c.textMuted),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          repeatLabel(r, DateTime.fromMillisecondsSinceEpoch(e.startMs.toInt())),
                          style: TextStyle(color: c.textMuted, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                if (a != null && a.going + a.interested > 0) _Faces(answers: a),
              ],
            ),
          ),
          if (!e.cancelled && onGoing != null) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _AnswerButton(
                    key: const ValueKey('interested'),
                    icon: Icons.star_outline_rounded,
                    on: Icons.star_rounded,
                    label: context.l.interested,
                    selected: a?.mine == Going.interested,
                    onTap: (at) => _answer(context, at, a?.mine == Going.interested ? null : Going.interested),
                  ),
                  _AnswerButton(
                    key: const ValueKey('going'),
                    icon: Icons.check_circle_outline_rounded,
                    on: Icons.check_circle_rounded,
                    label: context.l.going,
                    selected: a?.mine == Going.going,
                    onTap: (at) => _answer(context, at, a?.mine == Going.going ? null : Going.going),
                  ),
                  // Answered: when to be reminded of it, here.
                  if (a?.mine != null) _ReminderButton(serverId: e.serverId, eventId: e.id),
                  if (onJoin != null && live)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: c.online, minimumSize: const Size(0, 40)),
                      onPressed: onJoin,
                      icon: const Icon(Icons.volume_up_rounded, size: 18),
                      label: Text(context.l.join),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

extension on EventCard {
  /// Answers [going]; for a repeating event that can be answered a time
  /// at a time, asking first whether for every time or the one showing.
  Future<void> _answer(BuildContext context, Offset at, Going? going) async {
    final once = onGoingOnce;
    if (once == null || event.repeat == null) return onGoing!(going);
    final day = MaterialLocalizations.of(context)
        .formatMediumDate(DateTime.fromMillisecondsSinceEpoch(event.startMs.toInt()));
    final choice = await showMenu<bool>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      items: [
        PopupMenuItem(key: const ValueKey('answer-every-time'), value: false, child: Text(context.l.everyTime)),
        PopupMenuItem(key: const ValueKey('answer-once'), value: true, child: Text(context.l.justOn(day))),
      ],
    );
    if (choice == null) return;
    choice ? once(going) : onGoing!(going);
  }
}

class _Faces extends StatelessWidget {
  const _Faces({required this.answers});

  final EventAnswers answers;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final a = answers;
    final parts = [if (a.going > 0) '${a.going} going', if (a.interested > 0) '${a.interested} interested'];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 18.0 * a.faces.length + 6,
          height: 24,
          child: Stack(
            children: [
              for (final (i, user) in a.faces.indexed)
                Positioned(
                  left: 18.0 * i,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: c.panel, width: 2),
                    ),
                    child: Avatar(userId: user, name: displayName(user, null), size: 20),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(parts.join(' · '), style: TextStyle(color: c.textMuted, fontSize: 13)),
        ),
      ],
    );
  }
}

/// When to be reminded of one event, on this device: what's picked for
/// it, or for all events in Settings; a menu to pick.
class _ReminderButton extends StatefulWidget {
  const _ReminderButton({required this.serverId, required this.eventId});

  final String serverId;
  final String eventId;

  @override
  State<_ReminderButton> createState() => _ReminderButtonState();
}

class _ReminderButtonState extends State<_ReminderButton> {
  /// Loaded: `(lead,)`, null for no reminder.
  (Duration?,)? _lead;

  @override
  void initState() {
    super.initState();
    ReminderChoices.changed.addListener(_load);
    _load();
  }

  @override
  void didUpdateWidget(_ReminderButton old) {
    super.didUpdateWidget(old);
    if (old.eventId != widget.eventId || old.serverId != widget.serverId) _load();
  }

  @override
  void dispose() {
    ReminderChoices.changed.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final lead = await ReminderChoices.leadFor(widget.serverId, widget.eventId);
    if (mounted) setState(() => _lead = (lead,));
  }

  Future<void> _pick(Offset at) async {
    final current = _lead?.$1;
    final picked = await showMenu<(Duration?,)>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      items: [
        for (final lead in reminderLeads)
          CheckedPopupMenuItem(
            key: ValueKey('remind-${lead?.inMinutes ?? 'never'}'),
            value: (lead,),
            checked: lead == current,
            child: Text(reminderChoice(context.l, lead)),
          ),
      ],
    );
    if (picked == null) return;
    setState(() => _lead = picked);
    await ReminderChoices.setForEvent(widget.serverId, widget.eventId, picked.$1);
  }

  @override
  Widget build(BuildContext context) {
    final lead = _lead;
    if (lead == null) return const SizedBox.shrink();
    final off = lead.$1 == null;
    return Tooltip(
      message: context.l.remindMe,
      child: _AnswerButton(
        key: const ValueKey('reminder'),
        icon: off ? Icons.notifications_off_outlined : Icons.notifications_active_outlined,
        on: Icons.notifications_active_rounded,
        label: reminderChoice(context.l, lead.$1),
        selected: false,
        onTap: _pick,
      ),
    );
  }
}

class _AnswerButton extends StatelessWidget {
  const _AnswerButton({
    super.key,
    required this.icon,
    required this.on,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData on;
  final String label;
  final bool selected;

  /// Where it was pressed, for a menu to open there.
  final ValueChanged<Offset> onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return OutlinedButton.icon(
      onPressed: () {
        final box = context.findRenderObject() as RenderBox?;
        onTap(box == null ? Offset.zero : box.localToGlobal(box.size.bottomLeft(Offset.zero)));
      },
      style: OutlinedButton.styleFrom(
        backgroundColor: selected ? c.accent.withValues(alpha: 0.16) : null,
        foregroundColor: selected ? c.accent : c.text,
        side: BorderSide(color: selected ? c.accent : c.border),
      ),
      icon: Icon(selected ? on : icon, size: 18),
      label: Text(label),
    );
  }
}

/// Makes an event, or changes [existing]: where, what and when, and for a
/// new one which channel announces it. True once saved.
Future<bool?> showEventEditor(
  BuildContext context, {
  required MiscordClient client,
  required Server server,
  ServerEvent? existing,
}) {
  final phone = MediaQuery.sizeOf(context).width < 600;
  final editor = _EventEditor(client: client, server: server, existing: existing, fullScreen: phone);
  if (phone) {
    return Navigator.of(context).push<bool>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => editor));
  }
  return showDialog<bool>(context: context, builder: (_) => editor);
}

/// Where an event's cover comes from; tests give their own.
@visibleForTesting
PickImage pickEventCover = pickPicture;

/// An event's cover, as wide as Discord's.
const eventCoverAspect = 5 / 2;

enum _Where { channel, somewhere, link }

class _EventEditor extends StatefulWidget {
  const _EventEditor({required this.client, required this.server, this.existing, required this.fullScreen});

  final MiscordClient client;
  final Server server;
  final ServerEvent? existing;
  final bool fullScreen;

  @override
  State<_EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends State<_EventEditor> {
  late final _title = TextEditingController(text: widget.existing?.title);
  late final _description = TextEditingController(text: widget.existing?.description);
  late final _somewhere = TextEditingController(
    text: switch (widget.existing?.place) {
      EventPlace_Somewhere(:final field0) => field0,
      _ => null,
    },
  );
  late final _link = TextEditingController(
    text: switch (widget.existing?.place) {
      EventPlace_Link(:final field0) => field0,
      _ => null,
    },
  );
  late final List<Channel> _voice = serverChannels(widget.server, ChannelKind.voice);
  late final List<Channel> _text = serverChannels(widget.server, ChannelKind.text);
  late _Where _where = switch (widget.existing?.place) {
    EventPlace_Somewhere() => _Where.somewhere,
    EventPlace_Link() => _Where.link,
    _ => _voice.isEmpty ? _Where.somewhere : _Where.channel,
  };
  late String? _channel = switch (widget.existing?.place) {
    EventPlace_Channel(:final field0) => field0,
    _ => _voice.firstOrNull?.roomId,
  };
  late DateTime _start = widget.existing == null
      ? _tomorrowEvening()
      : DateTime.fromMillisecondsSinceEpoch(widget.existing!.startMs.toInt());
  late EventRepeat? _repeat = widget.existing?.repeat;

  /// The cover as stored, and one chosen to go up when saved.
  late String? _cover = widget.existing?.cover;
  (Uint8List, String)? _newCover;
  late DateTime? _end = widget.existing?.endMs == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(widget.existing!.endMs!.toInt());

  /// The channel that announces a new event: an announcements channel if
  /// the server has one.
  late String? _announceIn =
      (_text.where((c) => (c.name ?? '').contains('announce')).firstOrNull ??
              _text.where((c) => c.symbol == 'announcement').firstOrNull ??
              _text.firstOrNull)
          ?.roomId;
  bool _saving = false;
  String? _error;

  /// Bumped to put the repeat picker back on what's chosen, after the
  /// custom one is left without choosing.
  int _repeatPicks = 0;

  /// Doesn't repeat, the usual ways for the start, the one chosen if it's
  /// none of those, and a custom one.
  Widget _repeatPicker() {
    final current = _repeat;
    final options = <EventRepeat?>[
      null,
      // The chosen one itself where it's among them, keeping its skipped times.
      for (final o in repeatSuggestions(_start)) sameRepeat(o, current) ? current : o,
    ];
    if (current != null && !options.any((o) => sameRepeat(o, current))) options.add(current);
    const custom = -1;
    return KeyedSubtree(
      key: ValueKey(_repeatPicks),
      child: DropdownButtonFormField<int>(
        key: const ValueKey('repeat'),
        initialValue: options.indexWhere((o) => sameRepeat(o, current)),
        isExpanded: true,
        decoration: const InputDecoration(prefixIcon: Icon(Icons.repeat_rounded)),
        items: [
          for (final (i, o) in options.indexed)
            DropdownMenuItem(
              value: i,
              child: Text(
                o == null ? context.l.doesntRepeat : repeatLabel(o, _start),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          DropdownMenuItem(value: custom, child: Text(context.l.custom)),
        ],
        onChanged: (i) async {
          if (i == null) return;
          if (i != custom) {
            setState(() => _repeat = options[i]);
            return;
          }
          final picked = await pickCustomRepeat(context, widget.client, _start, _repeat);
          if (!mounted) return;
          setState(() {
            if (picked != null) _repeat = picked;
            _repeatPicks++;
          });
        },
      ),
    );
  }

  /// When most events are: tomorrow at seven in the evening.
  static DateTime _tomorrowEvening() {
    final now = clock();
    return DateTime(now.year, now.month, now.day + 1, 19);
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _somewhere.dispose();
    _link.dispose();
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime initial) async {
    final now = clock();
    final day = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(now) ? now : initial,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 730)),
    );
    if (day == null || !mounted) return null;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (time == null) return null;
    return DateTime(day.year, day.month, day.day, time.hour, time.minute);
  }

  EventPlace? get _place => switch (_where) {
    _Where.channel => _channel == null ? null : EventPlace.channel(_channel!),
    _Where.somewhere => _somewhere.text.trim().isEmpty ? null : EventPlace.somewhere(_somewhere.text.trim()),
    _Where.link => _link.text.trim().isEmpty ? null : EventPlace.link(_link.text.trim()),
  };

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      setState(() => _error = context.l.giveItAName);
      return;
    }
    if (_end case final end? when !end.isAfter(_start)) {
      setState(() => _error = context.l.itHasToEndAfterIt);
      return;
    }
    if (widget.existing == null && !_start.isAfter(clock())) {
      setState(() => _error = context.l.thatTimeHasAlreadyGone);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_newCover case (final bytes, final name)) {
        _cover = await widget.client.uploadPicture(data: bytes, filename: name);
        _newCover = null;
      }
      await widget.client.saveServerEvent(
        serverId: widget.server.spaceId,
        id: widget.existing?.id,
        draft: EventDraft(
          title: _title.text.trim(),
          description: _description.text.trim().isEmpty ? null : _description.text.trim(),
          startMs: BigInt.from(_start.millisecondsSinceEpoch),
          endMs: _end == null ? null : BigInt.from(_end!.millisecondsSinceEpoch),
          place: _place,
          cover: _cover,
          repeat: _repeat,
        ),
        announceIn: widget.existing == null ? _announceIn : null,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = context.l.couldntSaveIt(errorText(e));
        });
      }
    }
  }

  Future<void> _chooseCover() async {
    final picked = await pickEventCover();
    if (picked == null || !mounted) return;
    final fitted = await fitPicture(
      context,
      picked,
      const PictureFrame(aspect: eventCoverAspect, maxSide: 2048, label: 'cover'),
    );
    if (fitted == null || !mounted) return;
    setState(() => _newCover = fitted);
  }

  /// The cover, to choose, change or take off.
  Widget _coverPicker() {
    final c = context.colors;
    final shown = switch ((_newCover, _cover)) {
      ((final bytes, _), _) => Image.memory(bytes, fit: BoxFit.cover),
      (null, final String url) => MxcImage(
        mxc: url,
        size: 600,
        placeholder: ColoredBox(color: c.border),
      ),
      _ => null,
    };
    if (shown == null) {
      return OutlinedButton.icon(
        key: const ValueKey('event-cover-add'),
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
        onPressed: _saving ? null : _chooseCover,
        icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
        label: Text(context.l.addACover),
      );
    }
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: AspectRatio(aspectRatio: eventCoverAspect, child: shown),
        ),
        Positioned(
          top: 6,
          right: 6,
          child: Row(
            children: [
              IconButton.filledTonal(
                key: const ValueKey('event-cover-change'),
                tooltip: context.l.changeTheCover,
                onPressed: _saving ? null : _chooseCover,
                icon: const Icon(Icons.edit_rounded, size: 18),
              ),
              const SizedBox(width: 4),
              IconButton.filledTonal(
                key: const ValueKey('event-cover-remove'),
                tooltip: context.l.removeTheCover,
                onPressed: _saving
                    ? null
                    : () => setState(() {
                        _newCover = null;
                        _cover = null;
                      }),
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _heading(String text) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 8),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }

  Widget _timeButton(String label, DateTime? at, VoidCallback onTap, {VoidCallback? onClear}) {
    final c = context.colors;
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        side: BorderSide(color: c.border),
      ),
      child: Row(
        children: [
          Icon(Icons.schedule_rounded, size: 18, color: c.textMuted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              at == null ? label : _capitalised(formatSendAt(context, at)),
              style: TextStyle(color: at == null ? c.textFaint : c.text),
            ),
          ),
          if (onClear != null && at != null)
            IconButton(
              tooltip: context.l.noEndTime,
              visualDensity: VisualDensity.compact,
              onPressed: onClear,
              icon: Icon(Icons.close_rounded, size: 18, color: c.textMuted),
            ),
        ],
      ),
    );
  }

  static String _capitalised(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final form = ListView(
      shrinkWrap: !widget.fullScreen,
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      children: [
        _heading('Where'),
        FitSegments<_Where>(
          segments: [
            if (_voice.isNotEmpty) (value: _Where.channel, label: context.l.voice, icon: Icons.volume_up_rounded),
            (value: _Where.somewhere, label: context.l.place, icon: Icons.place_outlined),
            (value: _Where.link, label: context.l.link, icon: Icons.link_rounded),
          ],
          selected: _where,
          onChanged: (w) => setState(() => _where = w),
        ),
        const SizedBox(height: 10),
        switch (_where) {
          _Where.channel => DropdownButtonFormField<String>(
            initialValue: _channel,
            isExpanded: true,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.volume_up_rounded)),
            items: [
              for (final ch in _voice)
                DropdownMenuItem(
                  value: ch.roomId,
                  child: Text(ch.name ?? context.l.voiceChannel, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) => setState(() => _channel = v),
          ),
          _Where.somewhere => TextField(
            controller: _somewhere,
            decoration: InputDecoration(hintText: context.l.joesPlaceThePark, prefixIcon: Icon(Icons.place_outlined)),
          ),
          _Where.link => TextField(
            controller: _link,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(hintText: 'https://', prefixIcon: Icon(Icons.link_rounded)),
          ),
        },
        _heading('What'),
        _coverPicker(),
        const SizedBox(height: 10),
        TextField(
          controller: _title,
          autofocus: widget.existing == null,
          textCapitalization: TextCapitalization.sentences,
          maxLength: 100,
          decoration: InputDecoration(hintText: context.l.gameNight, counterText: ''),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _description,
          minLines: 2,
          maxLines: 6,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(hintText: context.l.whatsHappeningWhatToBringOptional),
        ),
        _heading('When'),
        _timeButton('Starts', _start, () async {
          final at = await _pick(_start);
          if (at == null || !mounted) return;
          setState(() {
            final length = _end?.difference(_start);
            _start = at;
            if (length != null) _end = at.add(length);
          });
        }),
        const SizedBox(height: 8),
        _timeButton(context.l.endsOptional, _end, () async {
          final at = await _pick(_end ?? _start.add(const Duration(hours: 2)));
          if (at != null && mounted) setState(() => _end = at);
        }, onClear: () => setState(() => _end = null)),
        const SizedBox(height: 8),
        _repeatPicker(),
        if (widget.existing == null && _text.isNotEmpty) ...[
          _heading(context.l.announceIn),
          DropdownButtonFormField<String?>(
            initialValue: _announceIn,
            isExpanded: true,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.campaign_outlined)),
            items: [
              for (final ch in _text)
                DropdownMenuItem(
                  value: ch.roomId,
                  child: Text('#${ch.name ?? 'channel'}', overflow: TextOverflow.ellipsis),
                ),
              DropdownMenuItem(value: null, child: Text(context.l.dontAnnounceIt, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => _announceIn = v),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(context.l.postsTheEventThereAsA, style: TextStyle(color: c.textFaint, fontSize: 12)),
          ),
        ],
      ],
    );
    // Out of the list, so it's seen however far down that is.
    final error = switch (_error) {
      final error? => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: Text(error, style: TextStyle(color: c.mention)),
      ),
      null => null,
    };
    final title = widget.existing != null
        ? context.l.editEvent
        : (widget.fullScreen ? context.l.newEvent : context.l.createEvent);
    final save = FilledButton(
      style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
      onPressed: _saving ? null : _save,
      child: Text(
        widget.existing == null ? (widget.fullScreen ? context.l.create : context.l.createEvent) : context.l.save,
      ),
    );
    if (widget.fullScreen) {
      return Scaffold(
        backgroundColor: c.sidebar,
        appBar: AppBar(
          backgroundColor: c.sidebar,
          title: Text(title),
          actions: [Padding(padding: const EdgeInsets.only(right: 12), child: save)],
        ),
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: form),
              ?error,
            ],
          ),
        ),
      );
    }
    return Dialog(
      backgroundColor: c.sidebar,
      shape: context.shapes.surface(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Text(
                title,
                style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
              ),
            ),
            Flexible(child: form),
            ?error,
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l.cancel)),
                  const SizedBox(width: 8),
                  save,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A message announcing an event, drawn as the event's card, kept up to
/// date (time, cancelled, who's going) and answerable; the message's text
/// while it loads, or when the event can't be found.
class EventAnnouncementCard extends StatefulWidget {
  const EventAnnouncementCard({
    super.key,
    required this.client,
    required this.serverId,
    required this.eventId,
    required this.body,
    this.me,
    this.channelName,
    this.onJoin,
  });

  final MiscordClient client;
  final String serverId;
  final String eventId;
  final String body;
  final String? me;
  final String? Function(String roomId)? channelName;
  final ValueChanged<String>? onJoin;

  @override
  State<EventAnnouncementCard> createState() => _EventAnnouncementCardState();
}

class _EventAnnouncementCardState extends State<EventAnnouncementCard> {
  ServerEvent? _event;
  EventAnswers? _answers;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final events = await widget.client.serverEvents(serverId: widget.serverId, all: true);
      final event = events.events.where((e) => e.id == widget.eventId).firstOrNull;
      if (!mounted || event == null) return;
      setState(() => _event = event);
      final rsvps = await widget.client.serverEventRsvps(serverId: widget.serverId, id: event.id);
      if (mounted) setState(() => _answers = answersOf(rsvps, widget.me));
    } catch (_) {
      // The text stands in.
    }
  }

  Future<void> _answer(Going? going) async {
    final event = _event;
    if (event == null) return;
    try {
      await widget.client.rsvpServerEvent(serverId: widget.serverId, id: event.id, going: going);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text(context.l.couldntAnswer(errorText(e)))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final event = _event;
    if (event == null) {
      return Text(widget.body, style: TextStyle(color: context.colors.text, fontSize: 15, height: 1.35));
    }
    final channel = switch (event.place) {
      EventPlace_Channel(:final field0) => field0,
      _ => null,
    };
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: EventCard(
        event: event,
        answers: _answers,
        compact: true,
        channelName: channel == null ? null : widget.channelName?.call(channel),
        onGoing: _answer,
        onCalendar: () => addToCalendar(
          context,
          event,
          place: placeLabel(event, channel == null ? null : widget.channelName?.call(channel)),
        ),
        onJoin: channel == null || widget.onJoin == null ? null : () => widget.onJoin!(channel),
      ),
    );
  }
}

/// A month of days, with a dot under each that has an event (green when
/// one's on); picking a day shows just its events.
class EventsMonth extends StatefulWidget {
  const EventsMonth({
    super.key,
    required this.client,
    required this.events,
    required this.selected,
    required this.onSelect,
  });

  final MiscordClient client;

  final List<ServerEvent> events;
  final DateTime? selected;
  final ValueChanged<DateTime?> onSelect;

  @override
  State<EventsMonth> createState() => _EventsMonthState();
}

class _EventsMonthState extends State<EventsMonth> {
  late DateTime _month = () {
    final now = clock();
    return DateTime(now.year, now.month);
  }();

  static const _names = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l = MaterialLocalizations.of(context);
    final first = DateTime(_month.year, _month.month);
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    // Weeks start where the locale starts them.
    final lead = (first.weekday % 7 - l.firstDayOfWeekIndex) % 7;
    final today = clock();
    bool same(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
    final byDay = <int, List<ServerEvent>>{};
    for (final e in widget.events) {
      if (e.cancelled) continue;
      for (final start in eventStarts(widget.client, e, first, DateTime(_month.year, _month.month + 1))) {
        byDay.putIfAbsent(start.day, () => []).add(e);
      }
    }
    final weekdays = [for (var i = 0; i < 7; i++) l.narrowWeekdays[(i + l.firstDayOfWeekIndex) % 7]];
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: ShapeDecoration(
        color: c.panel,
        shape: context.shapes.surface(12).copyWith(side: BorderSide(color: c.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: context.l.previousMonth,
                onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
                icon: const Icon(Icons.chevron_left_rounded),
              ),
              Expanded(
                child: Text(
                  '${_names[_month.month - 1]} ${_month.year}',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
              IconButton(
                tooltip: context.l.nextMonth,
                onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
          Row(
            children: [
              for (final d in weekdays)
                Expanded(
                  child: Text(
                    d,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.textFaint, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          for (var week = 0; week * 7 < lead + days; week++)
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: () {
                      final n = week * 7 + i - lead + 1;
                      if (n < 1 || n > days) return const SizedBox(height: 44);
                      final day = DateTime(_month.year, _month.month, n);
                      final events = byDay[n] ?? const [];
                      final picked = widget.selected != null && same(widget.selected!, day);
                      final isToday = same(today, day);
                      return InkWell(
                        key: ValueKey('day-$n'),
                        customBorder: context.shapes.control(8),
                        onTap: events.isEmpty && !picked ? null : () => widget.onSelect(picked ? null : day),
                        child: Container(
                          height: 44,
                          margin: const EdgeInsets.all(2),
                          decoration: ShapeDecoration(
                            color: picked ? c.accent : null,
                            shape: context.shapes
                                .control(8)
                                .copyWith(side: isToday && !picked ? BorderSide(color: c.accent) : BorderSide.none),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '$n',
                                style: TextStyle(
                                  color: picked ? c.onAccent : (events.isEmpty ? c.textMuted : c.text),
                                  fontWeight: events.isEmpty ? FontWeight.w400 : FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  for (final e in events.take(3))
                                    Container(
                                      width: 5,
                                      height: 5,
                                      margin: const EdgeInsets.symmetric(horizontal: 1),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: picked ? c.onAccent : (eventLive(e) ? c.online : c.accent),
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }(),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Every server's events in one list, by day, or on a month: what's
/// coming across all of them.
class UpcomingEventsView extends StatefulWidget {
  const UpcomingEventsView({
    super.key,
    required this.client,
    required this.servers,
    required this.me,
    this.onOpenServerEvents,
    this.onBack,
  });

  final MiscordClient client;
  final List<Server> servers;
  final String? me;

  /// Opens a server's own events.
  final ValueChanged<String>? onOpenServerEvents;
  final VoidCallback? onBack;

  @override
  State<UpcomingEventsView> createState() => _UpcomingEventsViewState();
}

class _UpcomingEventsViewState extends State<UpcomingEventsView> {
  List<ServerEvent>? _events;
  final _answers = <String, EventAnswers>{};
  bool _month = false;
  DateTime? _day;

  /// Whether our homeserver makes calendar feeds to subscribe to.
  bool _feeds = false;

  @override
  void initState() {
    super.initState();
    _load();
    widget.client.canSubscribeCalendar().then((can) {
      if (mounted) setState(() => _feeds = can);
    }, onError: (_) {});
  }

  /// A feed of every server's events, or of what we're going to.
  Widget _feedButton() => PopupMenuButton<String>(
    key: const ValueKey('calendar-feed'),
    tooltip: context.l.subscribeInYourCalendar,
    icon: const Icon(Icons.event_available_rounded),
    onSelected: (scope) => showCalendarFeed(context, widget.client, serverId: scope),
    itemBuilder: (_) => [
      PopupMenuItem(
        key: const ValueKey('feed-every-server'),
        value: everyServerFeed,
        child: Text(context.l.everyServersEvents),
      ),
      PopupMenuItem(key: const ValueKey('feed-going'), value: goingFeed, child: Text(context.l.justWhatImGoingTo)),
    ],
  );

  Future<List<EventRsvp>> _rsvps(ServerEvent e) =>
      widget.client.serverEventRsvps(serverId: e.serverId, id: e.id, atMs: e.repeat == null ? null : e.startMs);

  Future<void> _load() async {
    final found = await Future.wait([
      for (final s in widget.servers)
        widget.client
            .serverEvents(serverId: s.spaceId, all: false)
            .then((e) => e.events.where((e) => !e.cancelled).toList())
            .catchError((Object _) => const <ServerEvent>[]),
    ]);
    if (!mounted) return;
    setState(() => _events = [...found.expand((e) => e)]..sort((a, b) => a.startMs.compareTo(b.startMs)));
    for (final e in _events!) {
      unawaited(
        _rsvps(e)
            .then((r) {
              if (mounted) setState(() => _answers['${e.serverId} ${e.id}'] = answersOf(r, widget.me));
            })
            .catchError((Object _) {}),
      );
    }
  }

  Future<void> _answer(ServerEvent e, Going? going, {bool once = false}) async {
    try {
      await widget.client.rsvpServerEvent(serverId: e.serverId, id: e.id, going: going, atMs: once ? e.startMs : null);
    } catch (err) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text(context.l.couldntAnswer(errorText(err)))));
      }
      return;
    }
    // It went; counting everyone's answers again is by the way.
    try {
      final r = await _rsvps(e);
      if (mounted) setState(() => _answers['${e.serverId} ${e.id}'] = answersOf(r, widget.me));
    } catch (_) {}
  }

  String _dayHeading(BuildContext context, DateTime day) {
    final now = clock();
    final days = DateTime(day.year, day.month, day.day).difference(DateTime(now.year, now.month, now.day)).inDays;
    final l = MaterialLocalizations.of(context);
    return switch (days) {
      0 => 'Today',
      1 => 'Tomorrow',
      _ => day.year == now.year ? l.formatMediumDate(day) : l.formatShortDate(day),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final events = _events;
    final shown = events == null
        ? null
        : _day == null
        ? events
        : [
            for (final e in events)
              if (eventOn(widget.client, e, _day!)) e,
          ];
    final names = {for (final s in widget.servers) s.spaceId: s.name ?? context.l.server};
    final children = <Widget>[
      if (_month && events != null) ...[
        EventsMonth(client: widget.client, events: events, selected: _day, onSelect: (d) => setState(() => _day = d)),
        const SizedBox(height: 16),
      ],
    ];
    DateTime? lastDay;
    for (final e in shown ?? const <ServerEvent>[]) {
      final start = DateTime.fromMillisecondsSinceEpoch(e.startMs.toInt());
      final day = DateTime(start.year, start.month, start.day);
      if (lastDay == null || day != lastDay) {
        children.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
            child: Text(
              _dayHeading(context, day).toUpperCase(),
              style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        );
        lastDay = day;
      }
      children.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: EventCard(
            event: e,
            serverName: names[e.serverId],
            onCalendar: () => addToCalendar(context, e, place: placeLabel(e, null), serverName: names[e.serverId]),
            answers: _answers['${e.serverId} ${e.id}'],
            channelName: switch (e.place) {
              EventPlace_Channel(:final field0) => [
                for (final s in widget.servers) ...serverChannels(s, ChannelKind.voice),
              ].where((ch) => ch.roomId == field0).firstOrNull?.name,
              _ => null,
            },
            onGoing: (going) => _answer(e, going),
            onGoingOnce: e.repeat == null ? null : (going) => _answer(e, going, once: true),
          ),
        ),
      );
    }
    return Container(
      color: c.chatFill,
      child: Column(
        children: [
          RoomHeader(
            name: 'Upcoming',
            icon: eventsIcon,
            subtitle: context.l.eventsInAllYourServers,
            onBack: widget.onBack,
            actions: [
              _ListOrMonth(month: _month, onChanged: (m) => setState(() => _month = m)),
              if (_feeds) _feedButton(),
            ],
          ),
          Expanded(
            child: switch (events) {
              null => const Center(child: CircularProgressIndicator()),
              [] => _Message(
                icon: eventsIcon,
                title: context.l.nothingComingUp,
                detail: context.l.eventsPlannedInYourServersShow,
              ),
              _ => RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  children: [
                    for (final child in children)
                      Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: child),
                      ),
                  ],
                ),
              ),
            },
          ),
        ],
      ),
    );
  }
}

/// List, or month: the two ways to see events.
class _ListOrMonth extends StatelessWidget {
  const _ListOrMonth({required this.month, required this.onChanged});

  final bool month;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: SegmentedButton<bool>(
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(visualDensity: VisualDensity.compact),
      segments: [
        ButtonSegment(value: false, icon: Icon(Icons.view_agenda_outlined, size: 18), tooltip: 'List'),
        ButtonSegment(value: true, icon: Icon(Icons.calendar_month_rounded, size: 18), tooltip: 'Month'),
      ],
      selected: {month},
      onSelectionChanged: (s) => onChanged(s.first),
    ),
  );
}
