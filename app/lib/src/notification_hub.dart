import 'dart:async';

import 'package:flutter/foundation.dart';

import 'notifications.dart';
import 'rust/api/calls.dart' show IncomingCall;
import 'rust/api/client.dart' as rust;
import 'rust/api/types.dart';
import 'session_store.dart';

/// What an account's home screen does with its notifications' answers.
typedef _Answers = ({
  ValueChanged<NotificationTarget> onOpen,
  ValueChanged<NotificationTarget>? onMarkRead,
  void Function(NotificationTarget target, String text)? onReply,
  ValueChanged<RingResponse>? onRing,
});

/// The system's notifications for every account signed in here: one
/// notifier, since the system takes one handler for the app, telling each
/// account's apart. A notification of an account that isn't open opens it
/// when tapped; Mark as read and Reply answer through its own client, as it
/// is.
class NotificationHub {
  NotificationHub({required this.open, required this.clientFor, required this.labelFor});

  /// Opens [account], whose notification was tapped.
  final void Function(String account) open;

  /// [account]'s client, while it's signed in.
  final rust.MiscordClient? Function(String account) clientFor;

  /// What says which account a notification is for, with more than one
  /// signed in; null with one.
  final String? Function(String account) labelFor;

  /// The account on screen.
  String current = Accounts.first;

  Future<SystemNotifier?>? _system;
  final _answers = <String, _Answers>{};

  /// What was tapped, kept for an account's home screen until it's up.
  final _waiting = <String, NotificationTarget>{};
  final _waitingRings = <String, RingResponse>{};

  /// The notification that launched the app, handed out once.
  late final Future<String?> _launch = _ensure().then((system) => system?.launchPayload());
  bool _launchTaken = false;

  Future<SystemNotifier?> _ensure() => _system ??= SystemNotifier.createForAccounts(
    onOpen: answerOpen,
    onMarkRead: answerMarkRead,
    onReply: answerReply,
    onRing: answerRing,
  );

  /// Which account the notification that launched the app was for, so it
  /// opens first.
  Future<String?> launchAccount() async {
    final payload = await _launch;
    return payload == null ? null : payloadAccount(payload);
  }

  /// The notifier for [account]'s home screen, in place of
  /// [SystemNotifier.create].
  Future<Notifier?> Function({
    required ValueChanged<NotificationTarget> onOpen,
    ValueChanged<NotificationTarget>? onMarkRead,
    void Function(NotificationTarget target, String text)? onReply,
    ValueChanged<RingResponse>? onRing,
  })
  homeNotifier(String account) => ({required onOpen, onMarkRead, onReply, onRing}) async {
    _answers[account] = (onOpen: onOpen, onMarkRead: onMarkRead, onReply: onReply, onRing: onRing);
    final system = await _ensure();
    return system == null ? null : AccountNotifier._(this, system, account);
  };

  /// The notifier for an account in the background, with no home screen.
  Future<AccountNotifier?> backgroundNotifier(String account) async {
    final system = await _ensure();
    return system == null ? null : AccountNotifier._(this, system, account);
  }

  /// [account]'s home screen is gone; answers wait for the next.
  void closed(String account) => _answers.remove(account);

  /// What was tapped for [account] while it wasn't open, for its home
  /// screen: see [AccountNotifier.launchTarget].
  @visibleForTesting
  NotificationTarget? takeWaiting(String account) => _waiting.remove(account);

  /// Opens [target] in [account]: at once if it's on screen, else once
  /// it's switched to and its home screen is up.
  void openIn(String account, NotificationTarget target) => answerOpen(target, account);

  /// A notification of [account]'s was tapped.
  @visibleForTesting
  void answerOpen(NotificationTarget target, String account) {
    final answers = _answers[account];
    if (account == current && answers != null) {
      answers.onOpen(target);
      return;
    }
    _waiting[account] = target;
    open(account);
  }

