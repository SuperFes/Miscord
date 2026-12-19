import 'dart:typed_data' hide Uint64List;

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart' show Uint64List;

import 'package:material_ui/material_ui.dart';

import '../rust/api/client.dart';
import '../rust/api/server_events.dart';
import '../theme.dart';
import '../l10n.dart';

/// How often an event comes round: what the core keeps (see
/// `miscord_core::recurrence`), and the words and pickers for it.

const repeatWeekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _monthNames = [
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

/// A repeat, with what it doesn't pick left empty.
EventRepeat makeRepeat(
  RepeatEvery every, {
  int interval = 1,
  List<RepeatDay> days = const [],
  List<int> monthDays = const [],
  List<int> months = const [],
  BigInt? untilMs,
  int? count,
  List<BigInt> skipped = const [],
  List<MovedTime> moved = const [],
}) => EventRepeat(
  every: every,
  interval: interval < 1 ? 1 : interval,
  days: days,
  monthDays: Int8List.fromList(monthDays),
  months: Uint8List.fromList(months),
  untilMs: untilMs,
  count: count,
  skipped: Uint64List.fromList(skipped),
  moved: moved,
);

/// [r] with another end, or none.
EventRepeat repeatEnding(EventRepeat r, {BigInt? untilMs, int? count}) => EventRepeat(
  every: r.every,
  interval: r.interval,
  days: r.days,
  monthDays: r.monthDays,
  months: r.months,
  untilMs: untilMs,
  count: count,
  skipped: r.skipped,
  moved: r.moved,
);

/// Whether [a] and [b] come round alike (their skipped times aside).
bool sameRepeat(EventRepeat? a, EventRepeat? b) {
  if (a == null || b == null) return a == b;
  bool same<T>(List<T> x, List<T> y) =>
      x.length == y.length && [for (var i = 0; i < x.length; i++) x[i] == y[i]].every((s) => s);
  return a.every == b.every &&
      a.interval == b.interval &&
      same(a.days, b.days) &&
      same(a.monthDays, b.monthDays) &&
      same(a.months, b.months) &&
      a.untilMs == b.untilMs &&
      a.count == b.count;
}

/// Which of its month's weekdays [at] is: 1 for the first.
int nthInMonth(DateTime at) => (at.day - 1) ~/ 7 + 1;

/// Whether [at] is its month's last of its weekday.
bool lastInMonth(DateTime at) => at.day + 7 > DateTime(at.year, at.month + 1, 0).day;

String ordinal(int n) => switch (n % 100) {
  11 || 12 || 13 => '${n}th',
  _ => switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  },
};

String _nthWord(int n) => switch (n) {
  1 => 'first',
  2 => 'second',
  3 => 'third',
  4 => 'fourth',
  5 => 'fifth',
  -1 => 'last',
  -2 => 'second to last',
  _ when n > 0 => ordinal(n),
  _ => '${ordinal(-n)} to last',
};

String _andList(List<String> items) => switch (items.length) {
  0 => '',
  1 => items.single,
  _ => '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}',
};

/// How often [r] comes round, from a first time at [at]: "Monthly on the
/// third Saturday", "Every Tuesday and Thursday", "Every other Saturday".
String repeatLabel(EventRepeat r, DateTime at) {
  final n = r.interval;
  String weekday(int w) => repeatWeekdays[(w.clamp(1, 7)) - 1];
  String plainDays(List<RepeatDay> days) => _andList([for (final d in days) weekday(d.weekday)]);
  String pickedDays(List<RepeatDay> days) {
    final groups = <int, List<int>>{};
    for (final d in days) {
      groups.putIfAbsent(d.weekday, () => []).add(d.nth);
    }
    return _andList([
      for (final MapEntry(key: w, value: nths) in groups.entries)
        nths.contains(0) ? 'every ${weekday(w)}' : 'the ${_andList([for (final k in nths) _nthWord(k)])} ${weekday(w)}',
    ]);
  }

  String monthDays() => _andList([
    for (final d in r.monthDays)
      switch (d) {
        -1 => 'the last day',
        _ when d < 0 => 'the ${_nthWord(d)} day',
        _ => 'the ${ordinal(d)}',
      },
  ]);
  var text = switch (r.every) {
    RepeatEvery.day =>
      n == 1 && r.days.length == 5 && [1, 2, 3, 4, 5].every((w) => r.days.any((d) => d.weekday == w))
          ? words.everyWeekday
          : r.days.isEmpty
          ? (n == 1 ? words.everyDay : words.everyDays(n))
          : '${n == 1 ? 'Every day' : 'Every $n days'} on ${plainDays(r.days)}',
    RepeatEvery.week => () {
      final days = r.days.isEmpty ? weekday(at.weekday) : plainDays(r.days);
      return switch (n) {
        1 => 'Every $days',
        2 => words.everyOther(days),
        _ => words.everyWeeksOn(n, days),
      };
    }(),
    RepeatEvery.month => () {
      final every = switch (n) {
        1 => 'Monthly',
        2 => words.everyOtherMonth,
        _ => words.everyMonths(n),
      };
      final on = r.days.isNotEmpty
          ? pickedDays(r.days)
          : r.monthDays.isNotEmpty
          ? monthDays()
          : 'the ${ordinal(at.day)}';
      return '$every on $on';
    }(),
    RepeatEvery.year => () {
      final every = n == 1 ? words.everyYear : words.everyYears(n);
      final months = _andList([
        for (final m in (r.months.isEmpty ? [at.month] : r.months)) _monthNames[m.clamp(1, 12) - 1],
      ]);
      if (r.days.isNotEmpty) return '$every on ${pickedDays(r.days)} of $months';
      if (r.monthDays.isNotEmpty) return '$every on ${monthDays()} of $months';
      return '$every on $months ${at.day}';
    }(),
  };
  if (r.count case final count?) text += ', $count times';
  if (r.untilMs case final until?) {
    final u = DateTime.fromMillisecondsSinceEpoch(until.toInt());
    text += ', until ${_monthNames[u.month - 1].substring(0, 3)} ${u.day}, ${u.year}';
  }
  return text;
}

