import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'badge.dart';
import 'clock.dart';
import 'notification_hub.dart';
import 'notifications.dart';
import 'rust/api/calls.dart' show IncomingCall;
import 'rust/api/client.dart' as rust;
import 'rust/api/types.dart';

/// What's waiting in an account that isn't open, for its badge.
@immutable
class Waiting {
  const Waiting({this.mentions = 0, this.unread = false});

  /// Mentions, DM messages and invites, as the app's badge counts them.
  final int mentions;

  /// Anything unread at all.
  final bool unread;

  static const none = Waiting();

  @override
  bool operator ==(Object other) => other is Waiting && other.mentions == mentions && other.unread == unread;

  @override
  int get hashCode => Object.hash(mentions, unread);
}

/// An account signed in here but not open, while the app is: it keeps
/// syncing, its messages and calls notify (each saying whose they are),
/// and what's waiting in it shows on the switcher.
class BackgroundAccount {
  BackgroundAccount({required this.account, required this.client, required this.hub, required this.onWaiting});

  final String account;
  final rust.MiscordClient client;
  final NotificationHub hub;

  /// What's waiting changed.
  final ValueChanged<Waiting> onWaiting;

  final _subs = <StreamSubscription<Object?>>[];
  AccountNotifier? _notifier;
  ServerList? _list;
  final _notified = ShownNotifications();
  final _ringing = <String>{};
  Waiting _waiting = Waiting.none;
  bool _stopped = false;

  Waiting get waiting => _waiting;

  /// Its servers, rooms and DMs, once synced.
  ServerList? get list => _list;

  Future<void> start() async {
    _subs
      ..add(client.startSync().listen((_) {}, onError: (Object e) => debugPrint('background sync: $e')))
      ..add(client.watchServers().listen(_servers, onError: (Object e) => debugPrint('background servers: $e')));
    final notifier = await hub.backgroundNotifier(account);
    if (_stopped || notifier == null) return;
    _notifier = notifier;
    (await notifier.showing()).forEach(_notified.shown);
    _subs
      ..add(client.watchNotifications().listen(_notify, onError: (Object e) => debugPrint('background: $e')))
      ..add(client.watchRings().listen(_rings, onError: (Object e) => debugPrint('background rings: $e')));
  }

  /// It's opening, so its home screen takes over; sync carries on.
  void stop() {
    _stopped = true;
    for (final sub in _subs) {
      sub.cancel();
    }
    _subs.clear();
  }

  void _servers(ServerList list) {
    _list = list;
    final waiting = waitingIn(list);
    if (waiting != _waiting) {
      _waiting = waiting;
      onWaiting(waiting);
    }
    final notifier = _notifier;
    if (notifier == null || _notified.isEmpty) return;
    for (final room in _notified.read(roomsStillUnread(list))) {
      notifier.clear(room);
    }
  }

  Future<void> _notify(MessageNotification n) async {
    final notifier = _notifier;
    if (notifier == null) return;
    Uint8List? avatar;
    // Through its own server, as the open account's would be.
    if (n.senderAvatar case final mxc?
        when defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.linux) {
      try {
        avatar = await client.thumbnail(mxc: mxc, size: 96, animated: false);
      } catch (_) {}
    }
    _notified.shown(n.roomId);
    await notifier.show(n, placeIn(_list, n.roomId), avatar: avatar);
  }

  Future<void> _rings(List<IncomingCall> rings) async {
    final notifier = _notifier;
    if (notifier == null) return;
    final now = {for (final call in rings) call.roomId};
    for (final room in _ringing.difference(now)) {
      unawaited(notifier.stopRinging(room));
    }
    for (final call in rings) {
      if (!_ringing.add(call.roomId)) continue;
      final name = await _callerName(call.caller);
      final place = placeIn(_list, call.roomId);
      if (Platform.isAndroid) {
        await notifier.ring(call, name, place: place.channel);
      } else {
        // Desktops have no ringing notification; a plain one says who.
        await notifier.show(
          MessageNotification(
            roomId: call.roomId,
            senderId: call.caller,
            senderName: name,
            isDirect: place.channel == null,
            body: 'Incoming call',
            highlight: true,
            invite: false,
            timestamp: BigInt.from(clock().millisecondsSinceEpoch),
          ),
          place,
        );
      }
    }
    _ringing.retainAll(now);
  }

  Future<String> _callerName(String userId) async {
    try {
      return (await client.userCard(userId: userId)).displayName ?? userId;
    } catch (_) {
      return userId;
    }
  }
}

/// What's waiting in [list]: its badge count, and whether anything's unread.
Waiting waitingIn(ServerList list) => Waiting(
  mentions: badgeCount(list),
  unread:
      list.servers.any((s) => s.unread.hasUnread || s.unread.notifications > BigInt.zero) ||
      list.directMessages.any((r) => r.unread.hasUnread || r.unread.notifications > BigInt.zero) ||
      list.orphans.any((r) => r.unread.hasUnread || r.unread.notifications > BigInt.zero) ||
      list.invites.isNotEmpty,
);
