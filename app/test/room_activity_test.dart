import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/timeline/room_activity.dart';

TimelineEntry _event(EntryContent content) => TimelineEntry.event(
  EventEntry(
    id: const ItemId.event(r'$x'),
    sender: '@a:x',
    timestampMs: BigInt.zero,
    isOwn: false,
    viewOnce: false,
    editable: false,
    canReply: true,
    highlighted: false,
    content: content,
    reactions: const [],
    sendState: const SendState.sent(),
    readBy: const [],
    playing: const [],
  ),
);

final _said = _event(const EntryContent.text(body: 'hi', emote: false, notice: false, edited: false, emojiOnly: false));
final _changed = _event(const EntryContent.notice(text: 'Abuse Management changed the settings'));
TimelineEntry _day() => TimelineEntry.dateDivider(timestampMs: BigInt.zero);

void main() {
  test('the room\'s activity, and days with only that, stay out of the conversation', () {
    final entries = [_day(), _changed, _changed, _day(), _changed, _said, _changed, _day(), _changed];
    expect(hiddenFromConversation(entries), {0, 1, 2, 4, 6, 7, 8});
  });

  test('a day with something said keeps its divider', () {
    expect(hiddenFromConversation([_day(), _said, _day(), _said]), isEmpty);
  });
}
