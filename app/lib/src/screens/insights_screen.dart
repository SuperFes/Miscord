import 'package:material_ui/material_ui.dart';

import '../clock.dart';
import '../errors.dart';
import '../l10n.dart';
import '../rust/api/insights.dart';
import '../theme.dart';

/// A server's insights for those who look after it, as Discord's: the
/// last 30 days of joins, leaves and talk, and its busiest channels and
/// hours. Counts only, from the history this device can read.
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key, required this.load, required this.serverName});

  /// Asks for them, hours in our time zone.
  final Future<ServerInsights> Function(int offsetMinutes) load;
  final String serverName;

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  late Future<ServerInsights> _insights = _ask();

  Future<ServerInsights> _ask() => widget.load(clock().timeZoneOffset.inMinutes);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(
        backgroundColor: c.chat,
        title: Text(context.l.serverInsights),
        actions: [
          IconButton(
            tooltip: context.l.countAgain,
            onPressed: () => setState(() => _insights = _ask()),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: FutureBuilder<ServerInsights>(
        future: _insights,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(
              child: Text(context.l.couldntCountThem(errorText(snap.error!)), style: TextStyle(color: c.textMuted)),
            );
          }
          final i = snap.data;
          if (i == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  const SizedBox(height: 12),
                  Text(context.l.readingTheLast30Days, style: TextStyle(color: c.textMuted)),
                ],
              ),
            );
          }
          return InsightsView(insights: i);
        },
      ),
    );
  }
}

/// What [InsightsScreen] shows, once counted.
class InsightsView extends StatelessWidget {
  const InsightsView({super.key, required this.insights});

  final ServerInsights insights;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final i = insights;
    final today = DateUtils.dateOnly(clock());
    String dayLabel(int index) =>
        MaterialLocalizations.of(context)
            .formatShortMonthDay(today.subtract(Duration(days: i.messages.length - 1 - index)));
    String hourLabel(int hour) => MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay(hour: hour, minute: 0));
    final joined = i.joins.fold<int>(0, (a, b) => a + b);
    final left = i.leaves.fold<int>(0, (a, b) => a + b);
    final said = i.messages.fold<int>(0, (a, b) => a + b);
    final busiestHour = i.byHour.isEmpty || said == 0
        ? null
        : i.byHour.indexOf(i.byHour.reduce((a, b) => a > b ? a : b));
    final most = i.channels.isEmpty ? 0 : i.channels.first.messages;
    final heading = TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w700);
    final note = TextStyle(color: c.textMuted, fontSize: 12.5);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        Text(context.l.theLast30DaysCountsOnly, style: note),
        if (i.partial) ...[
          const SizedBox(height: 6),
          Text(context.l.someChannelsHaveMoreHistory, style: note.copyWith(color: c.warning)),
        ],
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _Stat(label: context.l.members, value: i.members),
            _Stat(label: context.l.talkedThisWeek, value: i.talkersWeek),
            _Stat(label: context.l.talkedIn30Days, value: i.talkersMonth),
            _Stat(label: context.l.messages, value: said),
            _Stat(label: context.l.insightsJoined, value: joined),
            _Stat(label: context.l.insightsLeft, value: left),
          ],
        ),
        const SizedBox(height: 28),
        Text(context.l.messagesEachDay, style: heading),
        const SizedBox(height: 10),
        Bars(
          key: const ValueKey('insights-messages'),
          up: i.messages,
          tip: (n) => context.l.nMessagesOn(i.messages[n], dayLabel(n)),
        ),
        _Axis(start: dayLabel(0), end: context.l.today),
        const SizedBox(height: 28),
        Row(
          children: [
            Expanded(child: Text(context.l.joinsAndLeaves, style: heading)),
            _Key(color: c.accent, label: context.l.insightsJoined),
            const SizedBox(width: 12),
            _Key(color: c.textFaint, label: context.l.insightsLeft),
          ],
        ),
        const SizedBox(height: 10),
        Bars(
          key: const ValueKey('insights-members'),
          up: i.joins,
          down: i.leaves,
          tip: (n) => context.l.joinedLeftOn(i.joins[n], i.leaves[n], dayLabel(n)),
        ),
        _Axis(start: dayLabel(0), end: context.l.today),
        const SizedBox(height: 28),
        Text(context.l.busiestHours, style: heading),
        if (busiestHour != null) ...[
          const SizedBox(height: 2),
          Text(context.l.busiestAroundX(hourLabel(busiestHour)), style: note),
        ],
        const SizedBox(height: 10),
        Bars(
          key: const ValueKey('insights-hours'),
          up: i.byHour,
          tip: (n) => context.l.nMessagesAround(i.byHour[n], hourLabel(n)),
        ),
        _Axis(start: hourLabel(0), middle: hourLabel(12), end: hourLabel(23)),
        const SizedBox(height: 28),
        Text(context.l.busiestChannels, style: heading),
        const SizedBox(height: 10),
        if (i.channels.isEmpty) Text(context.l.nobodyHasTalkedYet, style: note),
        for (final ch in i.channels)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '#${ch.name}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Text(context.l.nMessagesFromNPeople(ch.messages, ch.talkers), style: note),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: most == 0 ? 0 : ch.messages / most,
                    minHeight: 6,
                    color: c.accent,
                    backgroundColor: c.panel,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A headline number.
