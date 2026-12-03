import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:material_ui/material_ui.dart' show WidgetsFlutterBinding;

import 'clock.dart';
import 'dirs.dart';
import 'quiet_hours.dart';
import 'rust/api/calls.dart' show IncomingCall;
import 'rust/api/client.dart' as rust;
import 'rust/api/timeline_types.dart' show Draft, TimelineKind;
import 'rust/api/types.dart';
import 'rust/frb_generated.dart' show RustLib;
import 'session_store.dart';

/// Where a room sits, for a notification's title.
typedef RoomPlace = ({String? channel, String? server});

/// The title and body Discord would show: "Mira (#general, Nerd Haven)"
/// over the message, just the sender for a DM. [conversation] is the
/// "#general, Nerd Haven" part, null for DMs.
({String title, String body, String? conversation}) notificationText(MessageNotification n, RoomPlace place) {
  final room = place.channel ?? n.roomName;
  // A background check has no server list; the message says where it is.
  final server = place.server ?? n.serverName;
  if (n.invite) {
    return (title: room ?? 'Invite', body: '${n.senderName} invited you to join', conversation: null);
  }
  if (n.isDirect) return (title: n.senderName, body: n.body, conversation: null);
  final where = [if (room != null) server == null ? room : '#$room', ?server].join(', ');
  if (where.isEmpty) return (title: n.senderName, body: n.body, conversation: null);
  return (title: '${n.senderName} ($where)', body: n.body, conversation: where);
}

/// What a tapped notification opens: its room, and the message and thread
/// it was about.
typedef NotificationTarget = ({String room, String? event, String? thread});

/// A notification's payload: room, message and thread, a line each.
String encodeTarget(MessageNotification n) => [n.roomId, n.eventId ?? '', n.threadRoot ?? ''].join('\n');

/// The target in a payload; older ones are just the room.
NotificationTarget? decodeTarget(String? payload) {
  if (payload == null || payload.isEmpty || payload.startsWith(_ringPayload)) return null;
  final parts = payload.split('\n');
  String? part(int i) => i < parts.length && parts[i].isNotEmpty ? parts[i] : null;
  return (room: parts.first, event: part(1), thread: part(2));
}

/// Stable per-room ID, so a room's newest message replaces its last one.
int notificationId(String roomId) => roomId.hashCode & 0x7fffffff;

/// A ring's notification, apart from its room's messages.
int ringNotificationId(String roomId) => notificationId('ring $roomId');

/// What was done with a ringing call's notification: tapped (or shown full
/// screen), or Accept or Decline pressed.
enum RingAction { open, answer, decline }

typedef RingResponse = ({IncomingCall call, RingAction action});

/// Room IDs start with `!`, so this can't be mistaken for one.
const _ringPayload = 'ring\n';

/// A ring's payload: room, ring event, caller and when it stops, a line each.
String encodeRing(IncomingCall call) =>
    '$_ringPayload${[call.roomId, call.eventId ?? '', call.caller, call.untilMs].join('\n')}';

IncomingCall? decodeRing(String? payload) {
  if (payload == null || !payload.startsWith(_ringPayload)) return null;
  final parts = payload.substring(_ringPayload.length).split('\n');
  if (parts.length < 4) return null;
  final until = int.tryParse(parts[3]);
  if (until == null) return null;
  return IncomingCall(roomId: parts[0], eventId: parts[1].isEmpty ? null : parts[1], caller: parts[2], untilMs: until);
}

RingAction ringAction(String? actionId) => switch (actionId) {
  answerCallAction => RingAction.answer,
  declineCallAction => RingAction.decline,
  _ => RingAction.open,
};

/// Shows notifications through the platform.
abstract interface class Notifier {
  Future<void> show(MessageNotification n, RoomPlace place, {Uint8List? avatar});

  /// What the notification that launched the app was about, if one did.
  Future<NotificationTarget?> launchTarget();

  /// Rooms with a notification showing, including ones a background check
  /// put up before the app opened.
  Future<List<String>> showing();

  /// Removes a room's notification, once it's been read.
  Future<void> clear(String roomId);

  /// The calls whose ring is showing, put up while Miscord was closed.
  Future<List<IncomingCall>> ringing();

  /// What was done with the ring's notification that launched the app.
  Future<RingResponse?> launchRing();

  /// Takes down [roomId]'s ring.
  Future<void> stopRinging(String roomId);
}

