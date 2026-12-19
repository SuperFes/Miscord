import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/gestures.dart' show GestureBinding;
import 'package:flutter/services.dart' show HardwareKeyboard, KeyEvent;
import 'package:material_ui/material_ui.dart';

import 'clock.dart';
import 'rust/api/client.dart';
import 'rust/api/types.dart';
import 'theme.dart';
import 'widgets/avatar.dart';
import 'l10n.dart';

/// Who's online, for the widgets that show it, and our own status.
///
/// Screens say whose presence they show with [follow]; the core asks the
/// homeserver about those people every so often. Many homeservers turn
/// presence off and report everyone offline, so nothing is shown until
/// someone, us included, turns up online ([works]).
class PresenceStore extends ChangeNotifier {
  PresenceStore(this.client) : _me = client.userId() ?? '' {
    _sub = client.watchPresence().listen((batch) {
      for (final p in batch) {
        _heard[p.userId] = p;
      }
      notifyListeners();
    });
    _loadStatus();
  }

  final MiscordClient client;
  final String _me;
  late final StreamSubscription<List<UserPresence>> _sub;
  final _heard = <String, UserPresence>{};
  final _following = <Object, List<String>>{};
  Timer? _trackSoon;

  PresenceStatus _status = PresenceStatus.online;
  PresenceStatus get status => _status;

  /// When paused notifications come back; null when they aren't paused.
  DateTime? get pausedUntil => _pausedUntil;
  DateTime? _pausedUntil;
  Timer? _pauseEnds;

  /// Nothing should pop up: Do Not Disturb, or notifications paused.
  bool get quiet => _status == PresenceStatus.busy || _pausedUntil != null;

  /// Reads our status and pause again, as another device may have changed
  /// them: when the app comes back into sight, say.
  Future<void> reload() => _loadStatus();

  Future<void> _loadStatus() async {
    try {
      final (status, paused) = await (client.presenceStatus(), client.notificationsPausedUntil()).wait;
      if (_disposed) return;
      final until = paused == null ? null : DateTime.fromMillisecondsSinceEpoch(paused.toInt());
      if (status == _status && until == _pausedUntil) return;
      _status = status;
      _setPaused(until);
      notifyListeners();
    } catch (e) {
      debugPrint('presence status: $e');
    }
  }

  void _setPaused(DateTime? until) {
    _pauseEnds?.cancel();
    _pauseEnds = null;
    if (until != null && !until.isAfter(clock())) until = null;
    _pausedUntil = until;
    if (until == null) return;
    // Back on its own once it's over, on every device; nothing's written.
    _pauseEnds = Timer(until.difference(clock()), () {
      _pausedUntil = null;
      if (!_disposed) notifyListeners();
    });
  }

  /// Pauses notifications on every device until [until], or brings them
  /// back with null.
  Future<void> pause(DateTime? until) async {
    final before = _pausedUntil;
    _setPaused(until);
    notifyListeners();
    try {
      await client.pauseNotifications(until: until == null ? null : BigInt.from(until.millisecondsSinceEpoch));
    } catch (e) {
      debugPrint('pause notifications: $e');
      _setPaused(before);
      if (!_disposed) notifyListeners();
      rethrow;
    }
  }

  /// Chooses our status, for every device.
  Future<void> setStatus(PresenceStatus status) async {
    final before = _status;
    _status = status;
    notifyListeners();
    try {
      await client.setPresenceStatus(status: status);
    } catch (e) {
      debugPrint('set presence: $e');
      _status = before;
      if (!_disposed) notifyListeners();
    }
  }

  /// The server keeps presence: someone has shown up as more than offline.
  bool get works => _heard.values.any((p) => p.activity != Activity.offline);

  /// The server doesn't keep presence: we said we're here, it heard us
  /// back as offline, and nobody else shows up either. Others see us
  /// offline whatever we choose, so the status menu says so.
  bool get unshared => _status != PresenceStatus.invisible && !works && _heard[_me]?.activity == Activity.offline;

  /// What [userId]'s presence says, when it's known and worth showing.
  UserPresence? of(String userId) => works ? _heard[userId] : null;

  /// Shows [userIds]' presence, under [key] (one per screen or list),
  /// replacing what [key] showed before.
  void follow(Object key, List<String> userIds) {
    final before = _following[key];
    if (before != null && listEquals(before, userIds)) return;
    _following[key] = userIds;
    _track();
  }

  void unfollow(Object key) {
    if (_following.remove(key) != null) _track();
  }

  // Lists open and close together; tell the core once they've settled.
  void _track() {
    _trackSoon?.cancel();
    _trackSoon = Timer(const Duration(milliseconds: 300), () {
      final ids = <String>{for (final ids in _following.values) ...ids};
      client.trackPresence(userIds: ids.toList()).catchError((Object e) => debugPrint('track presence: $e'));
    });
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    _trackSoon?.cancel();
    _pauseEnds?.cancel();
    _sub.cancel();
    super.dispose();
  }
}

/// Notices when nobody has touched the mouse, keyboard or screen for
/// [after], calling [onChange] with `true`, and with `false` at the next
/// touch; Discord's idle.
class InputIdle {
  InputIdle({required this.onChange, this.after = const Duration(minutes: 10)}) {
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    HardwareKeyboard.instance.addHandler(_onKey);
    _ticks = Timer.periodic(_tick, (_) {
      if (_touched) {
        _touched = false;
        _quiet = Duration.zero;
      } else if (!idle && (_quiet += _tick) >= after) {
        idle = true;
        onChange(true);
      }
    });
  }