class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: 150,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: ShapeDecoration(color: c.panel, shape: context.shapes.surface()),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: c.textMuted, fontSize: 12.5)),
          const SizedBox(height: 4),
          Text(
            MaterialLocalizations.of(context).formatDecimal(value),
            style: TextStyle(color: c.text, fontSize: 24, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
      ),
      const SizedBox(width: 5),
      Text(label, style: TextStyle(color: context.colors.textMuted, fontSize: 12.5)),
    ],
  );
}

/// The first, middle and last labels under a row of bars.
class _Axis extends StatelessWidget {
  const _Axis({required this.start, required this.end, this.middle});

  final String start;
  final String? middle;
  final String end;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(color: context.colors.textFaint, fontSize: 11.5);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(start, style: style),
          if (middle != null) Text(middle!, style: style),
          Text(end, style: style),
        ],
      ),
    );
  }
}

/// A row of bars, one per value: [up] above the baseline in the accent
/// colour, and [down] (if given) below it in grey. Each tells its count on
/// hover or long press.
class Bars extends StatelessWidget {
  const Bars({super.key, required this.up, this.down, required this.tip, this.height = 120});

  final List<int> up;
  final List<int>? down;
  final String Function(int index) tip;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final down = this.down;
    final top = up.fold<int>(1, (m, v) => v > m ? v : m);
    final bottom = down?.fold<int>(1, (m, v) => v > m ? v : m) ?? 0;
    // Room below the line in proportion to what goes there.
    final upHeight = down == null ? height : height * top / (top + bottom);
    final downHeight = height - upHeight;
    Widget bar(double size, Color color, {required bool below}) => Container(
      height: size == 0 ? 0 : size.clamp(2, double.infinity),
      decoration: BoxDecoration(
        color: color,
        borderRadius: below
            ? const BorderRadius.vertical(bottom: Radius.circular(4))
            : const BorderRadius.vertical(top: Radius.circular(4)),
      ),
    );
    return Stack(
      children: [
        SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var n = 0; n < up.length; n++)
                Expanded(
                  child: Tooltip(
                    message: tip(n),
                    child: Semantics(
                      label: tip(n),
                      child: Container(
                        // A gap between bars; the whole column is the target.
                        color: Colors.transparent,
                        padding: const EdgeInsets.symmetric(horizontal: 1),
                        child: Column(
                          children: [
                            SizedBox(
                              height: upHeight,
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: bar(upHeight * up[n] / top, c.accent, below: false),
                              ),
                            ),
                            if (down != null)
                              SizedBox(
                                height: downHeight,
                                child: Align(
                                  alignment: Alignment.topCenter,
                                  child: bar(downHeight * down[n] / bottom, c.textFaint, below: true),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        // The baseline.
        Positioned(
          left: 0,
          right: 0,
          top: upHeight - 0.5,
          child: IgnorePointer(child: Container(height: 1, color: c.border)),
        ),
      ],
    );
  }
}
