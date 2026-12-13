import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A stretch of the day this device shows no notifications, such as 22:00
/// to 08:00; the badge and unread counts carry on.
@immutable
class QuietHours {
  const QuietHours({
    this.on = false,
    this.start = const TimeOfDay(hour: 22, minute: 0),
    this.end = const TimeOfDay(hour: 8, minute: 0),
  });

  final bool on;
  final TimeOfDay start;
  final TimeOfDay end;

  static const _key = 'quiet_hours';

  /// Whether [at] falls in them, past midnight included.
  bool covers(DateTime at) {
    if (!on) return false;
    int minutes(TimeOfDay t) => t.hour * 60 + t.minute;
    final now = at.hour * 60 + at.minute;
    final (from, to) = (minutes(start), minutes(end));
    return from <= to ? now >= from && now < to : now >= from || now < to;
  }

  QuietHours copyWith({bool? on, TimeOfDay? start, TimeOfDay? end}) =>
      QuietHours(on: on ?? this.on, start: start ?? this.start, end: end ?? this.end);

  /// "on 1320 480": on or off, then start and end in minutes past midnight.
  String _encode() => '${on ? 'on' : 'off'} ${start.hour * 60 + start.minute} ${end.hour * 60 + end.minute}';

  static QuietHours _decode(String? raw) {
    final parts = raw?.split(' ');
    if (parts == null || parts.length != 3) return const QuietHours();
    TimeOfDay? time(String s) => switch (int.tryParse(s)) {
      final m? when m >= 0 && m < 24 * 60 => TimeOfDay(hour: m ~/ 60, minute: m % 60),
      _ => null,
    };
    final (start, end) = (time(parts[1]), time(parts[2]));
    if (start == null || end == null) return const QuietHours();
    return QuietHours(on: parts[0] == 'on', start: start, end: end);
  }

  static Future<QuietHours> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // A background check runs in its own isolate; see what the app saved.
      await prefs.reload();
      return _decode(prefs.getString(_key));
    } catch (e) {
      debugPrint('quiet hours: $e');
      return const QuietHours();
    }
  }

  Future<void> save() async => (await SharedPreferences.getInstance()).setString(_key, _encode());

  @override
  bool operator ==(Object other) => other is QuietHours && other.on == on && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(on, start, end);
}

/// On a phone: notifications found while Miscord is closed stay quiet if
/// the account was active on another device within this many minutes (0
/// for never), as you're at the computer. Kept on this device.
abstract final class QuietWhileActive {
  static const _key = 'notify.quietWhileActive';
  static const choices = [0, 2, 5, 15];

  static Future<int> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // A background check runs in its own isolate; see what the app saved.
      await prefs.reload();
      return prefs.getInt(_key) ?? 0;
    } catch (e) {
      debugPrint('quiet while active: $e');
      return 0;
    }
  }

  static Future<void> save(int minutes) async => (await SharedPreferences.getInstance()).setInt(_key, minutes);

  /// Whether a notification stays quiet, our account having been active
  /// elsewhere [activeAgoMs] ago, with [minutes] chosen.
  static bool quiets(int minutes, int? activeAgoMs) =>
      minutes > 0 && activeAgoMs != null && activeAgoMs <= minutes * 60 * 1000;
}