/// The system's notifications: the desktop's notification server on Linux,
/// notification channels on Android, Notification Center on macOS.
class SystemNotifier implements Notifier {
  SystemNotifier._(this._plugin);

  final FlutterLocalNotificationsPlugin _plugin;

  /// Recent messages per room, for Android's conversation style.
  final _recent = <String, List<Message>>{};
  static const _keep = 6;

  /// Null where notifications aren't set up (web, tests) or the system
  /// refused. [onOpen] gets what a tapped notification was about, or one
  /// whose Reply was pressed; [onMarkRead] one whose Mark as read was.
  /// Background tasks pass [askPermission] false: there's no screen to ask
  /// on.
  static Future<SystemNotifier?> create({
    required ValueChanged<NotificationTarget> onOpen,
    ValueChanged<NotificationTarget>? onMarkRead,
    void Function(NotificationTarget target, String text)? onReply,
    ValueChanged<RingResponse>? onRing,
    bool askPermission = true,
  }) async {
    if (kIsWeb || !(Platform.isLinux || Platform.isAndroid || Platform.isMacOS || Platform.isWindows)) return null;
    final plugin = FlutterLocalNotificationsPlugin();
    try {
      final ok = await plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_notification'),
          linux: LinuxInitializationSettings(defaultActionName: 'Open'),
          macOS: DarwinInitializationSettings(),
          windows: WindowsInitializationSettings(
            appName: 'Miscord',
            appUserModelId: 'Miscord.Miscord',
            guid: 'c5a917cc-9f31-4309-b874-d5c6dd7ddada',
          ),
        ),
        onDidReceiveNotificationResponse: (response) {
          if (decodeRing(response.payload) case final call?) {
            onRing?.call((call: call, action: ringAction(response.actionId)));
            return;
          }
          final target = decodeTarget(response.payload);
          if (target == null) return;
          // Android's Reply carries the text typed in the notification.
          final text = response.input?.trim() ?? '';
          if (response.actionId == markReadAction && onMarkRead != null) {
            onMarkRead(target);
          } else if (response.actionId == replyAction && text.isNotEmpty && onReply != null) {
            onReply(target, text);
          } else {
            onOpen(target);
          }
        },
        // With the app closed, Android wakes it in the background for these.
        onDidReceiveBackgroundNotificationResponse: answerInBackground,
      );
      if (ok == false) return null;
      // Android 13+ asks the user; earlier versions allow it by default.
      if (askPermission) {
        await plugin
            .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
            ?.requestNotificationsPermission();
      }
    } catch (e) {
      debugPrint('notifications unavailable: $e');
      return null;
    }
    return SystemNotifier._(plugin);
  }

  @override
  Future<void> show(MessageNotification n, RoomPlace place, {Uint8List? avatar}) async {
    if ((await QuietHours.load()).covers(clock())) return;
    final (:title, :body, :conversation) = notificationText(n, place);
    final sender = Person(
      key: n.senderId,
      name: n.senderName,
      icon: avatar == null ? null : ByteArrayAndroidIcon(avatar),
    );
    final recent = _recent.putIfAbsent(n.roomId, () => [])
      ..add(Message(body, DateTime.fromMillisecondsSinceEpoch(n.timestamp.toInt()), sender));
    if (recent.length > _keep) recent.removeRange(0, recent.length - _keep);

    final channel = n.invite
        ? _invites
        : n.isDirect
        ? _direct
        : n.highlight
        ? _mentions
        : _messages;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channel.id,
        channel.name,
        channelDescription: channel.description,
        importance: channel.importance,
        priority: channel.importance == Importance.high ? Priority.high : Priority.defaultPriority,
        category: AndroidNotificationCategory.message,
        groupKey: 'app.miscord.messages',
        when: n.timestamp.toInt(),
        actions: n.invite
            ? null
            : const [
                AndroidNotificationAction(
                  replyAction,
                  'Reply',
                  inputs: [AndroidNotificationActionInput(label: 'Message')],
                  semanticAction: SemanticAction.reply,
                ),
                AndroidNotificationAction(markReadAction, 'Mark as read', semanticAction: SemanticAction.markAsRead),
              ],
        styleInformation: n.invite
            ? null
            : MessagingStyleInformation(
                const Person(name: 'You'),
                conversationTitle: conversation,
                groupConversation: conversation != null,
                messages: List.of(recent),
              ),
      ),
      linux: LinuxNotificationDetails(
        category: LinuxNotificationCategory.imReceived,
        icon: avatar == null ? null : await linuxIcon(avatar),
        actions: n.invite
            ? const []
            : const [
                LinuxNotificationAction(key: replyAction, label: 'Reply'),
                LinuxNotificationAction(key: markReadAction, label: 'Mark as read'),
              ],
      ),
    );
    await _plugin.show(
      id: notificationId(n.roomId),
      title: title,
      body: body,
      notificationDetails: details,
      payload: encodeTarget(n),
    );
  }

  /// Rings for [call] from [callerName], while Miscord is closed: the
  /// phone's ringtone over and over, full screen over the lock screen where
  /// Android lets us, with Accept and Decline, until the ring's over.
  /// Android only; quiet hours keep it quiet, as they do messages.
  Future<void> ring(IncomingCall call, String callerName, {String? place}) async {
    if (!Platform.isAndroid || (await QuietHours.load()).covers(clock())) return;
    final left = call.untilMs - clock().millisecondsSinceEpoch;
    if (left <= 0) return;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _calls.id,
        _calls.name,
        channelDescription: _calls.description,
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.call,
        // The phone's ringtone, at its volume, ringing until answered.
        sound: const UriAndroidNotificationSound('content://settings/system/ringtone'),
        audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
        additionalFlags: Int32List.fromList([_insistent]),
        fullScreenIntent: true,
        ongoing: true,
        autoCancel: false,
        timeoutAfter: left,
        actions: const [
          AndroidNotificationAction(declineCallAction, 'Decline', cancelNotification: true),
          AndroidNotificationAction(answerCallAction, 'Accept', showsUserInterface: true, cancelNotification: true),
        ],
      ),
    );
    await _plugin.show(
      id: ringNotificationId(call.roomId),
      title: callerName,
      body: place == null || place == callerName ? 'Incoming call' : 'Incoming call in $place',
      notificationDetails: details,
      payload: encodeRing(call),
    );
  }

  @override
  Future<List<IncomingCall>> ringing() async {
    try {
      final active = await _plugin.getActiveNotifications();
      return [for (final n in active) ?decodeRing(n.payload)];
    } catch (_) {
      return const [];
    }
  }

  @override
  Future<RingResponse?> launchRing() async {
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details == null || !details.didNotificationLaunchApp) return null;
      final response = details.notificationResponse;
      final call = decodeRing(response?.payload);
      return call == null ? null : (call: call, action: ringAction(response?.actionId));
    } on UnimplementedError {
      return null;
    }
  }

  @override
  Future<void> stopRinging(String roomId) => _plugin.cancel(id: ringNotificationId(roomId));

  @override
  Future<NotificationTarget?> launchTarget() async {
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details == null || !details.didNotificationLaunchApp) return null;
      return decodeTarget(details.notificationResponse?.payload);
    } on UnimplementedError {
      // Linux's plugin doesn't say; a notification there opens a running app.
      return null;
    }
  }

  @override
  Future<List<String>> showing() async {
    try {
      final active = await _plugin.getActiveNotifications();
      return [
        for (final n in active)
          if (decodeTarget(n.payload) case final target?) target.room,
      ];
    } catch (_) {
      // Not every platform can list them.
      return const [];
    }
  }

  /// Also clears notifications another isolate (a background check) showed.
  @override
  Future<void> clear(String roomId) async {
    _recent.remove(roomId);
    await _plugin.cancel(id: notificationId(roomId));
  }
}

