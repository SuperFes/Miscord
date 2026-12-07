import 'dart:typed_data';

import 'package:flutter/gestures.dart' show kLongPressTimeout;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/rust/api/voice_messages.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/attachments.dart';
import 'package:miscord/src/timeline/composer.dart';
import 'package:miscord/src/timeline/timeline_controller.dart';
import 'package:miscord/src/timeline/voice_record.dart';

import 'screenshots/fake_client.dart';

/// A recording that's always two seconds in.
class _Recording implements VoiceRecording {
  bool cancelled = false;
  bool finished = false;

  @override
  double level() => 0.5;

  @override
  int elapsedMs() => 2000;

  @override
  Future<VoiceClip> finish() async {
    finished = true;
    return VoiceClip(data: Uint8List.fromList([1, 2, 3]), durationMs: BigInt.from(2000), waveform: Float32List(4));
  }

  @override
  void cancel() => cancelled = true;
}

/// The caret blinks and the bar ticks, so nothing settles.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late TimelineController controller;
  late FakeTimeline timeline;
  late List<_Recording> recordings;
  final errors = <String>[];

  setUp(() {
    recordings = [];
    VoiceRecorders.canRecord = () => true;
    VoiceRecorders.start = (_) {
      final r = _Recording();
      recordings.add(r);
      return r;
    };
  });

  Future<void> pump(WidgetTester tester, TargetPlatform platform) async {
    errors.clear();
    timeline = FakeTimeline(const []);
    controller = TimelineController(timeline);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: platform),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: Composer(controller: controller, roomName: 'dev', onError: errors.add),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  group('on the desktop', () {
    testWidgets('the mic shows while the box is empty; recorded, then sent', (tester) async {
      await pump(tester, TargetPlatform.linux);
      expect(find.byTooltip('Record a voice message'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'hi');
      await tester.pump();
      expect(find.byTooltip('Record a voice message'), findsNothing, reason: 'Send instead');
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();

      await tester.tap(find.byTooltip('Record a voice message'));
      await settle(tester);
      expect(find.text('0:02'), findsOneWidget);
      await tester.tap(find.byTooltip('Send voice message'));
      await settle(tester);
      expect(recordings.single.finished, isTrue);
      expect(timeline.voices.single.$1.durationMs, BigInt.from(2000));
      expect(find.byTooltip('Record a voice message'), findsOneWidget, reason: 'the box is back');
      expect(errors, isEmpty);
    });

    testWidgets('cancelled, nothing goes', (tester) async {
      await pump(tester, TargetPlatform.linux);
      await tester.tap(find.byTooltip('Record a voice message'));
      await settle(tester);
      await tester.tap(find.byTooltip('Cancel'));
      await settle(tester);
      expect(recordings.single.cancelled, isTrue);
      expect(timeline.voices, isEmpty);
    });

    testWidgets('no mic where it can\'t record', (tester) async {
      VoiceRecorders.canRecord = () => false;
      await pump(tester, TargetPlatform.linux);
      expect(find.byTooltip('Record a voice message'), findsNothing);
    });
  });

  group('on a phone', () {
    Future<TestGesture> hold(WidgetTester tester) async {
      final gesture = await tester.startGesture(tester.getCenter(find.byIcon(Icons.mic_rounded)));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await settle(tester);
      return gesture;
    }

    testWidgets('hold to record, let go to send', (tester) async {
      await pump(tester, TargetPlatform.android);
      final gesture = await hold(tester);
      expect(find.text('Slide to cancel · up to lock'), findsOneWidget);
      await gesture.up();
      await settle(tester);
      expect(timeline.voices, hasLength(1));
    });

    testWidgets('slide left to cancel', (tester) async {
      await pump(tester, TargetPlatform.android);
      final gesture = await hold(tester);
      await gesture.moveBy(const Offset(-60, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(-80, 0));
      await tester.pump();
      await gesture.up();
      await settle(tester);
      expect(recordings.single.cancelled, isTrue);
      expect(timeline.voices, isEmpty);
    });

    testWidgets('slide up to lock, then send', (tester) async {
      await pump(tester, TargetPlatform.android);
      final gesture = await hold(tester);
      await gesture.moveBy(const Offset(0, -40));
      await tester.pump();
      await gesture.moveBy(const Offset(0, -50));
      await tester.pump();
      await gesture.up();
      await settle(tester);
      expect(timeline.voices, isEmpty, reason: 'still recording');
      expect(find.byTooltip('Cancel'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.send_rounded));
      await settle(tester);
      expect(timeline.voices, hasLength(1));
    });
  });

  testWidgets('a voice message plays as its waveform, with no file card', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: mediaAttachment(
            EntryContent_Media(
              kind: MediaKind.audio,
              filename: 'Voice message.ogg',
              durationMs: BigInt.from(65000),
              animated: false,
              voice: true,
              waveform: Uint16List.fromList([0, 512, 1024]),
            ),
            sent: true,
          ),
        ),
      ),
    );
    expect(find.byType(Waveform), findsOneWidget);
    expect(find.text('1:05'), findsOneWidget);
    expect(find.text('Voice message.ogg'), findsNothing);
  });
}
