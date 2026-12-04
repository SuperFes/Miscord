import 'package:fake_async/fake_async.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dart:async';

import 'package:miscord/src/clock.dart';
import 'package:miscord/src/rust/api/timeline.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/receipts.dart';
import 'package:miscord/src/timeline/timeline_controller.dart';
import 'package:miscord/src/timeline/typing.dart';

/// Records the typing notices the controller asks for.
class _Recorder implements RoomTimeline {
  final sent = <bool>[];
  final typers = StreamController<List<String>>();

  @override
  Stream<List<TimelineDiff>> watch() => const Stream.empty();

  @override
  Stream<List<String>> watchTyping() => typers.stream;

  @override
  Future<void> setTyping({required bool typing}) async => sent.add(typing);

  @override
  Future<bool> previewsAllowed() async => false;

  @override
  Future<bool> bundledPreviewsAllowed() async => false;

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('typing notices start, renew, and stop when idle', () {
    fakeAsync((time) {
      final timeline = _Recorder();
      final controller = TimelineController(timeline);

      controller.composing(true);
      controller.composing(true);
      expect(timeline.sent, [true], reason: 'keystrokes in quick succession send once');

      time.elapse(const Duration(milliseconds: 1500));
      controller.composing(true);
      expect(timeline.sent, [true, true], reason: 'renewed while typing continues');

      time.elapse(typingIdle);
      expect(timeline.sent, [true, true, false], reason: 'stops after going quiet');

      controller.composing(false);
      expect(timeline.sent, [true, true, false], reason: 'no repeat stop');

      controller.composing(true);
      controller.dispose();
      expect(timeline.sent.last, false, reason: 'leaving the room stops typing');
    });
  });

  test('someone typing is let go after 20 seconds, unless they start again', () {
    fakeAsync((time) {
      clock = time.getClock(DateTime(2026, 12, 4)).now;
      addTearDown(() => clock = DateTime.now);
      final timeline = _Recorder();
      final controller = TimelineController(timeline);

      timeline.typers.add(['@mira:example.org']);
      time.elapse(const Duration(seconds: 10));
      timeline.typers.add(['@mira:example.org', '@theo:example.org']);
      time.flushMicrotasks();
      expect(controller.typing, ['@mira:example.org', '@theo:example.org']);

      time.elapse(const Duration(seconds: 10));
      expect(controller.typing, ['@theo:example.org'], reason: 'Mira never said she stopped');

      // Theo stops and starts again: shown afresh.
      time.elapse(const Duration(seconds: 5));
      timeline.typers.add(const []);
      timeline.typers.add(['@theo:example.org']);
      time.elapse(const Duration(seconds: 15));
      expect(controller.typing, ['@theo:example.org']);
      time.elapse(const Duration(seconds: 5));
      expect(controller.typing, isEmpty);
      controller.dispose();
    });
  });

  test('readers are summarised', () {
    expect(readersSummary(['Mira']), 'Mira');
    expect(readersSummary(['Mira', 'Theo']), 'Mira and Theo');
    expect(readersSummary(['Mira', 'Theo', 'Kai']), 'Mira, Theo and Kai');
    expect(readersSummary(['Mira', 'Theo', 'Kai', 'Lena', 'Uma']), 'Mira, Theo and 3 others');
  });

  testWidgets('typing text names up to three people', (tester) async {
    Future<String> render(List<String> names) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [MiscordColors.dark]),
          home: TypingText(names: names),
        ),
      );
      return tester.widget<Text>(find.byType(Text)).textSpan!.toPlainText();
    }

    expect(await render(['Mira']), 'Mira is typing…');
    expect(await render(['Mira', 'Theo']), 'Mira and Theo are typing…');
    expect(await render(['Mira', 'Theo', 'Kai']), 'Mira, Theo and Kai are typing…');
    expect(await render(['Mira', 'Theo', 'Kai', 'Lena']), 'Several people are typing…');
  });
}