/// Does what a notification's action asks with [client]: marks the room
/// read, or sends the [text] typed into Reply (in the thread, if the
/// message was in one), which reads it too.
Future<void> answerNotification(
  rust.MiscordClient client,
  NotificationTarget target,
  String? action,
  String? text,
) async {
  final reply = text?.trim() ?? '';
  if (action == replyAction && reply.isNotEmpty) {
    final timeline = await client.openTimeline(
      roomId: target.room,
      kind: TimelineKind.standalone,
      thread: target.thread,
    );
    try {
      await timeline.send(
        draft: Draft(text: reply, mentions: const {}, emotes: const {}, roles: const {}),
      );
    } finally {
      timeline.dispose();
    }
  }
  if (action == markReadAction || action == replyAction) await client.markRead(roomId: target.room);
}

/// Android's entry point for an action on a notification while the app is
/// closed: restores the session in this isolate, and answers.
@pragma('vm:entry-point')
void answerInBackground(NotificationResponse response) => unawaited(_answerInBackground(response));

Future<void> _answerInBackground(NotificationResponse response) async {
  final call = decodeRing(response.payload);
  final target = decodeTarget(response.payload);
  // Only Decline comes here: Accept opens the app.
  if (target == null && (call?.eventId == null || ringAction(response.actionId) != RingAction.decline)) return;
  try {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    if (!RustLib.instance.initialized) {
      await RustLib.init();
      await useDirs();
    }
    final store = SessionStore();
    final client = await store.restore();
    if (client == null) return;
    try {
      if (call case IncomingCall(:final roomId, eventId: final eventId?)) {
        await client.declineRing(roomId: roomId, eventId: eventId);
      } else if (target != null) {
        await answerNotification(client, target, response.actionId, response.input);
      }
    } finally {
      await store.save(client);
    }
  } catch (e) {
    debugPrint('notification action: $e');
  }
}