/// The usual ways an event starting at [at] might repeat, as calendars
/// offer them.
List<EventRepeat> repeatSuggestions(DateTime at) {
  final weekday = at.weekday;
  final nth = nthInMonth(at);
  return [
    makeRepeat(RepeatEvery.day),
    if (weekday <= 5) makeRepeat(RepeatEvery.day, days: [for (var w = 1; w <= 5; w++) RepeatDay(weekday: w, nth: 0)]),
    makeRepeat(RepeatEvery.week),
    makeRepeat(RepeatEvery.week, interval: 2),
    if (nth <= 4)
      makeRepeat(
        RepeatEvery.month,
        days: [RepeatDay(weekday: weekday, nth: nth)],
      ),
    if (lastInMonth(at)) makeRepeat(RepeatEvery.month, days: [RepeatDay(weekday: weekday, nth: -1)]),
    makeRepeat(RepeatEvery.month),
    if (at.day == DateTime(at.year, at.month + 1, 0).day && at.day >= 28)
      makeRepeat(RepeatEvery.month, monthDays: [-1]),
    makeRepeat(RepeatEvery.year),
  ];
}

/// An event as far as working out when it is goes: from [start], repeating.
ServerEvent previewEvent(DateTime start, EventRepeat repeat) => ServerEvent(
  id: '',
  serverId: '',
  title: '',
  startMs: BigInt.from(start.millisecondsSinceEpoch),
  firstStartMs: BigInt.from(start.millisecondsSinceEpoch),
  cancelled: false,
  creator: '',
  repeat: repeat,
);

/// When [e] starts from [from] until before [until], by the core's reckoning.
List<DateTime> eventStarts(MiscordClient client, ServerEvent e, DateTime from, DateTime until) => [
  for (final ms in client.serverEventStarts(
    event: e,
    fromMs: BigInt.from(from.millisecondsSinceEpoch),
    untilMs: BigInt.from(until.millisecondsSinceEpoch),
  ))
    DateTime.fromMillisecondsSinceEpoch(ms.toInt()),
];

/// Whether [e] (or one of its repeats) starts on [day].
bool eventOn(MiscordClient client, ServerEvent e, DateTime day) => eventStarts(
  client,
  e,
  DateTime(day.year, day.month, day.day),
  DateTime(day.year, day.month, day.day + 1),
).isNotEmpty;

/// Asks how an event starting at [start] repeats, beyond the usual ways.
Future<EventRepeat?> pickCustomRepeat(
  BuildContext context,
  MiscordClient client,
  DateTime start,
  EventRepeat? current,
) => showDialog<EventRepeat>(
  context: context,
  builder: (_) => _CustomRepeat(client: client, start: start, current: current),
);

enum _Ends { never, on, after }

class _CustomRepeat extends StatefulWidget {
  const _CustomRepeat({required this.client, required this.start, this.current});

  final MiscordClient client;
  final DateTime start;
  final EventRepeat? current;

  @override
  State<_CustomRepeat> createState() => _CustomRepeatState();
}

class _CustomRepeatState extends State<_CustomRepeat> {
  late final DateTime _start = widget.start;
  late RepeatEvery _every = widget.current?.every ?? RepeatEvery.week;
  late final _interval = TextEditingController(text: '${widget.current?.interval ?? 1}');
  late final Set<int> _weekDays = {
    for (final d in widget.current?.days ?? const <RepeatDay>[])
      if (d.nth == 0) d.weekday,
  }..addAll(widget.current?.days.isEmpty ?? true ? {_start.weekday} : {});

