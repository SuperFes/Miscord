import 'package:material_ui/material_ui.dart';

import '../clock.dart';
import '../rust/api/scheduled.dart';
import '../theme.dart';
import 'timeline_controller.dart';
import '../errors.dart';
import '../l10n.dart';

/// The times offered for sending later, from [now]: soon, this evening
/// while it's still afternoon, tomorrow morning, and Monday morning when
/// that isn't tomorrow.
List<({String label, DateTime at})> laterChoices(DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  DateTime at(DateTime day, int hour) => DateTime(day.year, day.month, day.day, hour);
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  final daysToMonday = (DateTime.monday - now.weekday + 7) % 7;
  final monday = DateTime(now.year, now.month, now.day + (daysToMonday == 0 ? 7 : daysToMonday));
  return [
    (label: words.in1Hour, at: now.add(const Duration(hours: 1))),
    (label: words.in3Hours, at: now.add(const Duration(hours: 3))),
    if (now.isBefore(at(today, 16))) (label: words.thisEvening, at: at(today, 18)),
    (label: words.tomorrowMorning, at: at(tomorrow, 9)),
    if (monday != tomorrow) (label: words.mondayMorning, at: at(monday, 9)),
  ];
}

/// When a message waiting to go out goes, as "today at 18:00",
/// "tomorrow at 09:00" or "Mon 14 Dec at 09:00".
String formatSendAt(BuildContext context, DateTime at) {
  final l = MaterialLocalizations.of(context);
  final time = l.formatTimeOfDay(
    TimeOfDay.fromDateTime(at),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  final now = clock();
  final days = DateTime(at.year, at.month, at.day).difference(DateTime(now.year, now.month, now.day)).inDays;
  return switch (days) {
    0 => 'today at $time',
    1 => 'tomorrow at $time',
    _ => '${l.formatShortDate(at)} at $time',
  };
}

/// Asks when to send a message: one of [laterChoices], or a day and time
/// picked. Null if they changed their mind.
Future<DateTime?> pickSendTime(BuildContext context, {String? title, DateTime? initial}) async {
  final choice = await showDialog<Object>(
    context: context,
    builder: (context) => _SendTimeDialog(title: title ?? context.l.sendLaterTitle),
  );
  if (choice is DateTime) return choice;
  if (choice != _custom || !context.mounted) return null;
  return pickDayAndTime(context, initial: initial);
}

/// Asks for a day and a time to come, from today to a year away. Null if
/// they changed their mind or picked a time that's gone.
Future<DateTime?> pickDayAndTime(BuildContext context, {DateTime? initial}) async {
  final now = clock();
  final start = initial ?? now.add(const Duration(hours: 1));
  final day = await showDatePicker(
    context: context,
    initialDate: start,
    firstDate: DateTime(now.year, now.month, now.day),
    lastDate: now.add(const Duration(days: 365)),
  );
  if (day == null || !context.mounted) return null;
  final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(start));
  if (time == null) return null;
  final at = DateTime(day.year, day.month, day.day, time.hour, time.minute);
  if (!at.isAfter(clock())) {
    if (context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(context.l.thatTimeHasAlreadyGone)));
    }
    return null;
  }
  return at;
}

const _custom = 'custom';

class _SendTimeDialog extends StatelessWidget {
  const _SendTimeDialog({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget option(String label, String? detail, IconData icon, Object result) => ListTile(
      leading: Icon(icon, color: c.textMuted),
      title: Text(label, style: TextStyle(color: c.text)),
      subtitle: detail == null ? null : Text(detail, style: TextStyle(color: c.textMuted, fontSize: 12)),
      shape: context.shapes.control(),
      hoverColor: c.hover,
      onTap: () => Navigator.of(context).pop(result),
    );
    return Dialog(
      backgroundColor: c.sidebar,
      insetPadding: const EdgeInsets.all(16),
      shape: context.shapes.surface(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 20, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  title,
                  style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(height: 8),
              for (final (:label, :at) in laterChoices(clock()))
                option(label, formatSendAt(context, at), Icons.schedule_rounded, at),
              option(context.l.pickADayAndTime, null, Icons.calendar_month_rounded, _custom),
            ],
          ),
        ),
      ),
    );
  }
}

/// The line above the message box while messages wait to go out here.
class ScheduledBanner extends StatelessWidget {
  const ScheduledBanner({super.key, required this.controller, required this.onError});