/// The notification action that marks its room read.
const markReadAction = 'read';

/// The one that opens its room to write back.
const replyAction = 'reply';

/// A ringing call's: answering, which opens Miscord into the call.
const answerCallAction = 'answer';

/// And saying no, which tells the caller.
const declineCallAction = 'decline';

/// Android's `Notification.FLAG_INSISTENT`: the sound repeats until it's
/// answered or taken down.
const _insistent = 4;

/// A Linux notification's picture from avatar bytes: the notification
/// server takes raw pixels. Null when they don't decode.
@visibleForTesting
Future<LinuxNotificationIcon?> linuxIcon(Uint8List avatar) async {
  try {
    final codec = await ui.instantiateImageCodec(avatar, targetWidth: 96, targetHeight: 96);
    final image = (await codec.getNextFrame()).image;
    final pixels = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    if (pixels == null) return null;
    return ByteDataLinuxIcon(
      LinuxRawIconData(
        data: pixels.buffer.asUint8List(),
        width: image.width,
        height: image.height,
        channels: 4,
        hasAlpha: true,
      ),
    );
  } catch (e) {
    debugPrint('notification avatar: $e');
    return null;
  }
}

typedef _Channel = ({String id, String name, String description, Importance importance});

const _Channel _direct = (
  id: 'direct',
  name: 'Direct messages',
  description: 'Messages sent just to you',
  importance: Importance.high,
);
const _Channel _mentions = (
  id: 'mentions',
  name: 'Mentions',
  description: 'Messages that mention you or your keywords',
  importance: Importance.high,
);
const _Channel _messages = (
  id: 'messages',
  name: 'Messages',
  description: 'Other messages in channels set to notify for everything',
  importance: Importance.defaultImportance,
);
const _Channel _calls = (
  id: 'calls',
  name: 'Calls',
  description: 'Someone calling you while Miscord is closed',
  importance: Importance.max,
);
const _Channel _invites = (
  id: 'invites',
  name: 'Invites',
  description: 'Invitations to servers, channels and conversations',
  importance: Importance.defaultImportance,
);

/// The rooms whose notifications are showing, and when each may go: once its
/// room has been seen unread and is read again (here or on another device).
/// The server list can catch up on a message after its notification is out,
/// so a room still read when it's notified isn't taken as read since; one
/// that's never seen unread goes after [grace], as read too quickly to see.
class ShownNotifications {
  static const grace = Duration(minutes: 2);

  final _shown = <String, ({DateTime at, bool seenUnread})>{};

  bool get isEmpty => _shown.isEmpty;

  bool contains(String room) => _shown.containsKey(room);

  /// [room]'s notification is out, or has a new message.
  void shown(String room) => _shown[room] = (at: clock(), seenUnread: false);

  /// Cleared some other way, such as the room being opened.
  void gone(String room) => _shown.remove(room);

  /// The rooms whose notifications to clear, given the rooms [unread] now.
  List<String> read(Set<String> unread) {
    final now = clock();
    final done = <String>[];
    for (final MapEntry(key: room, value: shown) in _shown.entries.toList()) {
      if (unread.contains(room)) {
        if (!shown.seenUnread) _shown[room] = (at: shown.at, seenUnread: true);
      } else if (shown.seenUnread || now.difference(shown.at) >= grace) {
        _shown.remove(room);
        done.add(room);
      }
    }
    return done;
  }
}