  /// For a monthly or yearly one: by day of the month, or by weekday.
  late bool _byWeekday = widget.current?.days.isNotEmpty ?? false;
  late int _monthDay = widget.current?.monthDays.firstOrNull ?? _start.day;
  late final Set<int> _nths = {
    for (final d in widget.current?.days ?? const <RepeatDay>[])
      if (d.nth != 0) d.nth,
  }..addAll((widget.current?.days.every((d) => d.nth == 0) ?? true) ? {nthInMonth(_start).clamp(1, 4)} : {});
  late int _weekday = widget.current?.days.firstOrNull?.weekday ?? _start.weekday;
  late int _month = widget.current?.months.firstOrNull ?? _start.month;
  late _Ends _ends = widget.current?.count != null
      ? _Ends.after
      : widget.current?.untilMs != null
      ? _Ends.on
      : _Ends.never;
  late DateTime _until = widget.current?.untilMs == null
      ? DateTime(_start.year, _start.month + 3, _start.day)
      : DateTime.fromMillisecondsSinceEpoch(widget.current!.untilMs!.toInt());
  late final _count = TextEditingController(text: '${widget.current?.count ?? 10}');

  @override
  void dispose() {
    _interval.dispose();
    _count.dispose();
    super.dispose();
  }

  EventRepeat get _repeat {
    final interval = (int.tryParse(_interval.text) ?? 1).clamp(1, 99);
    final byWeekday = [
      for (final n in (_nths.toList()..sort((a, b) => (a < 0 ? 10 - a : a).compareTo(b < 0 ? 10 - b : b))))
        RepeatDay(weekday: _weekday, nth: n),
    ];
    final r = switch (_every) {
      RepeatEvery.day => makeRepeat(RepeatEvery.day, interval: interval),
      RepeatEvery.week => makeRepeat(
        RepeatEvery.week,
        interval: interval,
        days: _weekDays.length == 1 && _weekDays.single == _start.weekday
            ? const []
            : [for (final w in (_weekDays.toList()..sort())) RepeatDay(weekday: w, nth: 0)],
      ),
      RepeatEvery.month =>
        _byWeekday
            ? makeRepeat(RepeatEvery.month, interval: interval, days: byWeekday)
            : makeRepeat(
                RepeatEvery.month,
                interval: interval,
                monthDays: _monthDay == _start.day ? const [] : [_monthDay],
              ),
      RepeatEvery.year =>
        _byWeekday
            ? makeRepeat(RepeatEvery.year, interval: interval, days: byWeekday, months: [_month])
            : _month == _start.month && _monthDay == _start.day
            ? makeRepeat(RepeatEvery.year, interval: interval)
            : makeRepeat(RepeatEvery.year, interval: interval, monthDays: [_monthDay], months: [_month]),
    };
    return switch (_ends) {
      _Ends.never => r,
      _Ends.on => repeatEnding(
        r,
        untilMs: BigInt.from(DateTime(_until.year, _until.month, _until.day, 23, 59, 59).millisecondsSinceEpoch),
      ),
      _Ends.after => repeatEnding(r, count: (int.tryParse(_count.text) ?? 1).clamp(1, 999)),
    };
  }

