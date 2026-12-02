import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/thread_reads.dart';
import 'package:miscord/src/timeline/threads.dart';

const _me = '@me:x';

ThreadEvent _reply(String sender, int ms) =>
    ThreadEvent(eventId: '\$r$ms', sender: sender, timestampMs: BigInt.from(ms), body: 'hi');

Mention _mention(String root, int ms) => Mention(
  read: false,
  message: MessageNotification(
    roomId: '!r',
    eventId: '\$m$ms',
    senderId: '@kai:x',
    senderName: 'Kai',
    isDirect: false,
    body: '@me hi',
    highlight: true,
    invite: false,
    timestamp: BigInt.from(ms),
    threadRoot: root,
  ),
);

/// Thread reads with the channel read at `channel` and threads at `threads`.
Future<ThreadReads> _reads({
  int? channel,
  Map<String, int> threads = const {},
  List<Mention> mentions = const [],
}) async {
  final reads = ThreadReads(
    readAt: (thread) async => switch (thread == null ? channel : threads[thread]) {
      final ms? => BigInt.from(ms),
      null => null,
    },
    me: _me,
    mentions: () async => mentions,
  );
  // Ask about each so their receipts load.
  for (final root in threads.keys) {
    reads.of(root, null);
  }
  await pumpEventQueue();
  return reads;
}

void main() {
  test('replies after the channel was last read are new, until the thread is read', () async {
    final reads = await _reads(channel: 100);
    expect(reads.of(r'$a', _reply('@kai:x', 150)), (unread: true, mentions: 0));
    expect(reads.of(r'$b', _reply('@kai:x', 50)), (unread: false, mentions: 0));
    expect(reads.of(r'$c', _reply(_me, 150)), (unread: false, mentions: 0), reason: 'our own reply');
    expect(reads.of(r'$d', null), (unread: false, mentions: 0), reason: 'no replies');

    var told = 0;
    reads.addListener(() => told++);
    reads.read(r'$a');
    expect(told, 1);
    expect(reads.of(r'$a', _reply('@kai:x', 150)), (unread: false, mentions: 0));
  });

  test('a thread read since the channel goes by its own receipt', () async {
    final reads = await _reads(channel: 100, threads: {r'$a': 200});
    expect(reads.of(r'$a', _reply('@kai:x', 150)).unread, isFalse);
    expect(reads.of(r'$a', _reply('@kai:x', 250)).unread, isTrue);
  });

  test('with no receipt at all, nothing is new', () async {
    final reads = await _reads();
    expect(reads.of(r'$a', _reply('@kai:x', 150)), (unread: false, mentions: 0));
  });

  test('mentions in a thread count until it is read', () async {
    final reads = await _reads(
      channel: 100,
      mentions: [_mention(r'$a', 120), _mention(r'$a', 130), _mention(r'$a', 90), _mention(r'$b', 140)],
    );
    expect(reads.of(r'$a', _reply('@kai:x', 130)), (unread: true, mentions: 2));
    reads.read(r'$a');
    expect(reads.of(r'$a', _reply('@kai:x', 130)).mentions, 0);
  });

  testWidgets('the chip says NEW, or how many mentions', (tester) async {
    Future<void> chip(ThreadNews? news) => tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: ThreadChip(
            thread: ThreadSummary(replies: 3, latest: _reply('@kai:x', 150)),
            news: news,
            onTap: () {},
          ),
        ),
      ),
    );
    await chip(null);
    expect(find.text('NEW'), findsNothing);
    await chip((unread: true, mentions: 0));
    expect(find.text('NEW'), findsOneWidget);
    await chip((unread: true, mentions: 2));
    expect(find.text('NEW'), findsNothing);
    expect(find.text('2'), findsOneWidget);
  });
}
