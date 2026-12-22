import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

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

  /// Nothing alerts within this long of the last alert, from any
  /// conversation, whatever its cadence: chatter across channels, or a
  /// flood of mentions, pings once, and the rest only update what's shown.
  static const alertGap = Duration(seconds: 3);

  DateTime? _lastAny;

  /// Conversations whose ping [alertGap] held back.
  final _owed = <String>{};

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
    // What the conversation's cadence says, and a ping the gap held back
    // last time, which this one gives instead.
    final wants =
        !talking &&
        (mention ||
            _owed.contains(key) ||
            switch (cadence ?? NotifyCadence.automatic) {
              NotifyCadence.everyMessage => true,
              NotifyCadence.onceUntilLook => !showing,
              NotifyCadence.automatic =>
                times.length < busyCount || (!showing && (last == null || now.difference(last) >= quietGap)),
            });
    final lastAny = _lastAny;
    final alert = wants && (lastAny == null || now.difference(lastAny) >= alertGap);
    if (wants && !alert) _owed.add(key);
    if (alert) {
      _owed.remove(key);
      _lastAlert[key] = now;
      _lastAny = now;
    }
    return alert;
  }
}

/// Holds back a conversation's quiet updates (a message that doesn't alert
/// only changes what its notification says) to one per [gap]: a busy
/// conversation would otherwise post its notification again for every
/// message, which desktops refuse in a rush and phones drop. The last one
/// held goes out when the gap's up, with everything before it.
class UpdatePacer {
  UpdatePacer({DateTime Function()? clock, this.gap = const Duration(seconds: 2)}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;
  final Duration gap;

  final _posted = <String, DateTime>{};
  final _held = <String, Future<void> Function()>{};
  final _timers = <String, Timer>{};

  /// Posts [post] for [key] now, or, if [quiet] and [key] posted within
  /// [gap], when the gap's up, unless a later one takes its place first.
  /// What's held for [key] goes with an alert, which says it all.
  Future<void> post(String key, Future<void> Function() post, {required bool quiet}) async {
    final last = _posted[key];
    final now = _clock();
    if (quiet && last != null && now.difference(last) < gap) {
      _held[key] = post;
      _timers[key] ??= Timer(gap - now.difference(last), () => unawaited(_release(key).catchError(_lost)));
      return;
    }
    _forget(key);
    _posted[key] = now;
    await post();
  }

  Future<void> _release(String key) async {
    _timers.remove(key);
    final post = _held.remove(key);
    if (post == null) return;
    _posted[key] = _clock();
    await post();
  }

  // Nothing waits on a held one: what went wrong is only said.
  static void _lost(Object e) => debugPrint('held notification: $e');

  /// Anything held for [key] doesn't go: its notification was taken down.
  void drop(String key) {
    _forget(key);
    _posted.remove(key);
  }

  void _forget(String key) {
    _timers.remove(key)?.cancel();
    _held.remove(key);
  }

  /// Everything held goes now: a background check is about to end.
  Future<void> flush() async {
    for (final key in [..._held.keys]) {
      _timers.remove(key)?.cancel();
      await _release(key);
    }
  }
}
