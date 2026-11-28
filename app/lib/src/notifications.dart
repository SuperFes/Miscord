import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'rust/api/types.dart';

/// Where a room sits, for a notification's title.
typedef RoomPlace = ({String? channel, String? server});

/// The title and body Discord would show: "Mira (#general, Nerd Haven)"
/// over the message, just the sender for a DM. [conversation] is the
/// "#general, Nerd Haven" part, null for DMs.
({String title, String body, String? conversation}) notificationText(MessageNotification n, RoomPlace place) {
  final room = place.channel ?? n.roomName;
  if (n.invite) {
    return (title: room ?? 'Invite', body: '${n.senderName} invited you to join', conversation: null);
  }
  if (n.isDirect) return (title: n.senderName, body: n.body, conversation: null);
  final where = [if (room != null) place.server == null ? room : '#$room', ?place.server].join(', ');
  if (where.isEmpty) return (title: n.senderName, body: n.body, conversation: null);
  return (title: '${n.senderName} ($where)', body: n.body, conversation: where);
}

/// Stable per-room ID, so a room's newest message replaces its last one.
int notificationId(String roomId) => roomId.hashCode & 0x7fffffff;

/// Shows notifications through the platform.
abstract interface class Notifier {
  Future<void> show(MessageNotification n, RoomPlace place, {Uint8List? avatar});

  /// The room of the notification that launched the app, if one did.
  Future<String?> launchRoom();

  /// Rooms with a notification showing, including ones a background check
  /// put up before the app opened.
  Future<List<String>> showing();

  /// Removes a room's notification, once it's been read.
  Future<void> clear(String roomId);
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
  /// refused. [onOpen] gets the room ID of a tapped notification. Background
  /// tasks pass [askPermission] false: there's no screen to ask on.
  static Future<SystemNotifier?> create({required ValueChanged<String> onOpen, bool askPermission = true}) async {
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
          if (response.payload case final roomId? when roomId.isNotEmpty) onOpen(roomId);
        },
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
        styleInformation: n.invite
            ? null
            : MessagingStyleInformation(
                const Person(name: 'You'),
                conversationTitle: conversation,
                groupConversation: conversation != null,
                messages: List.of(recent),
              ),
      ),
      linux: const LinuxNotificationDetails(category: LinuxNotificationCategory.imReceived),
    );
    await _plugin.show(
      id: notificationId(n.roomId),
      title: title,
      body: body,
      notificationDetails: details,
      payload: n.roomId,
    );
  }

  @override
  Future<String?> launchRoom() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) return null;
    final room = details.notificationResponse?.payload;
    return room == null || room.isEmpty ? null : room;
  }

  @override
  Future<List<String>> showing() async {
    try {
      final active = await _plugin.getActiveNotifications();
      return [
        for (final n in active)
          if (n.payload case final room? when room.isNotEmpty) room,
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
const _Channel _invites = (
  id: 'invites',
  name: 'Invites',
  description: 'Invitations to servers, channels and conversations',
  importance: Importance.defaultImportance,
);
