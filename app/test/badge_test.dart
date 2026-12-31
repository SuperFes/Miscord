import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/badge.dart';
import 'package:miscord/src/rust/api/types.dart';

Unread _unread(int notifications, int highlights) => Unread(
  notifications: BigInt.from(notifications),
  highlights: BigInt.from(highlights),
  hasUnread: notifications > 0,
);

RoomSummary _room(String id, Unread unread) =>
    RoomSummary(roomId: id, unread: unread, notify: NotifyLevel.all, memberCount: BigInt.two, pinned: false);

void main() {
  test('the badge counts mentions, DM messages and invites, as Discord does', () {
    final list = ServerList(
      servers: const [],
      // A group room's ordinary messages don't count, its mentions do.
      orphans: [_room('!group', _unread(9, 1))],
      directMessages: [
        _room('!dm', _unread(3, 0)),
        _room('!quiet', _unread(0, 0)),
        // Muted: the list shows no count for it, so neither does the badge.
        RoomSummary(
          roomId: '!muted',
          unread: _unread(4, 0),
          notify: NotifyLevel.mute,
          memberCount: BigInt.two,
          pinned: false,
        ),
      ],
      closedDirectMessages: const [],
      pinnedDms: const [],
      friends: const [],
      invites: const [
        Invite(
          roomId: '!invite',
          isServer: false,
          isDirect: false,
          request: false,
          friendRequest: false,
          filtered: false,
        ),
        Invite(roomId: '!spam', isServer: false, isDirect: true, request: true, friendRequest: false, filtered: false),
      ],
      appChats: const [],
    );
    expect(badgeCount(list), 1 + 3 + 1);
  });

  test('the taskbar badge is a red circle with the count, see-through around it', () async {
    final rgba = await badgePixels(3, badgeSize);
    expect(rgba.length, badgeSize * badgeSize * 4);
    int at(int x, int y, int channel) => rgba[(y * badgeSize + x) * 4 + channel];
    expect(at(0, 0, 3), 0, reason: 'a corner, outside the circle');
    // Just inside the edge, clear of the number: red.
    expect((at(3, badgeSize ~/ 2, 0), at(3, badgeSize ~/ 2, 1), at(3, badgeSize ~/ 2, 3)), (0xF2, 0x3F, 0xFF));
  });
}
