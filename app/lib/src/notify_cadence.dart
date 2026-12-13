import 'dart:math' as math;

import 'rust/api/types.dart';

/// Whether each message alerts (sound, a popup) or only updates its
/// conversation's notification, as the conversation's cadence says. One per
/// notifier: it remembers, per conversation, when it last alerted and how
/// busy it's been.
class CadenceGate {
  CadenceGate({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  /// This many messages within [busyWindow] make a conversation busy.
  static const busyCount = 4;
  static const busyWindow = Duration(minutes: 3);

  /// A busy conversation alerts at most this often.
  static const quietGap = Duration(minutes: 2);

  final _lastAlert = <String, DateTime>{};
  final _times = <String, List<DateTime>>{};

  /// Whether [key] has been seen by this gate yet.
  bool knows(String key) => _times.containsKey(key);

  /// What another run of the app remembered of [key]: a background check
  /// starts afresh each time.
  void recall(String key, String? saved) {
    if (knows(key) || saved == null) return;
    final parts = saved.split(';');
    if (parts.length != 2) return;
    DateTime? at(String ms) => int.tryParse(ms) == null ? null : DateTime.fromMillisecondsSinceEpoch(int.parse(ms));
    _times[key] = [for (final t in parts[0].split(',')) ?at(t)];
    if (at(parts[1]) case final last?) _lastAlert[key] = last;
  }

  /// [key]'s state, for [recall] to take back.
  String? remember(String key) {
    final times = _times[key];
    if (times == null) return null;
    final ms = [for (final t in times.skip(math.max(0, times.length - busyCount))) t.millisecondsSinceEpoch];
    return '${ms.join(',')};${_lastAlert[key]?.millisecondsSinceEpoch ?? ''}';
  }

  /// Whether a message in conversation [key] alerts. [showing]: its
  /// notification is still up, unread; [mention]: it mentions us, which
  /// gets through; [talking]: we posted there just before, so we're in the
  /// conversation and nothing there pops up, a reply to us included.
  bool alerts(
    String key,
    NotifyCadence? cadence, {
    required bool showing,
    required bool mention,
    bool talking = false,
  }) {
    final now = _clock();
    final times = (_times[key] ??= [])
      ..add(now)
      ..removeWhere((t) => now.difference(t) > busyWindow);
    final last = _lastAlert[key];
    final alert =
        !talking &&
        (mention ||
            switch (cadence ?? NotifyCadence.automatic) {
              NotifyCadence.everyMessage => true,
              NotifyCadence.onceUntilLook => !showing,
              NotifyCadence.automatic =>
                times.length < busyCount || (!showing && (last == null || now.difference(last) >= quietGap)),
            });
    if (alert) _lastAlert[key] = now;
    return alert;
  }
}
