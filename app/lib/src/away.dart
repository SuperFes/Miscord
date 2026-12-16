import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n.dart';
import 'rust/api/away.dart';
import 'rust/api/client.dart';
import 'rust/api/types.dart' show ProfileEdit, UserStatus;

/// Our status says we're in a meeting while our calendar does, as Teams'
/// and Slack's do: "In a meeting" until it ends, put back when it's over or
/// called off. A status of our own choosing is left alone. The calendar's
/// link is kept on this device only (it's a key to the calendar).
class MeetingStatus {
  MeetingStatus(
    MiscordClient client, {
    Future<CalendarBusy?> Function(String url)? busy,
    Future<UserStatus?> Function()? status,
    Future<void> Function(UserStatus? status)? setStatus,
  }) : _busy = busy ?? ((url) => calendarBusy(url: url)),
       _status = status ?? (() async => (await client.userCard(userId: client.userId() ?? '')).status),
       _setStatus = setStatus ?? ((s) => client.editProfile(edit: ProfileEdit.status(s)));

  final Future<CalendarBusy?> Function(String url) _busy;
  final Future<UserStatus?> Function() _status;
  final Future<void> Function(UserStatus? status) _setStatus;
  Timer? _timer;

  static const urlKey = 'calendar.url';
  static const onKey = 'calendar.meeting_status';

  /// When the status we set ends, so we know it's ours.
  static const _setKey = 'calendar.status_until';

  static const emoji = '📅';

  void start() {
    unawaited(check());
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => unawaited(check()));
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  /// Looks at the calendar and sets or clears the status to suit.
  Future<void> check() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final url = prefs.getString(urlKey) ?? '';
      final on = prefs.getBool(onKey) ?? false;
      final ours = prefs.getInt(_setKey);
      if (url.isEmpty || !on) {
        if (ours != null) await _clear(prefs, ours);
        return;
      }
      final busy = await _busy(url);
      final status = await _status();
      final isOurs = status != null && status.emoji == emoji && status.expiresTs?.toInt() == ours;
      if (busy != null) {
        final until = busy.untilMs.toInt();
        if ((status == null || isOurs) && ours != until) {
          await _setStatus(UserStatus(emoji: emoji, text: words.inAMeeting, expiresTs: busy.untilMs));
          await prefs.setInt(_setKey, until);
        }
      } else if (ours != null) {
        // Over early, or called off.
        if (isOurs) await _setStatus(null);
        await prefs.remove(_setKey);
      }
    } catch (e) {
      debugPrint('meeting status: $e');
    }
  }

  Future<void> _clear(SharedPreferences prefs, int ours) async {
    final status = await _status();
    if (status != null && status.emoji == emoji && status.expiresTs?.toInt() == ours) {
      await _setStatus(null);
    }
    await prefs.remove(_setKey);
  }
}
