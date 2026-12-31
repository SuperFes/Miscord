import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/background_accounts.dart';
import 'package:miscord/src/notification_hub.dart';
import 'package:miscord/src/notifications.dart';
import 'package:miscord/src/rust/api/calls.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/session_store.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/account_switcher.dart';
import 'package:miscord/src/widgets/user_panel.dart';

import 'screenshots/fake_client.dart';

MessageNotification _n(String room) => MessageNotification(
  roomId: room,
  eventId: r'$e',
  senderId: '@kai:example.org',
  senderName: 'Kai',
  isDirect: false,
  body: 'hi',
  highlight: false,
  invite: false,
  timestamp: BigInt.one,
  threadRoot: r'$t',
);

class _Reading extends FakeClient {
  final read = <String>[];

  @override
  Future<void> markRead({required String roomId}) async => read.add(roomId);
}

void main() {
  group('a notification says whose it is', () {
    test('in its payload, older ones being the first account\'s', () {
      final payload = encodeTarget(_n('!a'), account: 'b2');
      expect(decodeTarget(payload), (room: '!a', event: r'$e', thread: r'$t'));
      expect(payloadAccount(payload), 'b2');
      expect(payloadAccount(encodeTarget(_n('!a'))), Accounts.first);
      expect(payloadAccount('!a\n\$e\n'), Accounts.first, reason: 'from before there could be more');

      const call = IncomingCall(
        roomId: '!a',
        eventId: r'$r',
        caller: '@kai:example.org',
        vip: false,
        untilMs: 5,
        video: false,
      );
      final ring = encodeRing(call, account: 'b2');
      expect(decodeRing(ring)?.roomId, '!a');
      expect(payloadAccount(ring), 'b2');
      expect(decodeTarget(ring), isNull);
    });

    test('and two accounts in one room have a notification each; the first\'s is as it was', () {
      expect(notificationId('!a'), '!a'.hashCode & 0x7fffffff);
      expect(notificationId('!a', account: 'b2'), isNot(notificationId('!a')));
      expect(ringNotificationId('!a', account: 'b2'), isNot(ringNotificationId('!a')));
    });
  });

  group('the hub', () {
    late List<String> opened;
    late _Reading other;
    late NotificationHub hub;
    setUp(() {
      opened = [];
      other = _Reading();
      hub = NotificationHub(
        open: opened.add,
        clientFor: (account) => account == 'b2' ? other : null,
        labelFor: (_) => null,
      );
    });

    test('the open account\'s answers go to its home screen', () async {
      final tapped = <String>[];
      final read = <String>[];
      await hub.homeNotifier(Accounts.first)(onOpen: (t) => tapped.add(t.room), onMarkRead: (t) => read.add(t.room));
      hub.answerOpen((room: '!a', event: null, thread: null), Accounts.first);
      hub.answerMarkRead((room: '!b', event: null, thread: null), Accounts.first);
      expect(tapped, ['!a']);
      expect(read, ['!b']);
      expect(opened, isEmpty);
    });

    test('another\'s opens it, and its home screen gets what was tapped once it\'s up', () async {
      final tapped = <String>[];
      await hub.homeNotifier(Accounts.first)(onOpen: (t) => tapped.add(t.room));
      hub.answerOpen((room: '!x', event: null, thread: null), 'b2');
      expect(opened, ['b2']);
      expect(tapped, isEmpty, reason: 'not the open account\'s to open');
      expect(hub.takeWaiting('b2')?.room, '!x');
      expect(hub.takeWaiting('b2'), isNull, reason: 'once');
    });

    test('another\'s Mark as read is done with its own client, without opening it', () async {
      await hub.homeNotifier(Accounts.first)(onOpen: (_) {}, onMarkRead: (_) => fail('not the open one\'s'));
      hub.answerMarkRead((room: '!x', event: null, thread: null), 'b2');
      await pumpEventQueue();
      expect(other.read, ['!x']);
      expect(opened, isEmpty);
    });

    test('a home screen gone, a tap waits for the next rather than reaching it', () async {
      await hub.homeNotifier(Accounts.first)(onOpen: (_) => fail('gone'));
      hub.closed(Accounts.first);
      hub.answerOpen((room: '!a', event: null, thread: null), Accounts.first);
      expect(opened, [Accounts.first]);
      expect(hub.takeWaiting(Accounts.first)?.room, '!a');
    });
  });

  test('what\'s waiting in an account: its badge count, and whether anything\'s unread', () async {
    final list = await FakeClient().watchServers().first;
    final waiting = waitingIn(list);
    expect(waiting.mentions, greaterThan(0));
    expect(waiting.unread, isTrue);
    expect(
      waitingIn(
        const ServerList(
          servers: [],
          orphans: [],
          directMessages: [],
          closedDirectMessages: [],
          pinnedDms: [],
          friends: [],
          invites: [],
          appChats: [],
        ),
      ),
      Waiting.none,
    );
  });

  group('the badges', () {
    Widget app(Widget child) => MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(
        body: Align(alignment: Alignment.bottomCenter, child: child),
      ),
    );

    testWidgets('the switcher marks each other account: a count of mentions, or a dot', (tester) async {
      await tester.pumpWidget(
        app(
          AccountList(
            choices: AccountChoices(
              current: '',
              accounts: const [
                AccountInfo(id: '', userId: '@me:example.org'),
                AccountInfo(id: 'b2', userId: '@me:work.example'),
                AccountInfo(id: 'c3', userId: '@me:play.example'),
                AccountInfo(id: 'd4', userId: '@me:quiet.example'),
              ],
              waiting: const {
                '': Waiting(mentions: 9),
                'b2': Waiting(mentions: 3, unread: true),
                'c3': Waiting(unread: true),
              },
              onSwitch: (_) {},
              onAdd: () {},
            ),
          ),
        ),
      );
      Finder badgeOf(String id, String key) =>
          find.descendant(of: find.byKey(ValueKey('account-$id')), matching: find.byKey(ValueKey(key)));
      expect(badgeOf('', 'waiting-mentions'), findsNothing, reason: 'the open one is ticked instead');
      expect(badgeOf('b2', 'waiting-mentions'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(badgeOf('c3', 'waiting-unread'), findsOneWidget);
      expect(badgeOf('d4', 'waiting-unread'), findsNothing);
      expect(badgeOf('d4', 'waiting-mentions'), findsNothing);
    });

    test('the others\' totals leave the open one out', () {
      final choices = AccountChoices(
        current: '',
        accounts: const [],
        waiting: const {
          '': Waiting(mentions: 9, unread: true),
          'b2': Waiting(mentions: 3),
          'c3': Waiting(unread: true),
        },
        onSwitch: (_) {},
        onAdd: () {},
      );
      expect(choices.othersMentions, 3);
      expect(choices.othersUnread, isTrue);
    });

    testWidgets('the profile box shows the others\' on your avatar', (tester) async {
      Widget panel(Waiting waiting) => app(
        UserPanel(
          userId: '@me:example.org',
          profile: const Profile(userId: '@me:example.org', displayName: 'Me'),
          verified: true,
          onVerify: () {},
          onLogout: () {},
          othersWaiting: waiting,
        ),
      );
      await tester.pumpWidget(panel(Waiting.none));
      expect(find.byType(WaitingBadge), findsNothing);
      await tester.pumpWidget(panel(const Waiting(mentions: 4)));
      expect(find.text('4'), findsOneWidget);
      await tester.pumpWidget(panel(const Waiting(unread: true)));
      expect(find.byKey(const ValueKey('waiting-unread')), findsOneWidget);
    });
  });

  test('a background check inside the open app leaves the app\'s tap handler be', () async {
    // The app's notifier has initialized the plugin with its handler: a
    // check run in the same isolate (a push while the app's up) doesn't
    // initialize it again, which would replace that handler with its own.
    SystemNotifier.answering = true;
    addTearDown(() => SystemNotifier.answering = false);
    final notifier = await SystemNotifier.create(onOpen: (_) {}, askPermission: false, takeTaps: false);
    expect(notifier, isNotNull);
  });
}
