import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/clock.dart';
import 'package:miscord/src/last_place.dart';
import 'package:miscord/src/timeline/message_list.dart' show ReadingPosition;
import 'package:miscord/src/notifications.dart';
import 'package:miscord/src/session_store.dart' show Accounts;
import 'package:miscord/src/rust/api/calls.dart';
import 'package:miscord/src/rust/api/client.dart' show CatchingUp;
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/rust/api/timeline.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/room_view.dart';
import 'package:miscord/src/timeline/threads.dart';

import 'screenshots/fake_client.dart';

class _Notifier implements Notifier {
  _Notifier(this.launch, {this.launched, this.rings = const [], this.launchDelay = Duration.zero});

  final NotificationTarget? launch;

  /// How long the system takes to say which notification launched us.
  final Duration launchDelay;
  final RingResponse? launched;
  final List<IncomingCall> rings;
  final stopped = <String>[];
  final shown = <MessageNotification>[];
  final rang = <(String, String, String?)>[];

  @override
  @override
  Future<void> ring(IncomingCall call, String callerName, {String? place, bool quiet = false}) async =>
      rang.add((call.roomId, callerName, place));

  @override
  Future<void> show(MessageNotification n, RoomPlace place, {Uint8List? avatar, Uint8List? picture}) async =>
      shown.add(n);

  @override
  Future<bool> scheduleReminders(List<ScheduledReminder> reminders) async => false;

  @override
  Future<NotificationTarget?> launchTarget() async {
    await Future<void>.delayed(launchDelay);
    return launch;
  }

  @override
  Future<List<String>> showing() async => const [];

  @override
  Future<void> clear(String roomId) async {}

  @override
  Future<void> catchingUp(CatchingUp c) async {}

  @override
  Future<List<IncomingCall>> ringing() async => rings;

  @override
  Future<RingResponse?> launchRing() async => launched;

  @override
  Future<void> stopRinging(String roomId) async => stopped.add(roomId);
}

MessageNotification _n({String? event, String? thread}) => MessageNotification(
  roomId: '!miscord',
  eventId: event,
  senderId: '@kai:example.org',
  senderName: 'Kai',
  isDirect: false,
  body: 'hi',
  highlight: false,
  invite: false,
  timestamp: BigInt.one,
  threadRoot: thread,
);

/// Notes the rooms marked read, and what's sent where.
class _ReadingClient extends FakeClient {
  final read = <String>[];
  final sent = <String>[];

  @override
  Future<void> markRead({required String roomId}) async => read.add(roomId);

  @override
  Future<RoomTimeline> openTimeline({required String roomId, required TimelineKind kind, String? thread}) async =>
      _Sending(sent, '$roomId${thread == null ? '' : ' in $thread'}');
}

/// Sends what it's given as notifications, and rings as set.
class _Notifying extends _ReadingClient {
  final notifications = StreamController<MessageNotification>.broadcast();
  final ringing = StreamController<List<IncomingCall>>.broadcast();

  @override
  Stream<MessageNotification> watchNotifications() => notifications.stream;

  @override
  Stream<List<IncomingCall>> watchRings() => ringing.stream;
}

/// Brings its DMs first and its servers after, as a list catching up does.
class _Catching extends FakeClient {
  final lists = StreamController<ServerList>.broadcast();

  @override
  Stream<ServerList> watchServers() async* {
    yield ServerList(
      servers: const [],
      orphans: sampleServers.orphans,
      directMessages: sampleServers.directMessages,
      closedDirectMessages: sampleServers.closedDirectMessages,
      pinnedDms: sampleServers.pinnedDms,
      invites: sampleServers.invites,
      friends: sampleServers.friends,
      appChats: const [],
    );
    yield* lists.stream;
  }
}

class _Sending extends FakeTimeline {
  _Sending(this.sent, this.where) : super(const []);

  final List<String> sent;
  final String where;

  @override
  Future<void> send({required Draft draft, String? replyTo}) async => sent.add('$where: ${draft.text}');
}

Future<ValueChanged<NotificationTarget>> _home(
  WidgetTester tester, {
  NotificationTarget? launch,
  FakeClient? client,
  void Function(ValueChanged<NotificationTarget>? markRead)? markRead,
  _Notifier? notifier,
  PlaceStore? places,
}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late ValueChanged<NotificationTarget> open;
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
      home: HomeScreen(
        client: client ?? FakeClient(),
        media: FixtureMedia(),
        onSessionChanged: () {},
        onLogout: () {},
        places: places,
        notifications: ({required onOpen, onMarkRead, onReply, onRing}) async {
          open = onOpen;
          markRead?.call(onMarkRead);
          return notifier ?? _Notifier(launch);
        },
      ),
    ),
  );
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  return open;
}