  /// Whether what's picked can come round at all.
  bool get _valid => switch (_every) {
    RepeatEvery.week => _weekDays.isNotEmpty,
    RepeatEvery.month || RepeatEvery.year => !_byWeekday || _nths.isNotEmpty,
    RepeatEvery.day => true,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l = MaterialLocalizations.of(context);
    final repeat = _repeat;
    final next = _valid
        ? eventStarts(
            widget.client,
            previewEvent(_start, repeat),
            _start,
            DateTime(_start.year + 5, _start.month, _start.day),
          ).take(4).toList()
        : const <DateTime>[];
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.5),
      ),
    );
    Widget weekdayMenu() => DropdownButton<int>(
      key: const ValueKey('repeat-weekday'),
      value: _weekday,
      items: [for (var w = 1; w <= 7; w++) DropdownMenuItem(value: w, child: Text(repeatWeekdays[w - 1]))],
      onChanged: (w) => setState(() => _weekday = w ?? _weekday),
    );
    final byWhat = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RadioGroup<bool>(
          groupValue: _byWeekday,
          onChanged: (v) => setState(() => _byWeekday = v ?? false),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Radio<bool>(key: ValueKey('repeat-by-day'), value: false),
                  Text(context.l.onDay),
                  const SizedBox(width: 12),
                  DropdownButton<int>(
                    key: const ValueKey('repeat-month-day'),
                    value: _monthDay,
                    items: [
                      for (var d = 1; d <= 31; d++) DropdownMenuItem(value: d, child: Text(ordinal(d))),
                      const DropdownMenuItem(value: -1, child: Text('last')),
                    ],
                    onChanged: (d) => setState(() {
                      _monthDay = d ?? _monthDay;
                      _byWeekday = false;
                    }),
                  ),
                ],
              ),
              Row(
                children: [
                  const Radio<bool>(key: ValueKey('repeat-by-weekday'), value: true),
                  Text(context.l.onThe),
                  const SizedBox(width: 12),
                  weekdayMenu(),
                ],
              ),
            ],
          ),
        ),
        if (_byWeekday)
          Padding(
            padding: const EdgeInsets.only(left: 48, top: 4),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final n in [1, 2, 3, 4, -1])
                  FilterChip(
                    key: ValueKey('repeat-nth-$n'),
                    label: Text(n == -1 ? context.l.last : ordinal(n)),
                    selected: _nths.contains(n),
                    onSelected: (on) => setState(() => on ? _nths.add(n) : _nths.remove(n)),
                  ),
              ],
            ),
          ),
      ],
    );
    return AlertDialog(
      title: Text(context.l.repeats),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(context.l.every),
                const SizedBox(width: 12),
                SizedBox(
                  width: 64,
                  child: TextField(
                    key: const ValueKey('repeat-interval'),
                    controller: _interval,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(isDense: true),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                DropdownButton<RepeatEvery>(
                  key: const ValueKey('repeat-every'),
                  value: _every,
                  items: [
                    for (final e in RepeatEvery.values)
                      DropdownMenuItem(
                        value: e,
                        child: Text(
                          '${switch (e) {
                            RepeatEvery.day => 'day',
                            RepeatEvery.week => 'week',
                            RepeatEvery.month => 'month',
                            RepeatEvery.year => 'year',
                          }}${_interval.text == '1' ? '' : 's'}',
                        ),
                      ),
                  ],
                  onChanged: (e) => setState(() => _every = e ?? _every),
                ),
              ],
            ),
            if (_every == RepeatEvery.week) ...[
              label('On'),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var w = 1; w <= 7; w++)
                    FilterChip(
                      key: ValueKey('repeat-weekday-$w'),
                      label: Text(repeatWeekdays[w - 1].substring(0, 3)),
                      tooltip: repeatWeekdays[w - 1],
                      selected: _weekDays.contains(w),
                      onSelected: (on) => setState(() => on ? _weekDays.add(w) : _weekDays.remove(w)),
                    ),
                ],
              ),
            ],
            if (_every == RepeatEvery.month) ...[label('On'), byWhat],
            if (_every == RepeatEvery.year) ...[
              label('In'),
              DropdownButton<int>(
                key: const ValueKey('repeat-month'),
                value: _month,
                items: [for (var m = 1; m <= 12; m++) DropdownMenuItem(value: m, child: Text(_monthNames[m - 1]))],
                onChanged: (m) => setState(() => _month = m ?? _month),
              ),
              byWhat,
            ],
            label('Ends'),
            RadioGroup<_Ends>(
              groupValue: _ends,
              onChanged: (v) => setState(() => _ends = v ?? _ends),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Radio(key: ValueKey('repeat-never'), value: _Ends.never),
                      Text(context.l.never),
                    ],
                  ),
                  Row(
                    children: [
                      const Radio(key: ValueKey('repeat-until'), value: _Ends.on),
                      Text(context.l.onLabel),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _until.isBefore(_start) ? _start : _until,
                            firstDate: _start,
                            lastDate: DateTime(_start.year + 20),
                          );
                          if (picked != null && mounted) {
                            setState(() {
                              _until = picked;
                              _ends = _Ends.on;
                            });
                          }
                        },
                        child: Text(l.formatMediumDate(_until)),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      const Radio(key: ValueKey('repeat-after'), value: _Ends.after),
                      Text(context.l.after),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 64,
                        child: TextField(
                          key: const ValueKey('repeat-count'),
                          controller: _count,
                          keyboardType: TextInputType.number,
                          textAlign: TextAlign.center,
                          decoration: const InputDecoration(isDense: true),
                          onChanged: (_) => setState(() => _ends = _Ends.after),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Text('times'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: ShapeDecoration(color: c.panel, shape: context.shapes.surface(8)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _valid
                        ? repeatLabel(repeat, _start)
                        : 'Pick at least one ${_every == RepeatEvery.week ? 'day' : 'week'}',
                    key: const ValueKey('repeat-summary'),
                    style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                  ),
                  if (next.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Next: ${next.map(l.formatMediumDate).join(' · ')}',
                      style: TextStyle(color: c.textMuted, fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
        FilledButton(
          key: const ValueKey('repeat-done'),
          onPressed: _valid ? () => Navigator.pop(context, repeat) : null,
          child: Text(context.l.done),
        ),
      ],
    );
  }
}
