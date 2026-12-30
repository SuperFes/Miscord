import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui' show DartPluginRegistrant;

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
// ignore: implementation_imports, not exported, and the only way to name the app.
import 'package:flutter_local_notifications_linux/src/model/hint.dart';
import 'package:material_ui/material_ui.dart' show WidgetsFlutterBinding;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import 'clock.dart';
import 'dirs.dart';
import 'notify_cadence.dart';
import 'quiet_hours.dart';
import 'sailfish.dart';
import 'rust/api/calls.dart' show IncomingCall;
import 'rust/api/client.dart' as rust;
import 'rust/api/timeline_types.dart' show Draft, TimelineKind;
import 'rust/api/types.dart';
import 'rust/frb_generated.dart' show RustLib;
import 'app_lock.dart';
import 'notification_privacy.dart';
import 'proxy.dart' show startProxy;
import 'session_store.dart';
import 'l10n.dart';
import 'streamer_mode.dart';
import 'sound_schemes.dart';

/// Where a room sits, for a notification's title.
typedef RoomPlace = ({String? channel, String? server});

/// The title and body Discord would show: "Mira (#general, Nerd Haven)"
/// over the message, just the sender for a DM. [conversation] is the
/// "#general, Nerd Haven" part, null for DMs. [content] says how much to
/// give away: who and where without the text, or only that there's
/// something.
({String title, String body, String? conversation}) notificationText(
  MessageNotification n,
  RoomPlace place, {
  NotificationContent content = NotificationContent.all,
}) {
  if (content == NotificationContent.nothing) {
    return (
      title: NotificationPrivacy.hiddenTitle,
      body: n.invite
          ? words.newInvite
          : n.joinRequest == true
          ? words.someoneAsksToJoin
          : NotificationPrivacy.hiddenBody,
      conversation: null,
    );
  }
  final shown = _fullText(n, place);
  if (content == NotificationContent.sender && !n.invite && n.joinRequest != true) {
    return (title: shown.title, body: NotificationPrivacy.hiddenBody, conversation: shown.conversation);
  }
  return shown;
}

({String title, String body, String? conversation}) _fullText(MessageNotification n, RoomPlace place) {
  final room = place.channel ?? n.roomName;
  // A background check has no server list; the message says where it is.
  final server = place.server ?? n.serverName;
  if (n.invite) {
    return (title: room ?? words.invite, body: words.nameInvitedYouToJoin(n.senderName), conversation: null);
  }
  if (n.joinRequest == true) {
    return (title: server ?? room ?? words.server, body: words.nameAsksToJoin(n.senderName), conversation: null);
  }
  if (n.isDirect) return (title: n.senderName, body: n.body, conversation: null);
  final where = [if (room != null) server == null ? room : '#$room', ?server].join(', ');
  if (where.isEmpty) return (title: n.senderName, body: n.body, conversation: null);
  return (title: '${n.senderName} ($where)', body: n.body, conversation: where);
}

/// Lines a desktop notification shows of a conversation's latest messages.
const desktopLines = 4;

/// A desktop notification's title and body for [recent] messages in one
/// conversation, oldest first, of [count] unread since its notification
/// went up: the newest alone as [notificationText] puts it, or the latest
/// few a line each under the conversation's name, each with who wrote it
/// where more than one person might have.
({String title, String body}) desktopText(
  MessageNotification n,
  RoomPlace place,
  List<({String sender, String text})> recent, {
  int? count,
  NotificationContent content = NotificationContent.all,
}) {
  final one = notificationText(n, place, content: content);
  if (recent.length < 2 || n.invite || n.joinRequest == true) return (title: one.title, body: one.body);
  final total = math.max(count ?? recent.length, recent.length);
  if (content != NotificationContent.all) {
    final title = switch (content) {
      NotificationContent.nothing => one.title,
      _ => n.isDirect ? n.senderName : (one.conversation ?? one.title),
    };
    return (title: title, body: '$total new messages');
  }
  final shown = recent.sublist(math.max(0, recent.length - desktopLines));
  final named = !n.isDirect || shown.map((m) => m.sender).toSet().length > 1;
  final title = n.isDirect ? n.senderName : (one.conversation ?? one.title);
  return (
    title: '$title · $total new',
    body: [if (total > shown.length) '…', for (final m in shown) named ? '${m.sender}: ${m.text}' : m.text].join('\n'),
  );
}

/// [text] for a notification server that reads markup in bodies, its
/// special characters as entities.
String escapeMarkup(String text) => text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');

/// What the `.desktop` file is called, which Linux notification servers
/// group notifications under and take Miscord's name and settings from.
const desktopEntry = 'app.miscord.miscord';

/// Windows hands back a button's arguments in place of the payload: they
/// carry both, behind this, so a button can be told from a click.
const _windowsButton = 'button\n';

String windowsButton(String action, String payload) => '$_windowsButton$action\n$payload';

/// The action and payload a Windows button's arguments carry; anything
/// else is a click on the notification, its payload as it is.
({String? action, String? payload}) windowsResponse(String? arguments) {
  if (arguments == null || !arguments.startsWith(_windowsButton)) return (action: null, payload: arguments);
  final rest = arguments.substring(_windowsButton.length);
  final nl = rest.indexOf('\n');
  return nl < 0 ? (action: rest, payload: null) : (action: rest.substring(0, nl), payload: rest.substring(nl + 1));
}

/// The text box Windows' Reply reads from.
const windowsReplyInput = 'reply';

/// What a tapped notification opens: its room, and the message and thread
/// it was about.
typedef NotificationTarget = ({String room, String? event, String? thread});

/// A notification's payload: room, message, thread and account, a line
/// each.
String encodeTarget(MessageNotification n, {String account = Accounts.first}) =>
    [n.roomId, n.joinRequest == true ? joinRequestsEvent : n.eventId ?? '', n.threadRoot ?? '', account].join('\n');

/// The room of a target that's the summary Android shows over an account's
/// notifications, bundled: opening it shows what's unread.
const summaryRoom = 'summary';

/// A summary's payload, for [account].
String summaryPayload(String account) => [summaryRoom, '', '', account].join('\n');

/// The event of a target that's someone asking to join its room: opening it
/// shows who's asking.
const joinRequestsEvent = 'join-requests';