void main() {
  test('a notification goes once its room is seen unread and read again, not while the list catches up', () {
    var now = DateTime(2026, 12, 2, 12);
    final previous = clock;
    clock = () => now;
    addTearDown(() => clock = previous);
    final shown = ShownNotifications()..shown('!a');
    expect(shown.read({}), isEmpty, reason: 'the list hasn\'t caught up on the message yet');
    expect(shown.read({'!a'}), isEmpty);
    expect(shown.read({}), ['!a'], reason: 'read since, here or elsewhere');
    expect(shown.isEmpty, isTrue);

    shown.shown('!b');
    now = now.add(const Duration(minutes: 1));
    expect(shown.read({}), isEmpty);
    now = now.add(ShownNotifications.grace);
    expect(shown.read({}), ['!b'], reason: 'never seen unread: read too quickly to see');

    shown
      ..shown('!c')
      ..read({'!c'})
      ..shown('!c');
    expect(shown.read({}), isEmpty, reason: 'a new message starts over');
  });

  test('a payload carries the room, message and thread', () {
    expect(decodeTarget(encodeTarget(_n(event: r'$e', thread: r'$t'))), (
      room: '!miscord',
      event: r'$e',
      thread: r'$t',
    ));
    expect(decodeTarget(encodeTarget(_n(event: r'$e'))), (room: '!miscord', event: r'$e', thread: null));
    expect(decodeTarget('!old'), (room: '!old', event: null, thread: null), reason: 'from before threads');
    expect(decodeTarget(''), isNull);
  });

  test('a ring\'s payload carries its room, event, caller and end, and is no message\'s', () {
    const call = IncomingCall(
      roomId: '!dm1',
      caller: '@kai:example.org',
      eventId: r'$ring',
      vip: false,
      untilMs: 1234,
      video: false,
    );
    expect(decodeRing(encodeRing(call)), call);
    const old = IncomingCall(roomId: '!dm1', caller: '@kai:example.org', vip: false, untilMs: 1234, video: false);
    expect(decodeRing(encodeRing(old)), old, reason: 'the older form has no event');
    expect(decodeTarget(encodeRing(call)), isNull);
    expect(decodeRing(encodeTarget(_n())), isNull);
    const video = IncomingCall(roomId: '!dm1', caller: '@kai:example.org', vip: false, untilMs: 1234, video: true);
    expect(decodeRing(encodeRing(video)), video, reason: 'a video call answers with the camera on');
    expect(decodeRing('ring\n!dm1\n\n@kai:example.org\n1234\nb2'), old, reason: 'from before video calls');
    expect(ringNotificationId('!dm1'), isNot(notificationId('!dm1')));
  });

  const ring = IncomingCall(
    roomId: '!dm1',
    caller: '@kai:example.org',
    eventId: r'$ring',
    vip: false,
    untilMs: 1234,
    video: false,
  );

  testWidgets('a ring that launched the app rings on in it, in its DM', (tester) async {
    final client = FakeClient();
    final notifier = _Notifier(null, launched: (call: ring, action: RingAction.open), rings: const [ring]);
    await _home(tester, client: client, notifier: notifier);
    expect(client.restoredRings, [ring]);
    expect(notifier.stopped, contains('!dm1'));
    expect(tester.widget<RoomView>(find.byType(RoomView)).roomId, '!dm1');
  });

  testWidgets('a ring\'s Decline tells the caller', (tester) async {
    final client = FakeClient();
    await _home(
      tester,
      client: client,
      notifier: _Notifier(null, launched: (call: ring, action: RingAction.decline)),
    );
    expect(client.declinedRings, [('!dm1', r'$ring')]);
    expect(client.restoredRings, isEmpty);
  });

  testWidgets('rings put up while closed ring on once Miscord opens', (tester) async {
    final client = FakeClient();
    final notifier = _Notifier(null, rings: const [ring]);
    await _home(tester, client: client, notifier: notifier);
    expect(client.restoredRings, [ring]);
    expect(notifier.stopped, ['!dm1']);
  });

  testWidgets('a thread reply\'s notification opens the thread', (tester) async {
    final open = await _home(tester);
    open((room: '!miscord', event: r'$reply', thread: r'$t1'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(tester.widget<RoomView>(find.byType(RoomView)).roomId, '!miscord');
    expect(find.byType(ThreadPanel), findsOneWidget);
  });

  testWidgets('a channel message\'s notification opens the channel', (tester) async {
    final open = await _home(tester);
    open((room: '!general', event: r'$msg', thread: null));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(tester.widget<RoomView>(find.byType(RoomView)).roomId, '!general');
    expect(find.byType(ThreadPanel), findsNothing);
  });

  testWidgets('Android\'s bundle of notifications opens what\'s unread, not one of them', (tester) async {
    final open = await _home(tester);
    final target = decodeTarget(summaryPayload(Accounts.first))!;
    expect(payloadAccount(summaryPayload('b2')), 'b2');
    open(target);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byKey(const ValueKey('unreads')), findsOneWidget);
    expect(find.byType(RoomView), findsNothing);
  });

  testWidgets('a notification\'s Mark as read marks its room read', (tester) async {
    final client = _ReadingClient();
    ValueChanged<NotificationTarget>? markRead;
    await _home(tester, client: client, markRead: (m) => markRead = m);
    markRead!((room: '!miscord', event: r'$e', thread: null));
    await tester.pump();
    expect(client.read, ['!miscord']);
  });

  for (final delay in [Duration.zero, const Duration(milliseconds: 300)]) {
    testWidgets('a notification that launched the app opens its room, not where we were last '
        '(the launch told ${delay.inMilliseconds}ms in)', (tester) async {
      await _home(
        tester,
        places: _Places((server: null, room: '!dm1', view: PlaceView.room, chat: true)),
        notifier: _Notifier((room: '!general', event: r'$msg', thread: null), launchDelay: delay),
      );
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(tester.widget<RoomView>(find.byType(RoomView)).roomId, '!general');
    });
  }

  testWidgets('a notification that launched the app waits for its room, if the list comes in without it first, '
      'rather than going where we were last', (tester) async {
    final client = _Catching();
    await _home(
      tester,
      client: client,
      places: _Places((server: null, room: '!dm1', view: PlaceView.room, chat: true)),
      notifier: _Notifier((room: '!general', event: r'$msg', thread: null)),
    );
    client.lists.add(sampleServers);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(tester.widget<RoomView>(find.byType(RoomView)).roomId, '!general');
  });

  testWidgets('a notification tapped with a page open over the app, such as settings, opens its room in sight', (
    tester,
  ) async {
    final open = await _home(tester);
    final home = tester.element(find.byType(HomeScreen));
    unawaited(
      Navigator.of(home).push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('Some settings')))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Some settings'), findsOneWidget);
    open((room: '!general', event: r'$msg', thread: null));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Some settings'), findsNothing);
    expect(tester.widget<RoomView>(find.byType(RoomView)).roomId, '!general');
  });

  testWidgets('a thread reply that launched the app opens the thread', (tester) async {
    await _home(tester, launch: (room: '!miscord', event: r'$reply', thread: r'$t1'));
    expect(find.byType(ThreadPanel), findsOneWidget);
  });

  test('a notification\'s Reply sends what was typed, in the thread if there is one, and reads the room', () async {
    final client = _ReadingClient();
    await answerNotification(client, (room: '!miscord', event: r'$e', thread: r'$t'), replyAction, ' on my way ');
    await answerNotification(client, (room: '!dm1', event: null, thread: null), replyAction, '   ');
    await answerNotification(client, (room: '!dm1', event: null, thread: null), markReadAction, null);
    expect(client.sent, [r'!miscord in $t: on my way']);
    expect(client.read, ['!miscord', '!dm1', '!dm1']);
  });

  for (final busy in [false, true]) {
    testWidgets(busy ? 'Do Not Disturb puts up no notifications' : 'a message puts up a notification', (tester) async {
      final client = _Notifying()..presenceStatusValue = busy ? PresenceStatus.busy : PresenceStatus.online;
      final notifier = _Notifier(null);
      await _home(tester, client: client, notifier: notifier);
      client.notifications.add(_n());
      await tester.pump(const Duration(milliseconds: 200));
      // Its picture is drawn for real, outside the test's clock.
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump();
      expect(notifier.shown, hasLength(busy ? 0 : 1));
    });
  }

  testWidgets('a desktop call rings in a notification while Miscord isn\'t in front, gone with the ring', (
    tester,
  ) async {
    final client = _Notifying();
    final notifier = _Notifier(null);
    await _home(tester, client: client, notifier: notifier);
    const call = IncomingCall(
      roomId: '!dm1',
      caller: '@kai:example.org',
      eventId: r'$ring',
      vip: false,
      untilMs: 99999999999999,
      video: false,
    );
    client.ringing.add(const [call]);
    await tester.pump(const Duration(milliseconds: 200));
    expect(notifier.rang, isEmpty, reason: 'in front, the incoming call card is enough');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(const Duration(milliseconds: 200));
    expect(notifier.rang.single.$1, '!dm1');

    client.ringing.add(const []);
    await tester.pump(const Duration(milliseconds: 200));
    expect(notifier.stopped, contains('!dm1'));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
  });
}

/// Where we were last time, kept in memory.
class _Places implements PlaceStore {
  _Places(this.place);

  Place? place;

  @override
  Future<Place?> load() async => place;

  @override
  Future<void> save(Place place) async => this.place = place;

  @override
  Future<Map<String, ReadingPosition>> loadPositions() async => {};

  @override
  Future<void> savePositions(Map<String, ReadingPosition> positions) async {}

  @override
  Future<List<String>> loadRecent() async => const [];

  @override
  Future<void> saveRecent(List<String> recent) async {}
}
