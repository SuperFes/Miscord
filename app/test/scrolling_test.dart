import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/rust/api/types.dart' show SyncedReading;
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/message_list.dart';
import 'package:miscord/src/timeline/timeline_controller.dart';

const _total = 300;
const _firstPage = 40;

TimelineEntry _message(int i) => TimelineEntry.event(
  EventEntry(
    id: ItemId.event('\$m$i'),
    // Alternate senders so every message has its own header and height.
    sender: i.isEven ? '@a:example.org' : '@b:example.org',
    senderName: null,
    senderAvatar: null,
    timestampMs: BigInt.from(1700000000000 + i * 60000),
    isOwn: false,
    viewOnce: false,
    editable: false,
    canReply: true,
    highlighted: false,
    content: EntryContent.text(
      body: i == _total - 1 ? 'replying' : 'message $i',
      html: null,
      emote: false,
      notice: false,
      edited: false,
      emojiOnly: false,
    ),
    reactions: const [],
    replyTo: i == _total - 1 ? const ReplyPreview(eventId: '\$m5', body: 'message 5') : null,
    thread: null,
    sendState: const SendState.sent(),
    readBy: const [],
    playing: const [],
  ),
);

/// A room with [_total] messages, of which the newest [_firstPage] are
/// loaded at first; going back loads 40 more at a time.
class _Timeline implements RoomTimeline {
  final _diffs = StreamController<List<TimelineDiff>>();
  int _loaded = _firstPage;

  @override
  Stream<List<TimelineDiff>> watch() {
    _diffs.add([
      TimelineDiff.reset(values: [for (var i = _total - _loaded; i < _total; i++) _message(i)]),
    ]);
    return _diffs.stream;
  }

  @override
  Future<bool> paginateBack({required int count}) async {
    final start = _total - _loaded;
    final from = (start - count).clamp(0, _total);
    for (var i = start - 1; i >= from; i--) {
      _diffs.add([TimelineDiff.pushFront(value: _message(i))]);
    }
    _loaded = _total - from;
    await Future<void>.delayed(Duration.zero);
    return from == 0;
  }

  int reads = 0;

  @override
  Future<void> markRead() async => reads++;

  @override
  Stream<List<String>> watchTyping() => const Stream.empty();

  @override
  Future<void> setTyping({required bool typing}) async {}

  @override
  Future<bool> previewsAllowed() async => false;

  @override
  Future<bool> bundledPreviewsAllowed() async => false;

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Opened around an older message, with nothing newer left to load.
class _CaughtUp extends _Timeline {
  @override
  Future<bool> paginateForward({required int count}) async => true;
}

/// A short room whose history can't be fetched at first.
class _Unreachable extends _Timeline {
  var fails = true;
  var tries = 0;

  @override
  Stream<List<TimelineDiff>> watch() {
    _diffs.add([
      TimelineDiff.reset(values: [for (var i = _total - 3; i < _total; i++) _message(i)]),
    ]);
    return _diffs.stream;
  }

  @override
  Future<bool> paginateBack({required int count}) async {
    tries++;
    if (fails) throw Exception('offline');
    return true;
  }
}

void main() {
  testWidgets('history that won\'t load says so, with a retry, instead of spinning forever', (tester) async {
    final timeline = _Unreachable();
    final errors = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: MessageList(
            controller: TimelineController(timeline),
            roomName: 'general',
            onError: errors.add,
            resolveRoom: (_) => null,
            memoryKey: '!room/unreachable',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Couldn\'t load older messages'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(timeline.tries, 1, reason: 'no retrying in a loop by itself');
    expect(errors, hasLength(1));

    timeline.fails = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn\'t load older messages'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'the start was reached');
  });

  late TimelineController controller;

  Future<void> show(WidgetTester tester, {String memory = '!room/normal', _Timeline? timeline}) async {
    controller = TimelineController(timeline ?? _Timeline());
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: MessageList(
            key: UniqueKey(),
            controller: controller,
            roomName: 'general',
            onError: (e) => fail(e),
            resolveRoom: (_) => null,
            memoryKey: memory,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(readingPositions.clear);

  testWidgets('nothing is read while Miscord isn\'t in front; it is once it\'s back', (tester) async {
    final timeline = _Timeline();
    await show(tester, timeline: timeline);
    await tester.pump(const Duration(seconds: 1));
    final before = timeline.reads;

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    timeline._diffs.add([TimelineDiff.pushBack(value: _message(_total))]);
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(timeline.reads, before, reason: 'in the tray or behind another window, nobody saw it');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
    expect(timeline.reads, before + 1);
  });

  testWidgets('a screen reader says a new message as it comes, but not history or our own', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      accessibleNavigation: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final timeline = _Timeline();
    await show(tester, timeline: timeline);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeAnnouncements(), isEmpty, reason: 'what was there when it opened');

    timeline._diffs.add([TimelineDiff.pushBack(value: _message(_total))]);
    await tester.pump();
    final said = tester.takeAnnouncements();
    expect(said.map((a) => a.message), [contains('message $_total')]);
    expect(said.single.message, startsWith('a, '), reason: 'who sent it, first');

    await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeAnnouncements(), isEmpty, reason: 'older ones loaded on the way up');
  });

