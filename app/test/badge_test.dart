import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/badge.dart';
import 'package:miscord/src/rust/api/types.dart';

Unread _unread(int notifications, int highlights) => Unread(
  notifications: BigInt.from(notifications),
  highlights: BigInt.from(highlights),
  hasUnread: notifications > 0,
);

RoomSummary _room(String id, Unread unread) =>
    RoomSummary(roomId: id, unread: unread, notify: NotifyLevel.all, memberCount: BigInt.two);

void main() {
  test('the badge counts mentions, DM messages and invites, as Discord does', () {
    final list = ServerList(
      servers: const [],
      // A group room's ordinary messages don't count, its mentions do.
      orphans: [_room('!group', _unread(9, 1))],
      directMessages: [_room('!dm', _unread(3, 0)), _room('!quiet', _unread(0, 0))],
      closedDirectMessages: const [],
      invites: const [Invite(roomId: '!invite', isServer: false, isDirect: false)],
    );
    expect(badgeCount(list), 1 + 3 + 1);
  });
}
