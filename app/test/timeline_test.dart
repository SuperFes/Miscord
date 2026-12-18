import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/timeline/timeline_controller.dart';

TimelineEntry _msg(String id, {String sender = '@a:x', int minute = 0, ReplyPreview? reply, EntryContent? content}) =>
    TimelineEntry.event(
      EventEntry(
        id: ItemId.event(id),
        sender: sender,
        timestampMs: BigInt.from(minute * 60 * 1000),
        isOwn: false,
        viewOnce: false,
        editable: false,
        canReply: true,
        highlighted: false,
        content: content ?? EntryContent.text(body: id, emote: false, notice: false, edited: false, emojiOnly: false),
        reactions: const [],
        replyTo: reply,
        thread: null,
        sendState: const SendState.sent(),
        readBy: const [],
        playing: const [],
      ),
    );

List<String> _ids(List<TimelineEntry> entries) => [
  for (final e in entries)
    switch (e) {
      TimelineEntry_Event(:final field0) => switch (field0.id) {
        ItemId_Event(:final field0) => field0,
        ItemId_Transaction(:final field0) => field0,
      },
      _ => '-',
    },
];

void main() {
  group('applyDiffs', () {
    test('handles every diff kind in order', () {
      final list = <TimelineEntry>[];
      applyDiffs(list, [
        TimelineDiff.reset(values: [_msg('b'), _msg('c')]),
        TimelineDiff.pushFront(value: _msg('a')),
        TimelineDiff.pushBack(value: _msg('d')),
        TimelineDiff.insert(index: 2, value: _msg('x')),
        TimelineDiff.set_(index: 2, value: _msg('y')),
        TimelineDiff.append(values: [_msg('e'), _msg('f')]),
      ]);
      expect(_ids(list), ['a', 'b', 'y', 'c', 'd', 'e', 'f']);

      applyDiffs(list, [
        const TimelineDiff.remove(index: 2),
        const TimelineDiff.popFront(),
        const TimelineDiff.popBack(),
        const TimelineDiff.truncate(length: 2),
      ]);
      expect(_ids(list), ['b', 'c']);

      applyDiffs(list, [const TimelineDiff.clear()]);
      expect(list, isEmpty);
    });
  });

  group('continuesGroup', () {
    test('same sender within the window groups', () {
      expect(continuesGroup(_msg('1', minute: 0), _msg('2', minute: 6)), isTrue);
    });

    test('a gap, another sender, a reply, or a system line starts a new group', () {
      expect(continuesGroup(_msg('1', minute: 0), _msg('2', minute: 8)), isFalse);
      expect(continuesGroup(_msg('1'), _msg('2', sender: '@b:x')), isFalse);
      final reply = ReplyPreview(eventId: '1');
      expect(continuesGroup(_msg('1'), _msg('2', reply: reply)), isFalse);
      expect(
        continuesGroup(_msg('1'), _msg('2', content: const EntryContent.notice(text: 'joined', room: null))),
        isFalse,
      );
    });

    test('date dividers and the first message start a group', () {
      expect(continuesGroup(TimelineEntry.dateDivider(timestampMs: BigInt.zero), _msg('1')), isFalse);
      expect(continuesGroup(null, _msg('1')), isFalse);
    });
  });
}
