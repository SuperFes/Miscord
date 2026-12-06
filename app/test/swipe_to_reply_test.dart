import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/swipe_to_reply.dart';

void main() {
  testWidgets('a message swiped left replies; swipes right, short ones and a mouse go to what\'s around it', (
    tester,
  ) async {
    var replies = 0;
    var panes = 0.0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        // A phone's own touch slop, as Android gives it: smaller than
        // Flutter's default, which the panes' GestureDetector picks up.
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(gestureSettings: const DeviceGestureSettings(touchSlop: 8)),
          child: child!,
        ),
        home: Scaffold(
          // The phone's panes, which take horizontal swipes too.
          body: GestureDetector(
            onHorizontalDragUpdate: (d) => panes += d.primaryDelta ?? 0,
            child: Center(
              child: SwipeToReply(
                onReply: () => replies++,
                child: const SizedBox(width: 400, height: 60, child: Text('hello there')),
              ),
            ),
          ),
        ),
      ),
    );

    final gesture = await tester.startGesture(tester.getCenter(find.text('hello there')));
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(const Offset(-12, 0));
      await tester.pump();
    }
    expect(find.byKey(const ValueKey('swipe-reply')), findsOneWidget, reason: 'the arrow comes in behind');
    await gesture.up();
    await tester.pumpAndSettle();
    expect(replies, 1);
    expect(panes, 0, reason: 'the panes stay put');
    expect(find.byKey(const ValueKey('swipe-reply')), findsNothing, reason: 'back in place');

    await tester.drag(find.text('hello there'), const Offset(-30, 0));
    await tester.pumpAndSettle();
    expect(replies, 1, reason: 'not far enough');

    await tester.drag(find.text('hello there'), const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(replies, 1);
    expect(panes, greaterThan(100), reason: 'a swipe right is the panes\'');

    // A long one replies too: the member list is its button's alone.
    await tester.drag(find.text('hello there'), const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(replies, 2);

    panes = 0;
    await tester.drag(find.text('hello there'), const Offset(-200, 0), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(replies, 2, reason: 'touch only');
    expect(panes, lessThan(-100));
  });
}