  /// Its Mark as read was pressed.
  @visibleForTesting
  void answerMarkRead(NotificationTarget target, String account) {
    _answered(target, account);
    if (_answers[account]?.onMarkRead case final onMarkRead? when account == current) {
      onMarkRead(target);
      return;
    }
    _answer(account, target, markReadAction, null);
  }

  /// Its Reply was sent.
  @visibleForTesting
  void answerReply(NotificationTarget target, String account, String text) {
    _answered(target, account);
    if (_answers[account]?.onReply case final onReply? when account == current) {
      onReply(target, text);
      return;
    }
    _answer(account, target, replyAction, text);
  }

  /// Replied to or read from its notification: the notification goes, and
  /// with it the messages it stacked, which the next one would show again.
  void _answered(NotificationTarget target, String account) {
    unawaited(_ensure().then((system) => system?.clearFor(target.room, account)).catchError((Object _) {}));
  }

  void _answer(String account, NotificationTarget target, String action, String? text) {
    final client = clientFor(account);
    if (client == null) return;
    unawaited(
      answerNotification(client, target, action, text).catchError((Object e) => debugPrint('notification: $e')),
    );
  }

  /// Something was done with a ring of [account]'s.
  @visibleForTesting
  void answerRing(RingResponse ring, String account) {
    if (_answers[account]?.onRing case final onRing? when account == current) {
      onRing(ring);
      return;
    }
    if (ring.action == RingAction.decline) {
      final client = clientFor(account);
      if (client != null && ring.call.eventId != null) {
        unawaited(
          client
              .declineRing(roomId: ring.call.roomId, eventId: ring.call.eventId!)
              .catchError((Object e) => debugPrint('decline: $e')),
        );
      }
      return;
    }
    _waitingRings[account] = ring;
    open(account);
  }
}

/// One account's notifications, through the [NotificationHub].
class AccountNotifier implements Notifier {
  AccountNotifier._(this._hub, this._system, this.account);

  final NotificationHub _hub;
  final SystemNotifier _system;
  final String account;

  @override
  Future<void> show(MessageNotification n, RoomPlace place, {Uint8List? avatar, Uint8List? picture}) =>
      _system.showFor(n, place, avatar: avatar, picture: picture, account: account, label: _hub.labelFor(account));

  /// Rings for [call], as [SystemNotifier.ring] does.
  @override
  Future<void> ring(IncomingCall call, String callerName, {String? place, bool quiet = false}) =>
      _system.ring(call, callerName, place: place, account: account, label: _hub.labelFor(account), quiet: quiet);

  @override
  Future<NotificationTarget?> launchTarget() async {
    if (_hub._waiting.remove(account) case final target?) return target;
    if (_hub._launchTaken) return null;
    final payload = await _hub._launch;
    if (payload == null || payloadAccount(payload) != account) {
      if (payload != null) debugPrint('notifications: launched for another account');
      return null;
    }
    final target = decodeTarget(payload);
    if (target != null) _hub._launchTaken = true;
    return target;
  }

  @override
  Future<RingResponse?> launchRing() async {
    if (_hub._waitingRings.remove(account) case final ring?) return ring;
    if (_hub._launchTaken) return null;
    final payload = await _hub._launch;
    if (payload == null || payloadAccount(payload) != account) return null;
    final ring = await _system.launchRing();
    if (ring != null) _hub._launchTaken = true;
    return ring;
  }

  @override
  Future<List<String>> showing() => _system.showingFor(account);

  @override
  Future<void> clear(String roomId) => _system.clearFor(roomId, account);

  @override
  Future<void> catchingUp(rust.CatchingUp c) =>
      _system.catchingUpFor(c, account: account, label: _hub.labelFor(account));

  @override
  Future<List<IncomingCall>> ringing() => _system.ringingFor(account);

  @override
  Future<void> stopRinging(String roomId) => _system.stopRingingFor(roomId, account);

  @override
  Future<bool> scheduleReminders(List<ScheduledReminder> reminders) =>
      _system.scheduleRemindersFor(reminders, account: account, label: _hub.labelFor(account));
}
