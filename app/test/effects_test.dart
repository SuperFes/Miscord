import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/timeline/effects.dart';
import 'package:miscord/src/timeline/timeline_controller.dart';

final _now = DateTime(2026, 12, 9, 12);

TimelineEntry _msg(String body, {String? effect, Duration ago = Duration.zero}) => TimelineEntry.event(
  EventEntry(
    id: ItemId.event('\$$body'),
    sender: '@a:x',
    timestampMs: BigInt.from(_now.subtract(ago).millisecondsSinceEpoch),
    isOwn: false,
    viewOnce: false,
    editable: false,
    canReply: true,
    highlighted: false,
    content: EntryContent.text(
      body: body,
      emote: false,
      notice: false,
      edited: false,
      emojiOnly: false,
      effect: effect,
    ),
    reactions: const [],
    thread: null,
    sendState: const SendState.sent(),
    readBy: const [],
    playing: const [],
  ),
);

void main() {
  group('arrivingEffect', () {
    test('a new message with an effect plays it', () {
      final found = arrivingEffect([TimelineDiff.pushBack(value: _msg('yay', effect: 'confetti'))], _now);
      expect(found?.effect, 'confetti');
    });

    test('history and changes to what\'s there play nothing', () {
      final old = _msg('yay', effect: 'confetti', ago: const Duration(minutes: 5));
      expect(arrivingEffect([TimelineDiff.pushBack(value: old)], _now), isNull);
      expect(arrivingEffect([TimelineDiff.pushFront(value: old)], _now), isNull);
      final fresh = _msg('yay', effect: 'confetti');
      expect(arrivingEffect([TimelineDiff.set_(index: 0, value: fresh)], _now), isNull, reason: 'a reaction or edit');
      expect(arrivingEffect([TimelineDiff.pushBack(value: _msg('plain'))], _now), isNull);
    });

    test('of several, the newest', () {
      final found = arrivingEffect([
        TimelineDiff.append(values: [_msg('a', effect: 'snowfall'), _msg('b', effect: 'hearts')]),
      ], _now);
      expect(found?.effect, 'hearts');
    });
  });

  Widget overlay(ValueNotifier<({String effect, int n})?> effects, {bool still = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(size: const Size(800, 600), disableAnimations: still),
      child: EffectOverlay(effects: effects, child: const SizedBox.expand()),
    ),
  );

  testWidgets('each effect plays over the room, then goes', (tester) async {
    final effects = ValueNotifier<({String effect, int n})?>(null);
    await tester.pumpWidget(overlay(effects));
    expect(find.byKey(const Key('message-effect')), findsNothing);
    var n = 0;
    for (final effect in ['confetti', 'fireworks', 'rainfall', 'snowfall', 'spaceinvaders', 'hearts']) {
      effects.value = (effect: effect, n: ++n);
      await tester.pump();
      expect(find.byKey(const Key('message-effect')), findsOneWidget, reason: effect);
      // Drawn all the way through.
      for (var i = 0; i < 12; i++) {
        await tester.pump(effectLength(effect) ~/ 10);
      }
      expect(find.byKey(const Key('message-effect')), findsNothing, reason: '$effect is over');
    }
  });

  testWidgets('nothing plays while motion is reduced', (tester) async {
    final effects = ValueNotifier<({String effect, int n})?>(null);
    await tester.pumpWidget(overlay(effects, still: true));
    effects.value = (effect: 'confetti', n: 1);
    await tester.pump();
    expect(find.byKey(const Key('message-effect')), findsNothing);
  });
}