/// The target in a payload; older ones are just the room.
NotificationTarget? decodeTarget(String? payload) {
  if (payload == null || payload.isEmpty || payload.startsWith(_ringPayload)) return null;
  final parts = payload.split('\n');
  String? part(int i) => i < parts.length && parts[i].isNotEmpty ? parts[i] : null;
  return (room: parts.first, event: part(1), thread: part(2));
}

/// Which of [Accounts] a notification's [payload] is for: older ones,
/// from before there could be more, are the first's.
String payloadAccount(String? payload) {
  if (payload == null) return Accounts.first;
  final ring = payload.startsWith(_ringPayload);
  final parts = (ring ? payload.substring(_ringPayload.length) : payload).split('\n');
  final at = ring ? 4 : 3;
  return at < parts.length ? parts[at] : Accounts.first;
}

/// Stable per-room ID, so a room's newest message replaces its last one;
/// two accounts in one room have one each.
int notificationId(String roomId, {String account = Accounts.first}) =>
    (account == Accounts.first ? roomId : '$account $roomId').hashCode & 0x7fffffff;

/// A ring's notification, apart from its room's messages.
int ringNotificationId(String roomId, {String account = Accounts.first}) =>
    notificationId('ring $roomId', account: account);

/// What was done with a ringing call's notification: tapped (or shown full
/// screen), or Accept or Decline pressed.
enum RingAction { open, answer, decline }

typedef RingResponse = ({IncomingCall call, RingAction action});

/// Room IDs start with `!`, so this can't be mistaken for one.
const _ringPayload = 'ring\n';

/// A ring's payload: room, ring event, caller, when it stops, the account
/// and whether it's a video call, a line each.
String encodeRing(IncomingCall call, {String account = Accounts.first}) =>
    '$_ringPayload${[call.roomId, call.eventId ?? '', call.caller, call.untilMs, account, call.video ? 'video' : ''].join('\n')}';

IncomingCall? decodeRing(String? payload) {
  if (payload == null || !payload.startsWith(_ringPayload)) return null;
  final parts = payload.substring(_ringPayload.length).split('\n');
  if (parts.length < 4) return null;
  final until = int.tryParse(parts[3]);
  if (until == null) return null;
  return IncomingCall(
    roomId: parts[0],
    eventId: parts[1].isEmpty ? null : parts[1],
    caller: parts[2],
    vip: false,
    untilMs: until,
    // Before video calls, a payload ended with the account.
    video: parts.length > 5 && parts[5] == 'video',
  );
}

RingAction ringAction(String? actionId) => switch (actionId) {
  answerCallAction => RingAction.answer,
  declineCallAction => RingAction.decline,
  _ => RingAction.open,
};

/// Shows notifications through the platform.
abstract interface class Notifier {
  /// [avatar] is the sender's, [picture] the conversation's.
  Future<void> show(MessageNotification n, RoomPlace place, {Uint8List? avatar, Uint8List? picture});

  /// What the notification that launched the app was about, if one did.
  Future<NotificationTarget?> launchTarget();

  /// Rooms with a notification showing, including ones a background check
  /// put up before the app opened.
  Future<List<String>> showing();

  /// Removes a room's notification, once it's been read.
  Future<void> clear(String roomId);

  /// Messages that came in long after they were sent, in one place (a
  /// bridge bringing in a service's history): one quiet notification a
  /// place, its count updated as more come.
  Future<void> catchingUp(rust.CatchingUp c);

  /// The calls whose ring is showing, put up while Miscord was closed.
  Future<List<IncomingCall>> ringing();

  /// What was done with the ring's notification that launched the app.
  Future<RingResponse?> launchRing();

  /// Takes down [roomId]'s ring.
  Future<void> stopRinging(String roomId);

  /// Rings for [call] from [callerName], with Accept and Decline; [quiet]
  /// when the app plays its own ringtone.
  Future<void> ring(IncomingCall call, String callerName, {String? place, bool quiet = false});

  /// Has the system put [reminders] up at their times, even with Miscord
  /// closed, in place of those scheduled before. False where it can't (only
  /// Android can), so the app gives them itself while it runs.
  Future<bool> scheduleReminders(List<ScheduledReminder> reminders);
}

/// A reminder for the system to put up at [at]: [n] says what of, [key]
/// which it is.
typedef ScheduledReminder = ({String key, DateTime at, MessageNotification n});

/// The system's notifications: the desktop's notification server on Linux,
/// notification channels on Android, Notification Center on macOS.
class SystemNotifier implements Notifier {
  SystemNotifier._(this._plugin, {bool markup = false, bool inlineReply = false})
    : _markup = markup, // ignore: prefer_initializing_formals
      _inlineReply = inlineReply; // ignore: prefer_initializing_formals

  final FlutterLocalNotificationsPlugin _plugin;

  /// The Linux notification server reads markup in bodies.
  final bool _markup;

  /// It has replies typed in the notification (Plasma's): Reply is a
  /// field there, answered with NotificationReplied, which the (patched)
  /// plugin hears and passes on as the inline-reply action, with the text.
  final bool _inlineReply;

  /// How many messages came in per conversation since its notification
  /// went up, for a desktop's.
  final _counts = <String, int>{};

  /// The latest XDG activation token from the notification server (sent
  /// as a notification is clicked), and when: on Wayland the window may
  /// only come forward with one.
  static ({String token, DateTime at})? _activation;
  static StreamSubscription<DBusSignal>? _activationSignals;

  /// The token for raising the window after a notification was clicked,
  /// if the click just gave one; it's used once.
  static String? takeActivationToken() {
    final a = _activation;
    _activation = null;
    if (a == null || clock().difference(a.at) > const Duration(seconds: 5)) return null;
    return a.token;
  }

  static void _listenForActivation() {
    if (_activationSignals != null) return;
    try {
      _activationSignals =
          DBusSignalStream(
            DBusClient.session(),
            interface: 'org.freedesktop.Notifications',
            name: 'ActivationToken',
            signature: DBusSignature('us'),
          ).listen(
            (signal) => _activation = (token: (signal.values[1] as DBusString).value, at: clock()),
            onError: (Object e) => debugPrint('notification activation: $e'),
          );
    } catch (e) {
      debugPrint('notification activation: $e');
    }
  }

  /// Recent messages per room, for Android's conversation style.
  final _recent = <String, List<Message>>{};
  final _cadence = CadenceGate(clock: () => clock());
  final _pacer = UpdatePacer(clock: () => clock());

