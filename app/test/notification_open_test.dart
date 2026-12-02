import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/clock.dart';
import 'package:miscord/src/notifications.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/rust/api/timeline.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/room_view.dart';
import 'package:miscord/src/timeline/threads.dart';

import 'screenshots/fake_client.dart';

class _Notifier implements Notifier {
  _Notifier(this.launch);

  final NotificationTarget? launch;

  @override
  Future<void> show(MessageNotification n, RoomPlace place, {Uint8List? avatar}) async {}

  @override
  Future<NotificationTarget?> launchTarget() async => launch;

  @override
  Future<List<String>> showing() async => const [];

  @override
  Future<void> clear(String roomId) async {}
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
        notifications: ({required onOpen, onMarkRead, onReply}) async {
          open = onOpen;
          markRead?.call(onMarkRead);
          return _Notifier(launch);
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

  testWidgets('a notification\'s Mark as read marks its room read', (tester) async {
    final client = _ReadingClient();
    ValueChanged<NotificationTarget>? markRead;
    await _home(tester, client: client, markRead: (m) => markRead = m);
    markRead!((room: '!miscord', event: r'$e', thread: null));
    await tester.pump();
    expect(client.read, ['!miscord']);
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
}
