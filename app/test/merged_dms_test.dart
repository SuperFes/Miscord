import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/session_store.dart';
import 'package:miscord/src/widgets/home_list.dart';

RoomSummary _dm(String id, int at, {bool pinned = false}) => RoomSummary(
  roomId: id,
  unread: Unread(notifications: BigInt.zero, highlights: BigInt.zero, hasUnread: false),
  notify: NotifyLevel.all,
  lastMessage: LastMessage(senderId: '@x:y', senderName: 'X', body: '', timestamp: BigInt.from(at), own: false),
  memberCount: BigInt.two,
  pinned: pinned,
);

void main() {
  test('other accounts\' DMs go in by time, below ours that are pinned', () {
    const work = AccountInfo(id: 'w', userId: '@sam:work');
    final ours = [_dm('!pin', 1, pinned: true), _dm('!a', 50), _dm('!b', 10)];
    final merged = mergeDms(ours, [(account: work, room: _dm('!w1', 30)), (account: work, room: _dm('!w2', 99))]);
    String id(Object e) => e is RoomSummary ? e.roomId : (e as OtherDm).room.roomId;
    expect(merged.map(id), ['!pin', '!w2', '!a', '!w1', '!b']);
    expect(mergeDms(ours, const []), same(ours), reason: 'off, nothing changes');
  });
}
