import 'package:flutter_local_notifications/flutter_local_notifications.dart' show ByteDataLinuxIcon;

import 'dart:typed_data';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:miscord/src/notification_privacy.dart';
import 'package:miscord/src/notifications.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/channel_list.dart';
import 'package:miscord/src/widgets/notify_menu.dart';

final _none = Unread(notifications: BigInt.zero, highlights: BigInt.zero, hasUnread: false);
final _unread = Unread(notifications: BigInt.one, highlights: BigInt.zero, hasUnread: true);

MessageNotification _message({
  bool direct = false,
  bool invite = false,
  String? roomName = 'general',
  String? serverName,
}) => MessageNotification(
  roomId: '!general:example.org',
  eventId: r'$ev',
  senderId: '@mira:example.org',
  senderName: 'Mira',
  roomName: roomName,
  isDirect: direct,
  body: 'Ship it?',
  highlight: false,
  invite: invite,
  timestamp: BigInt.from(1795842266000),
  serverName: serverName,
);

Channel _channel(String id, {NotifyLevel notify = NotifyLevel.all, Unread? unread}) => Channel(
  roomId: id,
  name: id.substring(1),
  kind: ChannelKind.text,
  joined: true,
  suggested: false,
  via: const [],
  unread: unread ?? _none,
  notify: notify,
  private: false,
  announcement: false,
  nsfw: false,
  stage: false,
);