  final TimelineController controller;
  final ValueChanged<String> onError;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final count = controller.scheduled.length;
    final next = DateTime.fromMillisecondsSinceEpoch(controller.scheduled.first.sendAtMs.toInt());
    return Material(
      color: c.elevated,
      shape: context.shapes.corners(const BorderRadius.vertical(top: Radius.circular(11))),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showScheduledMessages(context, controller, onError: onError),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Row(
            children: [
              Icon(Icons.schedule_send_rounded, size: 16, color: c.textMuted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  count == 1
                      ? '1 message will be sent ${formatSendAt(context, next)}'
                      : '$count messages waiting, the next ${formatSendAt(context, next)}',
                  style: TextStyle(color: c.textMuted, fontSize: 13),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                context.l.seeAll,
                style: TextStyle(color: c.link, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The messages waiting to go out here, to change, send now or cancel.
Future<void> showScheduledMessages(
  BuildContext context,
  TimelineController controller, {
  required ValueChanged<String> onError,
}) => showDialog<void>(
  context: context,
  builder: (_) => _ScheduledDialog(controller: controller, onError: onError),
);

class _ScheduledDialog extends StatefulWidget {
  const _ScheduledDialog({required this.controller, required this.onError});

  final TimelineController controller;
  final ValueChanged<String> onError;

  @override
  State<_ScheduledDialog> createState() => _ScheduledDialogState();
}

class _ScheduledDialogState extends State<_ScheduledDialog> {
  TimelineController get _c => widget.controller;

  /// The message being changed, or acted on.
  String? _busy;

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    if (_c.scheduled.isEmpty) {
      Navigator.of(context).pop();
    } else {
      setState(() {});
    }
  }

  Future<void> _act(ScheduledMessage m, Future<void> Function() action, String failed) async {
    setState(() => _busy = m.id);
    try {
      await action();
    } catch (e) {
      widget.onError('$failed: ${errorText(e)}');
    }
    await _c.refreshScheduled();
    if (mounted) setState(() => _busy = null);
  }

  Future<void> _edit(ScheduledMessage m) async {
    final later = _c.later!;
    final result = await showDialog<({String text, DateTime at})>(
      context: context,
      builder: (_) => _EditScheduledDialog(message: m),
    );
    if (result == null) return;
    final textChanged = result.text.trim() != m.body?.trim();
    await _act(
      m,
      () => later.client.reschedule(
        id: m.id,
        draft: textChanged ? _c.draftOf(result.text.trim(), const {}) : null,
        sendAtMs: BigInt.from(result.at.millisecondsSinceEpoch),
      ),
      words.couldntChangeIt3,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final later = _c.later!;
    return Dialog(
      backgroundColor: c.sidebar,
      insetPadding: const EdgeInsets.all(16),
      shape: context.shapes.surface(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.l.sendingLater,
                style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _c.scheduled.length,
                  separatorBuilder: (_, _) => Divider(height: 20, color: c.border),
                  itemBuilder: (context, i) {
                    final m = _c.scheduled[i];
                    final at = DateTime.fromMillisecondsSinceEpoch(m.sendAtMs.toInt());
                    final busy = _busy == m.id;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.schedule_rounded, size: 14, color: c.textMuted),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Sends ${formatSendAt(context, at)}${m.replyTo != null ? ', as a reply' : ''}',
                                style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          m.body ?? context.l.thisDeviceCantReadItBut,
                          maxLines: 6,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: m.body == null ? c.textFaint : c.text,
                            fontStyle: m.body == null ? FontStyle.italic : null,
                          ),
                        ),
                        if (!m.onServer)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              context.l.yourHomeserverCantHoldItSo,
                              style: TextStyle(color: c.warning, fontSize: 12),
                            ),
                          ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 4,
                          children: [
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () => _act(
                                      m,
                                      () => later.client.sendScheduledNow(id: m.id),
                                      context.l.couldntSendIt2,
                                    ),
                              child: Text(context.l.sendNow),
                            ),
                            if (m.body != null)
                              TextButton(onPressed: busy ? null : () => _edit(m), child: Text(context.l.edit)),
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () => _act(
                                      m,
                                      () => later.client.cancelScheduled(id: m.id),
                                      context.l.couldntCancelIt,
                                    ),
                              style: TextButton.styleFrom(foregroundColor: c.mention),
                              child: Text(context.l.dontSend),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l.close)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Changes a waiting message's words or time.
class _EditScheduledDialog extends StatefulWidget {
  const _EditScheduledDialog({required this.message});

  final ScheduledMessage message;

  @override
  State<_EditScheduledDialog> createState() => _EditScheduledDialogState();
}

class _EditScheduledDialogState extends State<_EditScheduledDialog> {
  late final _text = TextEditingController(text: widget.message.body);
  late DateTime _at = DateTime.fromMillisecondsSinceEpoch(widget.message.sendAtMs.toInt());

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Dialog(
      backgroundColor: c.sidebar,
      insetPadding: const EdgeInsets.all(16),
      shape: context.shapes.surface(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.l.changeMessage,
                style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _text,
                autofocus: true,
                minLines: 2,
                maxLines: 8,
                style: TextStyle(color: c.text),
                decoration: InputDecoration(filled: true, fillColor: c.panel, border: const OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.schedule_rounded, size: 16, color: c.textMuted),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(context.l.sends(formatSendAt(context, _at)), style: TextStyle(color: c.textMuted)),
                  ),
                  TextButton(
                    onPressed: () async {
                      final at = await pickSendTime(context, title: context.l.sendIt, initial: _at);
                      if (at != null && mounted) setState(() => _at = at);
                    },
                    child: Text(context.l.changeTime),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l.cancel)),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
                    onPressed: () {
                      if (_text.text.trim().isEmpty) return;
                      Navigator.of(context).pop((text: _text.text, at: _at));
                    },
                    child: Text(context.l.save),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
