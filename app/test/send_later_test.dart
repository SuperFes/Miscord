import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/clock.dart';
import 'package:miscord/src/rust/api/scheduled.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/composer.dart';
import 'package:miscord/src/timeline/send_later.dart';
import 'package:miscord/src/timeline/timeline_controller.dart';

import 'screenshots/fake_client.dart';

/// Keeps what's scheduled as a homeserver would.
class _Later extends FakeClient {
  _Later({this.onServer = true});

  final bool onServer;
  final waiting = <ScheduledMessage>[];
  final cancelled = <String>[];
  final sentNow = <String>[];

  @override
  Future<ScheduledMessage> scheduleMessage({
    required String roomId,
    required Draft draft,
    String? replyTo,
    String? thread,
    required BigInt sendAtMs,
  }) async {
    final m = ScheduledMessage(
      id: 'd${waiting.length}',
      roomId: roomId,
      sendAtMs: sendAtMs,
      body: draft.text,
      replyTo: replyTo,
      thread: thread,
      onServer: onServer,
    );
    waiting.add(m);
    return m;
  }

  @override
  Future<List<ScheduledMessage>> scheduledMessages({String? roomId}) async => [
    for (final m in waiting)
      if (roomId == null || m.roomId == roomId) m,
  ];

  @override
  Future<void> cancelScheduled({required String id}) async {
    cancelled.add(id);
    waiting.removeWhere((m) => m.id == id);
  }

  @override
  Future<void> sendScheduledNow({required String id}) async {
    sentNow.add(id);
    waiting.removeWhere((m) => m.id == id);
  }
}

/// The caret blinks, so the composer never settles.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('the times offered', () {
    test('on a Friday afternoon: this evening, tomorrow and Monday', () {
      final choices = laterChoices(DateTime(2026, 12, 4, 14, 30));
      expect([for (final c in choices) c.label], [
        'In 1 hour',
        'In 3 hours',
        'This evening',
        'Tomorrow morning',
        'Monday morning',
      ]);
      expect(choices[2].at, DateTime(2026, 12, 4, 18));
      expect(choices[3].at, DateTime(2026, 12, 5, 9));
      expect(choices[4].at, DateTime(2026, 12, 7, 9));
    });

    test('on a Sunday night, Monday morning is tomorrow morning', () {
      final choices = laterChoices(DateTime(2026, 12, 6, 21));
      expect([for (final c in choices) c.label], ['In 1 hour', 'In 3 hours', 'Tomorrow morning']);
      expect(choices.last.at, DateTime(2026, 12, 7, 9));
    });

    test('on a Monday, Monday morning is next week\'s', () {
      final choices = laterChoices(DateTime(2026, 12, 7, 10));
      expect(choices.last.at, DateTime(2026, 12, 14, 9));
    });
  });

  group('sending later from the composer', () {
    late TimelineController controller;
    late FakeTimeline timeline;
    final errors = <String>[];

    Future<_Later> pump(WidgetTester tester, {bool onServer = true}) async {
      final previous = clock;
      clock = () => DateTime(2026, 12, 4, 14, 30);
      addTearDown(() => clock = previous);
      errors.clear();
      final client = _Later(onServer: onServer);
      timeline = FakeTimeline(const []);
      controller = TimelineController(timeline)
        ..later = (client: client, roomId: '!dev', thread: null);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: Composer(controller: controller, roomName: 'dev', onError: errors.add),
            ),
          ),
        ),
      );
      await tester.pump();
      return client;
    }

    Future<void> schedule(WidgetTester tester, String text, String choice) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send_rounded), buttons: kSecondaryButton);
      await settle(tester);
      await tester.tap(find.text('Send later…'));
      await settle(tester);
      expect(find.text('This evening'), findsOneWidget);
      await tester.tap(find.text(choice));
      await settle(tester);
    }

    testWidgets('right-click Send, pick a time: it waits, shown above the box, until cancelled', (tester) async {
      final client = await pump(tester);
      await schedule(tester, 'standup in 5', 'Tomorrow morning');

      expect(client.waiting.single.body, 'standup in 5');
      expect(client.waiting.single.sendAtMs.toInt(), DateTime(2026, 12, 5, 9).millisecondsSinceEpoch);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
      expect(find.textContaining('1 message will be sent tomorrow at'), findsOneWidget);
      expect(errors, isEmpty);

      await tester.tap(find.text('See all'));
      await settle(tester);
      expect(find.text('standup in 5'), findsOneWidget);
      await tester.tap(find.text('Don\'t send'));
      await settle(tester);
      expect(client.cancelled, ['d0']);
      expect(find.text('Sending later'), findsNothing, reason: 'nothing left to show');
      expect(find.textContaining('will be sent'), findsNothing);
    });

    testWidgets('sent now from the list', (tester) async {
      final client = await pump(tester);
      await schedule(tester, 'one', 'In 1 hour');
      await schedule(tester, 'two', 'This evening');
      expect(find.textContaining('2 messages waiting, the next today at'), findsOneWidget);
      await tester.tap(find.text('See all'));
      await settle(tester);
      await tester.tap(find.text('Send now').first);
      await settle(tester);
      expect(client.sentNow, ['d0']);
      expect(find.text('one'), findsNothing);
      expect(find.text('two'), findsOneWidget);
    });

    testWidgets('a homeserver that can\'t hold it: this device will, and says so', (tester) async {
      await pump(tester, onServer: false);
      await schedule(tester, 'later', 'In 3 hours');
      expect(errors.single, contains('keep Miscord running'));
    });

    testWidgets('sent silently from the same menu', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), 'late night ping');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send_rounded), buttons: kSecondaryButton);
      await settle(tester);
      await tester.tap(find.text('Send silently'));
      await settle(tester);
      expect(timeline.drafts.single.text, 'late night ping');
      expect(timeline.drafts.single.silent, isTrue);
    });
  });
}