  final ValueChanged<bool> onChange;
  final Duration after;

  // Counted in ticks, not by the clock, so a mouse move costs only a flag.
  static const _tick = Duration(seconds: 30);
  late final Timer _ticks;
  var _touched = false;
  var _quiet = Duration.zero;

  /// Nobody has touched anything for [after].
  bool idle = false;

  void _onPointer(PointerEvent event) => _touch();

  bool _onKey(KeyEvent event) {
    _touch();
    return false;
  }

  void _touch() {
    _touched = true;
    if (!idle) return;
    idle = false;
    _quiet = Duration.zero;
    onChange(false);
  }

  void dispose() {
    _ticks.cancel();
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    HardwareKeyboard.instance.removeHandler(_onKey);
  }
}

/// Hands a [PresenceStore] down to the widgets that show presence.
class PresenceScope extends InheritedNotifier<PresenceStore> {
  const PresenceScope({super.key, required PresenceStore store, required super.child}) : super(notifier: store);

  /// The store, rebuilding the caller as presence changes; null outside one.
  static PresenceStore? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PresenceScope>()?.notifier;

  /// The store, without rebuilding the caller when presence changes.
  static PresenceStore? read(BuildContext context) => context.getInheritedWidgetOfExactType<PresenceScope>()?.notifier;
}

/// How long notifications can be paused for, from [now]: a while, or
/// until tomorrow morning.
List<({String label, DateTime at})> pauseChoices(DateTime now) => [
  (label: '30 minutes', at: now.add(const Duration(minutes: 30))),
  (label: '1 hour', at: now.add(const Duration(hours: 1))),
  (label: '8 hours', at: now.add(const Duration(hours: 8))),
  (label: words.untilTomorrow, at: DateTime(now.year, now.month, now.day + 1, 8)),
];

/// The dot colour for [activity].
Color activityColor(MiscordColors c, Activity activity) => switch (activity) {
  Activity.online => c.online,
  Activity.idle => c.warning,
  Activity.busy => c.mention,
  Activity.offline => c.textFaint,
};

/// The dot colour for our own [status].
Color statusColor(MiscordColors c, PresenceStatus status) => switch (status) {
  PresenceStatus.online => c.online,
  PresenceStatus.idle => c.warning,
  PresenceStatus.busy => c.mention,
  PresenceStatus.invisible => c.textFaint,
};

String statusLabel(PresenceStatus status) => switch (status) {
  PresenceStatus.online => 'Online',
  PresenceStatus.idle => 'Idle',
  PresenceStatus.busy => words.doNotDisturb,
  PresenceStatus.invisible => 'Invisible',
};

/// "Online", "Idle", "Do Not Disturb", or "Last seen 3 hours ago".
String activityLabel(UserPresence p) => switch (p.activity) {
  Activity.online => 'Online',
  Activity.idle => 'Idle',
  Activity.busy => words.doNotDisturb,
  Activity.offline => switch (p.lastActiveTs) {
    final ts? => words.lastSeen(_ago(DateTime.fromMillisecondsSinceEpoch(ts.toInt()))),
    null => words.offline,
  },
};

String _ago(DateTime then) {
  final d = clock().difference(then);
  if (d.inMinutes < 1) return words.lastSeenJustNow;
  if (d.inHours < 1) return words.nMinutesAgo(d.inMinutes);
  if (d.inDays < 1) return words.nHoursAgo(d.inHours);
  if (d.inDays < 30) return words.nDaysAgo(d.inDays);
  if (d.inDays < 365) return words.nMonthsAgo(d.inDays ~/ 30);
  return words.nYearsAgo(d.inDays ~/ 365);
}

/// Discord's member list: role groups hold who's online, and everyone
/// offline goes in one group at the end. Someone not heard of yet stays
/// in their role.
List<MemberGroup> splitByPresence(List<MemberGroup> groups, PresenceStore presence) {
  if (!presence.works) return groups;
  bool offline(Member m) => presence.of(m.userId)?.activity == Activity.offline;
  final away = [for (final g in groups) ...g.members.where(offline)];
  return [
    for (final g in groups)
      if (g.members.where((m) => !offline(m)).toList() case final online when online.isNotEmpty)
        MemberGroup(name: g.name, color: g.color, members: online),
    if (away.isNotEmpty) MemberGroup(name: 'Offline', members: away),
  ];
}

/// A user's [Avatar] with their presence dot, when it's known.
/// [userId]'s status dot for an avatar of [size], as [PresenceAvatar]
/// draws it; null while their presence is unknown or hidden.
PresenceDot? presenceDotFor(BuildContext context, String userId, double size) {
  final p = PresenceScope.maybeOf(context)?.of(userId);
  if (p == null) return null;
  return PresenceDot(
    size: size,
    color: activityColor(context.colors, p.activity),
    hollow: p.activity == Activity.offline,
  );
}

class PresenceAvatar extends StatelessWidget {
  const PresenceAvatar({super.key, required this.userId, required this.name, this.mxc, this.size = 40});

  final String userId;
  final String name;
  final String? mxc;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = PresenceScope.maybeOf(context)?.of(userId);
    return Avatar(
      userId: userId,
      name: name,
      mxc: mxc,
      size: size,
      presence: p == null ? null : activityColor(context.colors, p.activity),
      presenceHollow: p?.activity == Activity.offline,
    );
  }
}