void main() {
  group('notification text', () {
    test('a channel message names the channel and server', () {
      final t = notificationText(_message(), (channel: 'general', server: 'Nerd Haven'));
      expect((t.title, t.body, t.conversation), ('Mira (#general, Nerd Haven)', 'Ship it?', '#general, Nerd Haven'));
    });

    test('a room outside any server uses its own name, without a #', () {
      final t = notificationText(_message(roomName: 'Book club'), (channel: null, server: null));
      expect(t.title, 'Mira (Book club)');
    });

    test('a background check names the server from the message', () {
      final t = notificationText(_message(serverName: 'Nerd Haven'), (channel: null, server: null));
      expect(t.title, 'Mira (#general, Nerd Haven)');
    });

    test('a DM is just the sender', () {
      final t = notificationText(_message(direct: true, roomName: 'Mira'), (channel: null, server: null));
      expect((t.title, t.conversation), ('Mira', null));
    });

    test('someone asking to join says who and where, and opens who\'s asking', () {
      final n = MessageNotification(
        roomId: '!haven:example.org',
        eventId: r'$knock',
        senderId: '@ava:example.org',
        senderName: 'Ava',
        roomName: 'Nerd Haven',
        isDirect: false,
        body: 'Asks to join',
        highlight: true,
        invite: false,
        timestamp: BigInt.from(1795842266000),
        joinRequest: true,
      );
      final shown = notificationText(n, (channel: null, server: 'Nerd Haven'));
      expect((shown.title, shown.body), ('Nerd Haven', 'Ava asks to join'));
      expect(
        notificationText(n, (channel: null, server: null), content: NotificationContent.sender).body,
        'Ava asks to join',
        reason: 'who is the point of it',
      );
      expect(
        notificationText(n, (channel: null, server: null), content: NotificationContent.nothing).body,
        'Someone asks to join',
      );
      expect(decodeTarget(encodeTarget(n))?.event, joinRequestsEvent);
    });

    test('an invite says who invited you where', () {
      final t = notificationText(_message(invite: true), (channel: null, server: null));
      expect((t.title, t.body), ('general', 'Mira invited you to join'));
    });

    test('kept private: who and where without the words, or only that there\'s something', () {
      const place = (channel: 'general', server: 'Nerd Haven');
      final sender = notificationText(_message(), place, content: NotificationContent.sender);
      expect((sender.title, sender.body), ('Mira (#general, Nerd Haven)', 'New message'));
      final nothing = notificationText(_message(), place, content: NotificationContent.nothing);
      expect((nothing.title, nothing.body, nothing.conversation), ('Miscord', 'New message', null));
      final invite = notificationText(_message(invite: true), place, content: NotificationContent.nothing);
      expect((invite.title, invite.body), ('Miscord', 'New invite'));

      final lines = [(sender: 'Mira', text: 'New message'), (sender: 'Kai', text: 'New message')];
      final stacked = desktopText(_message(), place, lines, count: 3, content: NotificationContent.sender);
      expect((stacked.title, stacked.body), ('#general, Nerd Haven', '3 new messages'));
      final hidden = desktopText(_message(), place, lines, count: 3, content: NotificationContent.nothing);
      expect((hidden.title, hidden.body), ('Miscord', '3 new messages'));
    });

    test('what to give away is kept on this device', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await NotificationPrivacy.load(), const NotificationPrivacy());
      const chosen = NotificationPrivacy(content: NotificationContent.sender, hideOnLockScreen: true);
      await chosen.save();
      expect(await NotificationPrivacy.load(), chosen);
    });
  });

  group('desktop notifications', () {
    test('one message reads as a phone\'s does; more stack under the conversation, who wrote each', () {
      const place = (channel: 'general', server: 'Nerd Haven');
      final one = desktopText(_message(), place, [(sender: 'Mira', text: 'Ship it?')]);
      expect((one.title, one.body), ('Mira (#general, Nerd Haven)', 'Ship it?'));

      final three = desktopText(_message(), place, [
        (sender: 'Mira', text: 'Ship it?'),
        (sender: 'Kai', text: 'yes'),
        (sender: 'Mira', text: 'ok!'),
      ]);
      expect(three.title, '#general, Nerd Haven · 3 new');
      expect(three.body, 'Mira: Ship it?\nKai: yes\nMira: ok!');
    });

    test('a DM\'s lines are just the text; past four, the oldest give way', () {
      final lines = [for (var i = 1; i <= 6; i++) (sender: 'Mira', text: 'm$i')];
      final dm = desktopText(_message(direct: true), (channel: null, server: null), lines, count: 9);
      expect(dm.title, 'Mira · 9 new');
      expect(dm.body, '…\nm3\nm4\nm5\nm6');
    });

    test('markup the notification server would read is escaped', () {
      expect(escapeMarkup('a <b> & c'), 'a &lt;b&gt; &amp; c');
    });

    test('a Windows button carries its action beside the payload; a click, the payload alone', () {
      const payload = '!room\n\$event\n\nfirst';
      expect(windowsResponse(windowsButton(markReadAction, payload)), (action: markReadAction, payload: payload));
      expect(windowsResponse(payload), (action: null, payload: payload));
      expect(decodeTarget(windowsResponse(windowsButton(replyAction, payload)).payload)?.room, '!room');
    });
  });

  testWidgets('a channel\'s notification has its server\'s icon for a picture, letters without one; a DM none', (
    tester,
  ) async {
    final fetched = <String>[];
    Future<Uint8List?> fetch(String mxc) async {
      fetched.add(mxc);
      return Uint8List.fromList([1, 2, 3]);
    }

    final dm = await tester.runAsync(
      () => conversationPicture(_message(direct: true), (channel: null, server: null), fetch),
    );
    expect(dm, isNull, reason: 'the person is the picture');

    final iconed = MessageNotification(
      roomId: '!general',
      senderId: '@mira:example.org',
      senderName: 'Mira',
      isDirect: false,
      body: 'hi',
      highlight: false,
      invite: false,
      timestamp: BigInt.one,
      conversationAvatar: 'mxc://example.org/haven',
    );
    final icon = await tester.runAsync(
      () => conversationPicture(iconed, (channel: 'general', server: 'Nerd Haven'), fetch),
    );
    expect(icon, [1, 2, 3]);
    expect(fetched, ['mxc://example.org/haven']);

    final letters = await tester.runAsync(
      () => conversationPicture(_message(), (channel: 'general', server: 'Nerd Haven'), fetch),
    );
    expect(letters, isNotNull);
    expect(letters!.sublist(1, 4), 'PNG'.codeUnits, reason: 'a drawn picture, never Android\'s blank one');
  });

  test('muted rooms never show as unread', () {
    expect(isUnread(true, _unread, NotifyLevel.all), isTrue);
    expect(isUnread(true, _unread, NotifyLevel.mentions), isTrue);
    expect(isUnread(true, _unread, NotifyLevel.mute), isFalse);
    expect(isUnread(false, _unread, NotifyLevel.all), isFalse);
  });

  testWidgets('right-clicking a channel offers mark read, mute and levels', (tester) async {
    final calls = <String>[];
    final server = Server(
      spaceId: '!s',
      name: 'Rustaceans',
      channels: [
        _channel('!general', unread: _unread),
        _channel('!quiet', notify: NotifyLevel.mute),
      ],
      categories: const [],
      unread: _unread,
      muted: false,
      canManage: false,
      canInvite: false,
      shareable: false,
      joinRequests: 0,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SizedBox(
            width: 300,
            child: ChannelList(
              server: server,
              selected: null,
              onSelect: (_) {},
              activitySelected: false,
              onActivity: () {},
              notify: NotifyActions(
                setLevel: (room, level) => calls.add('level $room ${level.name}'),
                markRead: (room) => calls.add('read $room'),
                setServerLevel: (space, level) => calls.add('server level $space ${level.name}'),
                markServerRead: (space) => calls.add('server read $space'),
                markUnread: (room) => calls.add('unread $room'),
              ),
            ),
          ),
        ),
      ),
    );

    Future<void> menu(String channel) async {
      await tester.tap(find.text(channel), buttons: kSecondaryButton);
      await tester.pumpAndSettle();
    }

    await menu('general');
    expect(find.text('Only @mentions'), findsOneWidget);
    await tester.tap(find.text('Mark as read'));
    await tester.pumpAndSettle();

    await menu('general');
    await tester.tap(find.text('Mute channel'));
    await tester.pumpAndSettle();

    await menu('quiet');
    expect(find.text('Unmute channel'), findsOneWidget);
    await tester.tap(find.text('Only @mentions'));
    await tester.pumpAndSettle();

    // Nothing unread there: it can be flagged unread instead.
    await menu('quiet');
    expect(find.text('Mark as read'), findsNothing);
    await tester.tap(find.text('Mark as unread'));
    await tester.pumpAndSettle();

    expect(calls, ['read !general', 'level !general mute', 'level !quiet mentions', 'unread !quiet']);
  });

  testWidgets('a Linux notification shows the sender\'s avatar as pixels', (tester) async {
    final avatar = File('test/fixtures/avatar0.png').readAsBytesSync();
    final icon = await tester.runAsync(() => linuxIcon(avatar));
    final data = (icon! as ByteDataLinuxIcon).iconData;
    expect((data.width, data.height, data.channels), (96, 96, 4));
    expect(data.data.length, 96 * 96 * 4);
    expect(await tester.runAsync(() => linuxIcon(Uint8List.fromList([1, 2, 3]))), isNull);
  });
}