  /// Quiet updates still held back go now, before a background check ends.
  Future<void> flush() => _pacer.flush();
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
    bool takeTaps = true,
  }) => createForAccounts(
    onOpen: (target, _) => onOpen(target),
    onMarkRead: onMarkRead == null ? null : (target, _) => onMarkRead(target),
    onReply: onReply == null ? null : (target, _, text) => onReply(target, text),
    onRing: onRing == null ? null : (ring, _) => onRing(ring),
    askPermission: askPermission,
    takeTaps: takeTaps,
  );

  /// Whether this isolate's taps are answered by a notifier that wants them.
  static bool _answering = false;

  @visibleForTesting
  static set answering(bool on) => _answering = on;

  /// [create], each answer saying which of [Accounts] it's for.
  static Future<SystemNotifier?> createForAccounts({
    required void Function(NotificationTarget target, String account) onOpen,
    void Function(NotificationTarget target, String account)? onMarkRead,
    void Function(NotificationTarget target, String account, String text)? onReply,
    void Function(RingResponse ring, String account)? onRing,
    bool askPermission = true,
    bool takeTaps = true,
  }) async {
    if (kIsWeb ||
        !(Platform.isLinux || Platform.isAndroid || Platform.isIOS || Platform.isMacOS || Platform.isWindows)) {
      return null;
    }
    final plugin = FlutterLocalNotificationsPlugin();
    // The plugin takes one tap handler, the last initialize's: a background
    // check run inside the open app (a push arriving while it's up) mustn't
    // take the taps from the app's, or tapping a notification only brought
    // Miscord forward.
    if (!takeTaps && _answering) return SystemNotifier._(plugin, markup: false, inlineReply: false);
    void respond(String? actionId, String? payload, String? input) =>
        _respond(actionId, payload, input, onOpen: onOpen, onMarkRead: onMarkRead, onReply: onReply, onRing: onRing);
    try {
      final ok = await plugin.initialize(
        settings: InitializationSettings(
          android: const AndroidInitializationSettings('ic_notification'),
          linux: const LinuxInitializationSettings(defaultActionName: 'Open'),
          // iOS asks once, here; its buttons open Miscord to do their work.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: askPermission,
            requestSoundPermission: askPermission,
            requestBadgePermission: false,
            notificationCategories: _darwinCategories,
          ),
          macOS: const DarwinInitializationSettings(),
          windows: const WindowsInitializationSettings(
            appName: 'Miscord',
            appUserModelId: 'Miscord.Miscord',
            guid: 'c5a917cc-9f31-4309-b874-d5c6dd7ddada',
          ),
        ),
        onDidReceiveNotificationResponse: (response) {
          var payload = response.payload;
          var actionId = response.actionId;
          var input = response.input;
          if (Platform.isWindows) {
            // A button's arguments, or the notification's payload.
            final windows = windowsResponse(payload);
            payload = windows.payload;
            actionId = windows.action;
            input = response.data[windowsReplyInput]?.toString();
          }
          respond(actionId, payload, input);
        },
        // With the app closed, Android wakes it in the background for these.
        onDidReceiveBackgroundNotificationResponse: answerInBackground,
      );
      if (ok == false) return null;
      if (takeTaps) _answering = true;
      // Sailfish calls the runner for a tap as well as telling the plugin,
      // so it reaches Miscord when it was closed too (lib/src/sailfish.dart).
      if (takeTaps && isSailfish) onSailfishNotification = (action, payload) => respond(action, payload, null);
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
    var markup = false;
    var inlineReply = false;
    if (Platform.isLinux) {
      try {
        final can = await plugin
            .resolvePlatformSpecificImplementation<LinuxFlutterLocalNotificationsPlugin>()
            ?.getCapabilities();
        markup = can?.bodyMarkup ?? false;
        inlineReply = onReply != null && (can?.otherCapabilities.contains('inline-reply') ?? false);
      } catch (e) {
        debugPrint('notification server: $e');
      }
      _listenForActivation();
    }
    return SystemNotifier._(plugin, markup: markup, inlineReply: inlineReply);
  }

  /// The last tap answered, for [_seenTap].
  static ({String key, DateTime at})? _lastTap;

  /// Whether this tap was just answered: on Sailfish one tap comes twice
  /// while Miscord is open, from the plugin and from the runner.
  static bool _seenTap(String? action, String? payload) {
    final key = '$action|$payload';
    final now = clock();
    final last = _lastTap;
    _lastTap = (key: key, at: now);
    return last != null && last.key == key && now.difference(last.at) < const Duration(seconds: 5);
  }

  static void _respond(
    String? actionId,
    String? payload,
    String? input, {
    required void Function(NotificationTarget target, String account) onOpen,
    void Function(NotificationTarget target, String account)? onMarkRead,
    void Function(NotificationTarget target, String account, String text)? onReply,
    void Function(RingResponse ring, String account)? onRing,
  }) {
    if (isSailfish && _seenTap(actionId, payload)) return;
    final account = payloadAccount(payload);
    if (decodeRing(payload) case final call?) {
      onRing?.call((call: call, action: ringAction(actionId)), account);
      return;
    }
    final target = decodeTarget(payload);
    if (target == null) return;
    // Android's and Windows' Reply carry the text typed in the
    // notification, and so does Plasma's reply field (inline-reply).
    final text = input?.trim() ?? '';
    if (actionId == markReadAction && onMarkRead != null) {
      onMarkRead(target, account);
    } else if ((actionId == replyAction || actionId == inlineReplyAction) && text.isNotEmpty && onReply != null) {
      onReply(target, account, text);
    } else if (actionId == inlineReplyAction) {
      // Sent empty: nothing to do.
    } else {
      onOpen(target, account);
    }
  }

  @override
  Future<void> show(MessageNotification n, RoomPlace place, {Uint8List? avatar, Uint8List? picture}) =>
      showFor(n, place, avatar: avatar, picture: picture);

  @override
  Future<bool> scheduleReminders(List<ScheduledReminder> reminders) => scheduleRemindersFor(reminders);

  /// [scheduleReminders], for one of [Accounts].
  Future<bool> scheduleRemindersFor(
    List<ScheduledReminder> reminders, {
    String account = Accounts.first,
    String? label,
  }) async {
    if (!(Platform.isAndroid || Platform.isIOS)) return false;
    final prefs = await SharedPreferences.getInstance();
    final locked = await AppLock.hidesNotifications();
    final privacy = locked
        ? const NotificationPrivacy(content: NotificationContent.nothing)
        : await NotificationPrivacy.load();
    final key = 'scheduled_reminders.$account';
    for (final id in prefs.getStringList(key) ?? const <String>[]) {
      if (int.tryParse(id) case final id?) await _plugin.cancel(id: id);
    }
    final ids = <String>[];
    for (final r in reminders) {
      final id = notificationId('reminder ${r.key}', account: account);
      try {
        await _plugin.zonedSchedule(
          id: id,
          // An instant; no time zone data needed.
          scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
          notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails(
              _events.id,
              _events.name,
              channelDescription: _events.description,
              importance: _events.importance,
              priority: Priority.high,
              category: AndroidNotificationCategory.event,
              subText: label,
            ),
            iOS: DarwinNotificationDetails(subtitle: label, interruptionLevel: InterruptionLevel.timeSensitive),
          ),
          // Within a few minutes of it, without asking for exact alarms.
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: privacy.content == NotificationContent.nothing ? NotificationPrivacy.hiddenTitle : r.n.senderName,
          body: privacy.content == NotificationContent.all ? r.n.body : words.reminder,
          payload: encodeTarget(r.n, account: account),
        );
        ids.add('$id');
      } catch (e) {
        debugPrint('schedule reminder: $e');
      }
    }
    await prefs.setStringList(key, ids);
    return true;
  }

  /// [show], for one of [Accounts]; with more than one signed in, [label]
  /// says which.
  Future<void> showFor(
    MessageNotification n,
    RoomPlace place, {
    Uint8List? avatar,
    Uint8List? picture,
    String account = Accounts.first,
    String? label,
  }) async {
    // An invite or someone asking to join: something to answer, not a
    // conversation to reply in.
    final asks = n.invite || n.joinRequest == true;
    // A VIP gets through quiet hours, and alerts each time.
    final vip = n.vip == true && !asks;
    if (!vip && (await QuietHours.load()).covers(clock())) return;
    // Streaming: none at all, if that's chosen, else saying nothing.
    final streamer = StreamerMode.instance;
    if (streamer.silencing) return;
    final privacy = await NotificationPrivacy.load();
    // While the app lock's locked, they say nothing.
    final content = await AppLock.hidesNotifications() || streamer.hiding(StreamerHides.messages)
        ? NotificationContent.nothing
        : privacy.content;
    final (:title, :body, :conversation) = notificationText(n, place, content: content);
    // With nothing given away, no faces or pictures either.
    if (content == NotificationContent.nothing) (avatar, picture) = (null, null);
    final sender = Person(
      key: n.senderId,
      name: content == NotificationContent.nothing ? NotificationPrivacy.hiddenTitle : n.senderName,
      icon: avatar == null ? null : ByteArrayAndroidIcon(avatar),
    );
    final key = _recentKey(n.roomId, account);
    final recent = _recent.putIfAbsent(key, () => [])
      ..add(Message(body, DateTime.fromMillisecondsSinceEpoch(n.timestamp.toInt()), sender));
    if (recent.length > _keep) recent.removeRange(0, recent.length - _keep);
    // Whether this one alerts or only updates what's shown, as the
    // conversation's cadence says.
    final alert = vip || await _alerts(n, key, account);
    final count = _counts[key] = (_counts[key] ?? 0) + 1;
    // Desktops stack a conversation's latest in one notification.
    final desktop = desktopText(
      n,
      place,
      [for (final m in recent) (sender: m.person?.name ?? '', text: m.text)],
      count: count,
      content: content,
    );

    // A quiet update waits its turn behind the last of its conversation.
    Future<void> post() async {
      final channel = asks
          ? _invites
          : vip
          ? _vip
          : n.isDirect
          ? _direct
          : n.highlight
          ? _mentions
          : _messages;
      final payload = _firstPayload.putIfAbsent(key, () => encodeTarget(n, account: account));
      final id = notificationId(n.roomId, account: account);
      final desktopTitle = label == null ? desktop.title : '${desktop.title} · $label';
      // Windows pops up whatever it's shown again, so its text is bound: a
      // quiet update changes the words of the one showing, which doesn't.
      final windowsText = {_windowsTitle: desktopTitle, _windowsBody: desktop.body};
      if (Platform.isWindows && !alert && await _updateWindows(id, windowsText)) return;
      final windowsAvatar = Platform.isWindows && avatar != null ? await _windowsPicture(avatar, n.senderId) : null;
      final linuxSound = Platform.isLinux ? await notificationSound(mention: n.highlight) : null;
      final details = NotificationDetails(
        android: AndroidNotificationDetails(
          channel.id,
          channel.name,
          channelDescription: channel.description,
          importance: channel.importance,
          priority: channel.importance == Importance.high ? Priority.high : Priority.defaultPriority,
          category: AndroidNotificationCategory.message,
          visibility: privacy.hideOnLockScreen ? NotificationVisibility.secret : null,
          // A quiet update: the conversation's notification changes, without
          // a sound, a buzz or peeking in again.
          silent: !alert,
          onlyAlertOnce: !alert,
          // A channel's picture, which Android shows for the conversation,
          // with who wrote beside it; without one, a blank stand-in.
          largeIcon: picture == null ? null : ByteArrayAndroidBitmap(picture),
          groupKey: _groupKey(account),
          subText: label,
          when: n.timestamp.toInt(),
          actions: asks
              ? null
              : [
                  AndroidNotificationAction(
                    replyAction,
                    'Reply',
                    inputs: [AndroidNotificationActionInput(label: 'Message')],
                    semanticAction: SemanticAction.reply,
                  ),
                  AndroidNotificationAction(
                    markReadAction,
                    words.markAsRead,
                    semanticAction: SemanticAction.markAsRead,
                  ),
                ],
          styleInformation: asks
              ? null
              : MessagingStyleInformation(
                  const Person(name: 'You'),
                  conversationTitle: conversation,
                  groupConversation: conversation != null,
                  messages: List.of(recent),
                ),
        ),
        iOS: DarwinNotificationDetails(
          // A conversation's notifications together.
          threadIdentifier: key,
          subtitle: label,
          categoryIdentifier: asks ? null : _darwinMessage,
          presentBanner: alert,
          presentList: true,
          presentSound: alert,
          interruptionLevel: vip ? InterruptionLevel.timeSensitive : null,
        ),
        linux: LinuxNotificationDetails(
          category: LinuxNotificationCategory.imReceived,
          icon: avatar == null ? null : await linuxIcon(avatar),
          // Channel chatter waits its turn; DMs, mentions and invites don't.
          // Sailfish never pops up a low one, so there each that alerts is normal.
          urgency: !alert || (channel == _messages && !isSailfish)
              ? LinuxNotificationUrgency.low
              : LinuxNotificationUrgency.normal,
          // The sound scheme's, a file of the user's own, or the desktop's.
          sound: switch (linuxSound?.file) {
            final file? => AssetsLinuxSound(file),
            null => ThemeLinuxSound('message-new-instant'),
          },
          suppressSound: !alert || (linuxSound?.silent ?? false),
          customHints: [
            LinuxNotificationCustomHint(name: 'desktop-entry', value: LinuxHintStringValue(desktopEntry)),
            if (isSailfish) ...[
              // The phone's own message tone and buzz, as its profile says.
              if (alert) LinuxNotificationCustomHint(name: 'x-nemo-feedback', value: LinuxHintStringValue('chat')),
              // Above Sailfish's own default (50), as its messaging's are;
              // DMs and mentions highest.
              LinuxNotificationCustomHint(
                name: 'x-nemo-priority',
                value: LinuxHintInt32Value(channel == _messages ? 100 : 120),
              ),
              // A DM or mention wakes the screen and shows over the lock
              // screen, as a text message does.
              if (alert && channel != _messages)
                LinuxNotificationCustomHint(name: 'x-nemo-display-on', value: LinuxHintBoolValue(true)),
              for (final MapEntry(:key, :value) in sailfishRemoteActions([
                'default',
                if (!asks) ...[replyAction, markReadAction],
              ], payload).entries)
                LinuxNotificationCustomHint(name: key, value: LinuxHintStringValue(value)),
            ],
            if (_inlineReply && !asks)
              LinuxNotificationCustomHint(
                name: 'x-kde-reply-placeholder-text',
                value: LinuxHintStringValue(
                  content == NotificationContent.nothing ? words.reply : words.replyTo(n.senderName),
                ),
              ),
          ],
          actions: asks
              ? const []
              : [
                  LinuxNotificationAction(key: _inlineReply ? inlineReplyAction : replyAction, label: words.reply),
                  LinuxNotificationAction(key: markReadAction, label: words.markAsRead),
                ],
        ),
        windows: WindowsNotificationDetails(
          bindings: windowsText,
          images: [
            if (windowsAvatar != null)
              WindowsImage(
                Uri.file(windowsAvatar),
                altText: content == NotificationContent.nothing ? '' : n.senderName,
                placement: WindowsImagePlacement.appLogoOverride,
                crop: WindowsImageCrop.circle,
              ),
          ],
          // A conversation's notifications together in the Action Center.
          header: WindowsHeader(
            id: key.hashCode.toString(),
            title: conversation ?? (content == NotificationContent.nothing ? title : n.senderName),
            arguments: payload,
          ),
          audio: alert ? null : WindowsNotificationAudio.silent(),
          timestamp: DateTime.fromMillisecondsSinceEpoch(n.timestamp.toInt()),
          inputs: asks ? const [] : [WindowsTextInput(id: windowsReplyInput, placeHolderContent: words.message2)],
          actions: asks
              ? const []
              : [
                  WindowsAction(
                    content: 'Reply',
                    arguments: windowsButton(replyAction, payload),
                    inputId: windowsReplyInput,
                  ),
                  WindowsAction(content: words.markAsRead, arguments: windowsButton(markReadAction, payload)),
                ],
        ),
      );
      try {
        await _plugin.show(
          id: id,
          // Android and iOS say which account under the title; elsewhere, the title does.
          title: Platform.isAndroid || Platform.isIOS
              ? title
              : Platform.isWindows
              ? '{$_windowsTitle}'
              : Platform.isLinux
              ? desktopTitle
              : (label == null ? title : '$title · $label'),
          body: switch (Platform.operatingSystem) {
            'linux' => _markup ? escapeMarkup(desktop.body) : desktop.body,
            'windows' => '{$_windowsBody}',
            _ => body,
          },
          notificationDetails: details,
          payload: payload,
        );
      } on DBusMethodResponseException catch (e) {
        // The desktop may turn one away: Plasma refuses one the same as the
        // last within a second, as two hidden messages from one person are.
        // The first is up, so it's no error of ours.
        debugPrint('notification refused: $e');
        return;
      }
      // Sailfish's is new ground: what went up, without what it says.
      if (isSailfish) debugPrint('notification up: $id alert=$alert direct=${n.isDirect} mention=${n.highlight}');
      if (Platform.isAndroid) await _showSummary(account, label);
    }

    await _pacer.post(key, post, quiet: !alert);
  }

  /// [catchingUp], for one of [Accounts].
  Future<void> catchingUpFor(rust.CatchingUp c, {String account = Accounts.first, String? label}) async {
    if (StreamerMode.instance.silencing || (await QuietHours.load()).covers(clock())) return;
    final place = c.place;
    final title = place == null ? words.catchingUpTitle : words.catchingUpIn(place);
    final body = words.catchingUpCount(c.messages.toInt(), c.chats.toInt());
    final id = notificationId('catching up ${place ?? ''}', account: account);
    final payload = summaryPayload(account);
    final fullTitle = label == null || Platform.isAndroid || Platform.isIOS ? title : '$title · $label';
    final windowsText = {_windowsTitle: fullTitle, _windowsBody: body};
    if (Platform.isWindows && await _updateWindows(id, windowsText)) return;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _messages.id,
        _messages.name,
        channelDescription: _messages.description,
        importance: Importance.low,
        priority: Priority.low,
        silent: true,
        onlyAlertOnce: true,
        groupKey: _groupKey(account),
        subText: label,
        category: AndroidNotificationCategory.progress,
      ),
      iOS: DarwinNotificationDetails(
        threadIdentifier: 'catching up',
        subtitle: label,
        presentBanner: false,
        presentList: true,
        presentSound: false,
      ),
      linux: LinuxNotificationDetails(
        urgency: LinuxNotificationUrgency.low,
        suppressSound: true,
        customHints: [
          LinuxNotificationCustomHint(name: 'desktop-entry', value: LinuxHintStringValue(desktopEntry)),
          if (isSailfish)
            for (final MapEntry(:key, :value) in sailfishRemoteActions(['default'], payload).entries)
              LinuxNotificationCustomHint(name: key, value: LinuxHintStringValue(value)),
        ],
      ),
      windows: WindowsNotificationDetails(bindings: windowsText, audio: WindowsNotificationAudio.silent()),
    );
    try {
      await _plugin.show(
        id: id,
        title: Platform.isWindows ? '{$_windowsTitle}' : fullTitle,
        body: Platform.isWindows ? '{$_windowsBody}' : body,
        notificationDetails: details,
        payload: payload,
      );
      if (Platform.isAndroid) await _showSummary(account, label);
    } catch (e) {
      debugPrint('catching up: $e');
    }
  }

  @override
  Future<void> catchingUp(rust.CatchingUp c) => catchingUpFor(c);

  static String _groupKey(String account) =>
      account == Accounts.first ? 'app.miscord.messages' : 'app.miscord.messages.$account';

  /// Android bundles an app's notifications, and without a summary of its
  /// own it makes one, taking the tap of one notification in the bundle:
  /// tapping the bundle then opened that one, whichever it was, perhaps
  /// another account's. Ours opens the account's unread instead, quietly.
  Future<void> _showSummary(String account, String? label) async {
    try {
      await _plugin.show(
        id: notificationId(summaryRoom, account: account),
        title: label ?? 'Miscord',
        body: null,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _messages.id,
            _messages.name,
            channelDescription: _messages.description,
            groupKey: _groupKey(account),
            setAsGroupSummary: true,
            groupAlertBehavior: GroupAlertBehavior.children,
            onlyAlertOnce: true,
            silent: true,
            subText: label,
            category: AndroidNotificationCategory.message,
          ),
        ),
        payload: summaryPayload(account),
      );
    } catch (e) {
      debugPrint('notification summary: $e');
    }
  }

  /// Takes the summary down once nothing of [account]'s is left under it.
  Future<void> _clearSummary(String account) async {
    if (!Platform.isAndroid) return;
    try {
      final summary = notificationId(summaryRoom, account: account);
      final active = await _plugin.getActiveNotifications();
      final others = active.where((n) => n.id != summary && n.groupKey == _groupKey(account));
      if (others.isEmpty) await _plugin.cancel(id: summary);
    } catch (e) {
      debugPrint('notification summary: $e');
    }
  }

  static const _windowsTitle = 'title';
  static const _windowsBody = 'body';

  /// Changes the words of Windows notification [id], if it's still there,
  /// without it popping up again.
  Future<bool> _updateWindows(int id, Map<String, String> text) async {
    try {
      final windows = _plugin.resolvePlatformSpecificImplementation<FlutterLocalNotificationsWindows>();
      return await windows?.updateBindings(id: id, bindings: text) == NotificationUpdateResult.success;
    } catch (e) {
      debugPrint('update notification: $e');
      return false;
    }
  }

  /// [avatar] as a file for a Windows notification, which takes pictures
  /// by path; one per person, written once.
  static Future<String?> _windowsPicture(Uint8List avatar, String userId) async {
    try {
      final dir = Directory('${Directory.systemTemp.path}${Platform.pathSeparator}miscord-avatars');
      final file = File('${dir.path}${Platform.pathSeparator}${userId.hashCode & 0x7fffffff}-${avatar.length}.png');
      if (!file.existsSync()) {
        await dir.create(recursive: true);
        await file.writeAsBytes(avatar);
      }
      return file.path;
    } catch (e) {
      debugPrint('notification picture: $e');
      return null;
    }
  }

  /// Rings for [call] from [callerName]: on a phone while Miscord is
  /// closed, its ringtone over and over, full screen over the lock screen
  /// where Android lets us; on a desktop while Miscord isn't in front, a
  /// call notification that stays up. Both with Accept and Decline, until
  /// the ring's over. Quiet hours keep it quiet, as they do messages, but
  /// for a VIP's call; a desktop's own ringtone is [quiet] when the app
  /// already plays one.
  @override
  Future<void> ring(
    IncomingCall call,
    String callerName, {
    String? place,
    String account = Accounts.first,
    String? label,
    bool quiet = false,
  }) async {
    if (!(Platform.isAndroid || Platform.isIOS || Platform.isLinux || Platform.isWindows)) return;
    // A VIP's call rings through them.
    if (!call.vip && (await QuietHours.load()).covers(clock())) return;
    final left = call.untilMs - clock().millisecondsSinceEpoch;
    if (left <= 0) return;
    final payload = encodeRing(call, account: account);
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
        subText: label,
        ongoing: true,
        autoCancel: false,
        timeoutAfter: left,
        actions: const [
          AndroidNotificationAction(declineCallAction, 'Decline', cancelNotification: true),
          AndroidNotificationAction(answerCallAction, 'Accept', showsUserInterface: true, cancelNotification: true),
        ],
      ),
      iOS: DarwinNotificationDetails(
        subtitle: label,
        categoryIdentifier: _darwinCall,
        interruptionLevel: InterruptionLevel.timeSensitive,
        presentBanner: true,
        presentSound: !quiet,
      ),
      linux: LinuxNotificationDetails(
        category: LinuxNotificationCategory.im,
        urgency: LinuxNotificationUrgency.critical,
        resident: true,
        timeout: LinuxNotificationTimeout.fromDuration(Duration(milliseconds: left)),
        sound: quiet ? null : ThemeLinuxSound('phone-incoming-call'),
        suppressSound: quiet,
        customHints: [
          LinuxNotificationCustomHint(name: 'desktop-entry', value: LinuxHintStringValue(desktopEntry)),
          if (isSailfish) ...[
            // The phone's call ringtone, until the notification goes; and
            // the screen on, as for a phone call.
            if (!quiet)
              LinuxNotificationCustomHint(name: 'x-nemo-feedback', value: LinuxHintStringValue('voip_ringtone')),
            LinuxNotificationCustomHint(name: 'x-nemo-display-on', value: LinuxHintBoolValue(true)),
            for (final MapEntry(:key, :value) in sailfishRemoteActions([
              'default',
              declineCallAction,
              answerCallAction,
            ], payload).entries)
              LinuxNotificationCustomHint(name: key, value: LinuxHintStringValue(value)),
          ],
        ],
        actions: [
          LinuxNotificationAction(key: declineCallAction, label: 'Decline'),
          LinuxNotificationAction(key: answerCallAction, label: 'Accept'),
        ],
      ),
      windows: WindowsNotificationDetails(
        scenario: WindowsNotificationScenario.incomingCall,
        audio: quiet ? WindowsNotificationAudio.silent() : null,
        actions: [
          WindowsAction(content: 'Decline', arguments: windowsButton(declineCallAction, payload)),
          WindowsAction(content: 'Accept', arguments: windowsButton(answerCallAction, payload)),
        ],
      ),
    );
    final where = switch ((place == null || place == callerName, call.video)) {
      (true, false) => words.incomingCall2,
      (true, true) => words.incomingVideoCall2,
      (false, false) => words.incomingCallIn2(place!),
      (false, true) => words.incomingVideoCallIn2(place!),
    };
    await _plugin.show(
      id: ringNotificationId(call.roomId, account: account),
      title: !Platform.isAndroid && label != null ? '$callerName · $label' : callerName,
      body: where,
      notificationDetails: details,
      payload: payload,
    );
  }

  @override
  Future<List<IncomingCall>> ringing() => ringingFor(Accounts.first);

  /// [ringing], [account]'s.
  Future<List<IncomingCall>> ringingFor(String account) async {
    try {
      final active = await _plugin.getActiveNotifications();
      return [
        for (final n in active)
          if (payloadAccount(n.payload) == account) ?decodeRing(n.payload),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// The notification that launched the app, if one did: its payload.
  Future<String?> launchPayload() async {
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      if (details == null || !details.didNotificationLaunchApp) return null;
      return details.notificationResponse?.payload;
    } on UnimplementedError {
      // Linux's plugin doesn't say; a notification there opens a running app.
      return null;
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
  Future<void> stopRinging(String roomId) => stopRingingFor(roomId, Accounts.first);

  Future<void> stopRingingFor(String roomId, String account) =>
      _plugin.cancel(id: ringNotificationId(roomId, account: account));

  @override
  Future<NotificationTarget?> launchTarget() async => decodeTarget(await launchPayload());

  @override
  Future<List<String>> showing() => showingFor(Accounts.first);

  /// [showing], [account]'s.
  Future<List<String>> showingFor(String account) async {
    try {
      final active = await _plugin.getActiveNotifications();
      return [
        for (final n in active)
          if (decodeTarget(n.payload) case final target?
              when payloadAccount(n.payload) == account && target.room != summaryRoom)
            target.room,
      ];
    } catch (_) {
      // Not every platform can list them.
      return const [];
    }
  }

  /// Also clears notifications another isolate (a background check) showed.
  @override
  Future<void> clear(String roomId) => clearFor(roomId, Accounts.first);

  /// [clear], [account]'s.
  Future<void> clearFor(String roomId, String account) async {
    _pacer.drop(_recentKey(roomId, account));
    _recent.remove(_recentKey(roomId, account));
    _counts.remove(_recentKey(roomId, account));
    _firstPayload.remove(_recentKey(roomId, account));
    await _plugin.cancel(id: notificationId(roomId, account: account));
    await _clearSummary(account);
  }

  static String _recentKey(String roomId, String account) => '$account $roomId';

  /// Whether [n] alerts, as its cadence says. A background check is a new
  /// run each time: what's showing it asks the system, and how busy the
  /// conversation's been it keeps on the device.
  Future<bool> _alerts(MessageNotification n, String key, String account) async {
    final everyOne = (n.highlight || n.cadence == NotifyCadence.everyMessage) && n.talking != true;
    var showing = _counts.containsKey(key);
    SharedPreferences? prefs;
    if (!_cadence.knows(key)) {
      try {
        if (!showing && (Platform.isAndroid || Platform.isIOS)) {
          final id = notificationId(n.roomId, account: account);
          for (final active in await _plugin.getActiveNotifications()) {
            if (active.id != id) continue;
            showing = true;
            // Where its stack began, for tapping it to open there.
            if (active.payload case final payload?) _firstPayload.putIfAbsent(key, () => payload);
          }
        }
        if (!everyOne) {
          prefs = await SharedPreferences.getInstance();
          _cadence.recall(key, prefs.getString('$_cadencePrefix$key'));
        }
      } catch (e) {
        debugPrint('notification cadence: $e');
      }
    }
    // Found in the background while we're at another device: quiet, if chosen.
    final elsewhere = n.activeElsewhereMs?.toInt();
    final atComputer = elsewhere != null && QuietWhileActive.quiets(await QuietWhileActive.load(), elsewhere);
    final alert =
        _cadence.alerts(key, n.cadence, showing: showing, mention: n.highlight, talking: n.talking ?? false) &&
        !atComputer;
    if (!everyOne) {
      try {
        prefs ??= await SharedPreferences.getInstance();
        if (_cadence.remember(key) case final saved?) await prefs.setString('$_cadencePrefix$key', saved);
      } catch (e) {
        debugPrint('notification cadence: $e');
      }
    }
    return alert;
  }

  /// Each conversation's notification's target: its first message since it
  /// went up, the first unread, where tapping it opens.
  final _firstPayload = <String, String>{};

  static const _cadencePrefix = 'notify.cadence.';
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
        draft: Draft(text: reply, mentions: const {}, emotes: const {}, roles: const {}, silent: false),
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
    await loadWords();
    if (!RustLib.instance.initialized) {
      await RustLib.init();
      await useDirs();
    }
    // This isolate's own requests too.
    await startProxy();
    // The account the notification was for.
    final store = SessionStore(payloadAccount(response.payload));
    final client = await store.restore();
    if (client == null) return;
    try {
      if (call case IncomingCall(:final roomId, eventId: final eventId?)) {
        await client.declineRing(roomId: roomId, eventId: eventId);
      } else if (target != null) {
        await answerNotification(client, target, response.actionId, response.input);
        // Answered: Android otherwise leaves it up, spinning, and its
        // messages would stack into the next one again.
        await FlutterLocalNotificationsPlugin().cancel(
          id: notificationId(target.room, account: payloadAccount(response.payload)),
        );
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

/// Reply typed in the notification itself, as Plasma has it.
const inlineReplyAction = 'inline-reply';

/// A ringing call's: answering, which opens Miscord into the call.
const answerCallAction = 'answer';

/// And saying no, which tells the caller.
const declineCallAction = 'decline';

/// iOS's kinds of notification, each with its buttons: a message's Reply
/// (with the text typed) and Mark as read, a call's Decline and Accept.
/// They open Miscord, which does the rest as a tap on the notification
/// would.
const _darwinMessage = 'message';
const _darwinCall = 'call';

final _darwinCategories = [
  DarwinNotificationCategory(
    _darwinMessage,
    actions: [
      DarwinNotificationAction.text(
        replyAction,
        'Reply',
        buttonTitle: 'Send',
        placeholder: 'Message',
        options: {DarwinNotificationActionOption.foreground},
      ),
      DarwinNotificationAction.plain(
        markReadAction,
        words.markAsRead,
        options: {DarwinNotificationActionOption.foreground},
      ),
    ],
  ),
  DarwinNotificationCategory(
    _darwinCall,
    actions: [
      DarwinNotificationAction.plain(
        declineCallAction,
        'Decline',
        options: {DarwinNotificationActionOption.destructive, DarwinNotificationActionOption.foreground},
      ),
      DarwinNotificationAction.plain(answerCallAction, 'Accept', options: {DarwinNotificationActionOption.foreground}),
    ],
  ),
];

/// Android's `Notification.FLAG_INSISTENT`: the sound repeats until it's
/// answered or taken down.
const _insistent = 4;

/// The picture a phone shows for a notification's conversation: for a
/// channel, its server's icon; for a room outside a server, the room's
/// own; failing that, the name's first letters on a colour, so it's never
/// Android's blank stand-in. Null for a DM and an invite, whose picture is
/// the person. [fetch] gets an `mxc://` picture's bytes.
Future<Uint8List?> conversationPicture(
  MessageNotification n,
  RoomPlace place,
  Future<Uint8List?> Function(String mxc) fetch,
) async {
  if (n.isDirect || n.invite) return null;
  if (n.conversationAvatar case final mxc?) {
    try {
      if (await fetch(mxc) case final bytes?) return bytes;
    } catch (_) {}
  }
  final name = place.server ?? n.serverName ?? place.channel ?? n.roomName ?? '#';
  return letterPicture(name);
}

/// [name]'s first letters, white on a colour of its own, as a PNG.
@visibleForTesting
Future<Uint8List?> letterPicture(String name, {int size = 192}) async {
  try {
    final letters = name
        .split(RegExp(r'[\s:]+'))
        .map((w) => w.replaceAll(RegExp(r'^[^\p{L}\p{N}]+', unicode: true), ''))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => String.fromCharCodes(w.runes.take(1)).toUpperCase())
        .join();
    var hash = 0;
    for (final unit in name.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    final s = size.toDouble();
    canvas.drawCircle(ui.Offset(s / 2, s / 2), s / 2, ui.Paint()..color = _letterColors[hash % _letterColors.length]);
    final builder = ui.ParagraphBuilder(ui.ParagraphStyle(textAlign: ui.TextAlign.center, fontSize: s * 0.4))
      ..pushStyle(ui.TextStyle(color: const ui.Color(0xFFFFFFFF), fontWeight: ui.FontWeight.w700))
      ..addText(letters.isEmpty ? '#' : letters);
    final paragraph = builder.build()..layout(ui.ParagraphConstraints(width: s));
    canvas.drawParagraph(paragraph, ui.Offset(0, (s - paragraph.height) / 2));
    final image = await recorder.endRecording().toImage(size, size);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return png?.buffer.asUint8List();
  } catch (e) {
    debugPrint('notification picture: $e');
    return null;
  }
}

/// Colours a letter picture may be, deep enough for white letters.
const _letterColors = [
  ui.Color(0xFF5865F2),
  ui.Color(0xFF3BA55C),
  ui.Color(0xFFED4245),
  ui.Color(0xFFEB459E),
  ui.Color(0xFFFAA61A),
  ui.Color(0xFF9B59B6),
  ui.Color(0xFF1ABC9C),
  ui.Color(0xFFE67E22),
];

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

final _Channel _direct = (
  id: 'direct',
  name: words.directMessages,
  description: words.messagesSentJustToYou,
  importance: Importance.high,
);
final _Channel _mentions = (
  id: 'mentions',
  name: 'Mentions',
  description: words.messagesThatMentionYouOrYour,
  importance: Importance.high,
);
final _Channel _vip = (
  id: 'vip',
  name: 'VIPs',
  description: words.peopleAndConversationsYouMadeVips,
  importance: Importance.max,
);
final _Channel _messages = (
  id: 'messages',
  name: 'Messages',
  description: words.otherMessagesInChannelsSetTo,
  importance: Importance.defaultImportance,
);
final _Channel _events = (
  id: 'events',
  name: words.eventReminders,
  description: words.eventsYoureGoingToOrInterested,
  importance: Importance.high,
);
final _Channel _calls = (
  id: 'calls',
  name: 'Calls',
  description: words.someoneCallingYouWhileMiscordIs,
  importance: Importance.max,
);
final _Channel _invites = (
  id: 'invites',
  name: 'Invites',
  description: words.invitationsToServersChannelsAndConversations,
  importance: Importance.defaultImportance,
);

/// The channel and server names of [roomId] in [list], for its
/// notification.
RoomPlace placeIn(ServerList? list, String roomId) {
  for (final s in list?.servers ?? const <Server>[]) {
    for (final ch in [...s.channels, ...s.categories.expand((c) => c.channels)]) {
      if (ch.roomId == roomId) return (channel: ch.name, server: s.name);
    }
  }
  return (channel: null, server: null);
}

/// The rooms in [list] whose notifications should stay up: unread ones,
/// and invites until they're answered.
Set<String> roomsStillUnread(ServerList list) {
  bool unread(Unread u) => u.notifications > BigInt.zero || u.highlights > BigInt.zero || u.hasUnread;
  return {
    for (final s in list.servers)
      for (final ch in [...s.channels, ...s.categories.expand((c) => c.channels)])
        if (unread(ch.unread)) ch.roomId,
    for (final r in [...list.directMessages, ...list.orphans])
      if (unread(r.unread)) r.roomId,
    for (final i in list.invites) i.roomId,
  };
}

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
