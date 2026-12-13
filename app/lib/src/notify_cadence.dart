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

  /// Whether a message in conversation [key] alerts. [showing]: its
  /// notification is still up, unread; [mention]: it mentions us, which
  /// always gets through.
  bool alerts(String key, NotifyCadence? cadence, {required bool showing, required bool mention}) {
    final now = _clock();
    final times = (_times[key] ??= [])
      ..add(now)
      ..removeWhere((t) => now.difference(t) > busyWindow);
    final last = _lastAlert[key];
    final alert =
        mention ||
        switch (cadence ?? NotifyCadence.automatic) {
          NotifyCadence.everyMessage => true,
          NotifyCadence.onceUntilLook => !showing,
          NotifyCadence.automatic =>
            times.length < busyCount || (!showing && (last == null || now.difference(last) >= quietGap)),
        };
    if (alert) _lastAlert[key] = now;
    return alert;
  }
}
