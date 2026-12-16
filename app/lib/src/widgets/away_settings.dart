import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../away.dart';
import '../errors.dart';
import '../l10n.dart';
import '../rust/api/away.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart' show ProfileEdit, UserStatus;
import '../theme.dart';

/// Settings → Out of office: an automatic reply to DMs while we're away,
/// and "In a meeting" from our calendar.
class AwaySettings extends StatefulWidget {
  const AwaySettings({super.key, required this.client, this.busy, this.meetings});

  final MiscordClient client;

  /// Asks the calendar; the core's unless a test's.
  final Future<CalendarBusy?> Function(String url)? busy;

  /// Told to look again when the calendar's settings change.
  final MeetingStatus? meetings;

  @override
  State<AwaySettings> createState() => _AwaySettingsState();
}

class _AwaySettingsState extends State<AwaySettings> {
  OutOfOffice? _away;
  bool _loaded = false;
  bool _saving = false;
  final _message = TextEditingController();
  DateTime? _until;
  bool _inStatus = true;
  String? _error;

  final _calendar = TextEditingController();
  bool _meetingStatus = false;
  String? _checked;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _message.dispose();
    _calendar.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final (away, prefs) = await (widget.client.outOfOffice(), SharedPreferences.getInstance()).wait;
      if (!mounted) return;
      setState(() {
        _away = away;
        _message.text = away?.message ?? '';
        _until = away?.untilMs == null ? null : DateTime.fromMillisecondsSinceEpoch(away!.untilMs!.toInt());
        _calendar.text = prefs.getString(MeetingStatus.urlKey) ?? '';
        _meetingStatus = prefs.getBool(MeetingStatus.onKey) ?? false;
        _loaded = true;
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  bool get _on => _away != null;

  Future<void> _setAway(bool on) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final now = DateTime.now().millisecondsSinceEpoch;
      final message = _message.text.trim().isEmpty ? context.l.imAwayAndWillAnswer : _message.text.trim();
      final until = _until == null ? null : BigInt.from(_until!.millisecondsSinceEpoch);
      final away = on
          ? OutOfOffice(message: message, sinceMs: _away?.sinceMs ?? BigInt.from(now), untilMs: until)
          : null;
      await widget.client.setOutOfOffice(away: away);
      // Our status says so too, unless it says something of our own.
      if (_inStatus) {
        final status = (await widget.client.userCard(userId: widget.client.userId() ?? '')).status;
        if (on && (status == null || status.emoji == _awayEmoji)) {
          await widget.client.editProfile(
            edit: ProfileEdit.status(UserStatus(emoji: _awayEmoji, text: words.outOfOffice, expiresTs: until)),
          );
        } else if (!on && status?.emoji == _awayEmoji) {
          await widget.client.editProfile(edit: const ProfileEdit.status());
        }
      }
      if (!mounted) return;
      setState(() {
        _away = away;
        if (away != null) _message.text = away.message;
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static const _awayEmoji = '🌴';

  Future<void> _pickUntil() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _until ?? now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    // Back at the start of that day.
    setState(() => _until = DateTime(picked.year, picked.month, picked.day));
    if (_on) await _setAway(true);
  }

  Future<void> _saveCalendar() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(MeetingStatus.urlKey, _calendar.text.trim());
    await prefs.setBool(MeetingStatus.onKey, _meetingStatus);
    unawaited(widget.meetings?.check());
  }

  Future<void> _check() async {
    final url = _calendar.text.trim();
    if (url.isEmpty) return;
    setState(() => _checked = context.l.looking);
    try {
      final busy = await (widget.busy ?? ((u) => calendarBusy(url: u)))(url);
      if (!mounted) return;
      setState(
        () => _checked = busy == null
            ? context.l.notInAMeetingNow
            : context.l.inAMeetingUntil(
                DateFormat.jm().format(DateTime.fromMillisecondsSinceEpoch(busy.untilMs.toInt())),
              ),
      );
    } catch (e) {
      if (mounted) setState(() => _checked = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    TextStyle detail() => TextStyle(color: c.textMuted, height: 1.35);
    if (!_loaded) {
      return _error == null
          ? const Center(
              child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
            )
          : Text(_error!, style: TextStyle(color: c.mention));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(context.l.imOutOfOffice, style: TextStyle(color: c.text)),
          subtitle: Text(context.l.whoeverMessagesYouInADm, style: detail()),
          value: _on,
          onChanged: _saving ? null : _setAway,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _message,
          minLines: 2,
          maxLines: 5,
          decoration: InputDecoration(
            labelText: context.l.whatTheyreTold,
            hintText: context.l.imAwayAndWillAnswer,
            border: const OutlineInputBorder(),
          ),
          onSubmitted: _on ? (_) => _setAway(true) : null,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: _pickUntil,
              icon: const Icon(Icons.event_outlined, size: 18),
              label: Text(
                _until == null ? context.l.untilITurnItOff : context.l.backOn(DateFormat.yMMMEd().format(_until!)),
              ),
            ),
            if (_until != null)
              TextButton(
                onPressed: () {
                  setState(() => _until = null);
                  if (_on) unawaited(_setAway(true));
                },
                child: Text(context.l.noEndDate),
              ),
            if (_on) FilledButton(onPressed: _saving ? null : () => _setAway(true), child: Text(context.l.saveMessage)),
          ],
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(context.l.sayItInMyStatus, style: TextStyle(color: c.text)),
          value: _inStatus,
          onChanged: (v) => setState(() => _inStatus = v ?? true),
        ),
        if (_error case final e?) Text(e, style: TextStyle(color: c.mention)),
        const SizedBox(height: 24),
        Text(
          context.l.inAMeeting.toUpperCase(),
          style: TextStyle(color: c.textFaint, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
        ),
        const SizedBox(height: 8),
        Text(context.l.yourCalendarsPrivateLink, style: detail()),
        const SizedBox(height: 8),
        TextField(
          controller: _calendar,
          decoration: InputDecoration(
            labelText: context.l.calendarLink,
            hintText: 'https://…/basic.ics',
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() => _checked = null),
          onSubmitted: (_) => unawaited(_saveCalendar().then((_) => _check())),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(context.l.sayImInAMeeting, style: TextStyle(color: c.text)),
          subtitle: Text(context.l.yourStatusSaysInAMeeting, style: detail()),
          value: _meetingStatus,
          onChanged: (on) {
            setState(() => _meetingStatus = on);
            unawaited(_saveCalendar());
          },
        ),
        Row(
          children: [
            TextButton(
              onPressed: _calendar.text.trim().isEmpty ? null : () => unawaited(_saveCalendar().then((_) => _check())),
              child: Text(context.l.checkNow),
            ),
            if (_checked case final checked?) Expanded(child: Text(checked, style: detail())),
          ],
        ),
      ],
    );
  }
}