  testWidgets('scrolling back offers a jump to the present', (tester) async {
    await show(tester);
    expect(find.text('Jump to present'), findsNothing);
    expect(find.text('replying'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, 2000));
    await tester.pumpAndSettle();
    expect(find.text('replying'), findsNothing);
    expect(find.text('Jump to present'), findsOneWidget);

    await tester.tap(find.text('Jump to present'));
    await tester.pumpAndSettle();
    expect(find.text('replying'), findsOneWidget);
    expect(find.text('Jump to present'), findsNothing);
  });

  testWidgets('a timeline opened around a message hands over to the live one once caught up', (tester) async {
    var live = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: MessageList(
            controller: TimelineController(_CaughtUp(), focused: true),
            roomName: 'general',
            onError: (e) => fail(e),
            resolveRoom: (_) => null,
            onJumpToPresent: () => live++,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // The live timeline sends read receipts and gets new messages; this one doesn't.
    expect(live, 1);
  });

  testWidgets('tapping a reply loads and shows the quoted message', (tester) async {
    await show(tester);
    expect(find.text('message 5'), findsOneWidget, reason: 'only the quote, the message is not loaded');

    await tester.tap(find.text('message 5'));
    await tester.pumpAndSettle();
    // Now both the quote (scrolled away) and the message itself exist;
    // the message is on screen.
    final message = find.text('message 5').hitTestable();
    expect(message, findsOneWidget);
    expect(find.text('Jump to present'), findsOneWidget);
  });

  testWidgets('a channel comes back where it was left', (tester) async {
    await show(tester);
    // Far enough back that coming back needs older pages loaded again.
    for (var i = 0; i < 3; i++) {
      await tester.drag(find.byType(ListView), const Offset(0, 1500));
      await tester.pumpAndSettle();
    }
    // Where each message on screen sits, to compare with afterwards.
    final before = {
      for (var i = 0; i < _total; i++)
        if (find.text('message $i').hitTestable().evaluate().isNotEmpty)
          i: tester.getBottomLeft(find.text('message $i')).dy,
    };
    expect(before.keys, isNotEmpty);
    expect(before.keys.last, lessThan(_total - _firstPage));

    // Another channel, then back: a fresh list over a fresh timeline.
    await show(tester, memory: '!other/normal');
    expect(find.text('Jump to present'), findsNothing);
    final position = readingPositions['!room/normal']!;
    final anchor = int.parse(position.eventId.substring(2));
    expect(before, contains(anchor));

    await show(tester);
    expect(find.text('Jump to present'), findsOneWidget);
    expect(find.text('message $anchor').hitTestable(), findsOneWidget);
    // Within a few pixels: the list estimates the heights of rows it
    // skipped over and settles them as it goes.
    expect(tester.getBottomLeft(find.text('message $anchor')).dy, moreOrLessEquals(before[anchor]!, epsilon: 4));

    // Back at the bottom, there's nothing to remember.
    await tester.tap(find.text('Jump to present'));
    await tester.pumpAndSettle();
    expect(readingPositions.containsKey('!room/normal'), isFalse);
  });

  testWidgets('where we were reading goes to our other devices, and theirs comes here', (tester) async {
    final elsewhere = _Elsewhere();
    readingPositions.sync = elsewhere;
    await show(tester);
    expect(elsewhere.puts, isEmpty, reason: 'opened and not moved: nothing to say');
    await tester.drag(find.byType(ListView), const Offset(0, 1500));
    await tester.pumpAndSettle();
    await show(tester, memory: '!other/normal');
    final sent = elsewhere.readings['!room/normal']!;
    expect(sent.eventId, readingPositions['!room/normal']!.eventId);
    expect(elsewhere.puts, ['!room/normal']);

    // Further back on the phone since: that's where it opens.
    final later = sent.tsMs + 60000;
    elsewhere.readings['!room/normal'] = SyncedReading(eventId: '\$m250', fromBottom: 20, tsMs: later);
    await show(tester);
    expect(find.text('message 250').hitTestable(), findsOneWidget);
    expect(readingPositions['!room/normal']!.eventId, '\$m250');
    await show(tester, memory: '!other/normal');
    expect(elsewhere.puts, ['!room/normal'], reason: 'nothing new to tell');

    // Read to the newest on the phone: it opens at the newest.
    elsewhere.readings['!room/normal'] = SyncedReading(fromBottom: 0, tsMs: later + 1);
    await show(tester);
    expect(find.text('Jump to present'), findsNothing);
    expect(readingPositions.containsKey('!room/normal'), isFalse);
  });
}

class _Elsewhere implements ReadingSync {
  final readings = <String, SyncedReading>{};
  final puts = <String>[];

  @override
  Future<SyncedReading?> get(String key) async => readings[key];

  @override
  Future<void> put(String key, SyncedReading reading) async {
    puts.add(key);
    readings[key] = reading;
  }
}
