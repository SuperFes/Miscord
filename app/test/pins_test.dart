import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/pins.dart';

import 'screenshots/fake_client.dart';

Future<FakeClient> _channel(WidgetTester tester, {bool mayPin = true}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final client = FakeClient()..mayPin = mayPin;
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
      home: HomeScreen(
        client: client,
        media: FixtureMedia(),
        onSessionChanged: () {},
        onLogout: () {},
        initialServer: '!haven',
        initialRoom: '!miscord',
      ),
    ),
  );
  await _settle(tester);
  return client;
}

// Not pumpAndSettle: the typing dots in an open channel never stop.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Finder _inPanel(Finder f) => find.descendant(of: find.byType(PinnedPanel), matching: f);

void main() {
  testWidgets('the pinned list shows the newest pin first and jumps to a message', (tester) async {
    await _channel(tester);
    await tester.tap(find.byTooltip('Pinned messages'));
    await _settle(tester);
    expect(find.byType(PinnedPanel), findsOneWidget);

    final hierarchy = _inPanel(find.textContaining('space hierarchy fix landed', findRichText: true));
    final welcome = _inPanel(find.textContaining('Post what you are working on', findRichText: true));
    expect(hierarchy, findsOneWidget);
    expect(welcome, findsOneWidget);
    expect(tester.getTopLeft(hierarchy).dy, lessThan(tester.getTopLeft(welcome).dy));

    // The welcome is at the very top of the channel, scrolled out of view.
    final inChannel = find.textContaining('Post what you are working on', findRichText: true);
    expect(inChannel.hitTestable(), findsOneWidget);
    await tester.tap(_inPanel(find.text('Jump')).last);
    await _settle(tester);
    expect(inChannel.hitTestable(), findsNWidgets(2));
    expect(find.text('Couldn\'t find that message.'), findsNothing);
  });

  testWidgets('unpinning takes a message out of the list, and undo puts it back', (tester) async {
    final client = await _channel(tester);
    await tester.tap(find.byTooltip('Pinned messages'));
    await _settle(tester);
    await tester.tap(_inPanel(find.text('Unpin')).first);
    await _settle(tester);
    expect(client.pins, [r'$welcome']);
    expect(_inPanel(find.textContaining('space hierarchy fix landed', findRichText: true)), findsNothing);

    await tester.tap(find.text('Undo'));
    await _settle(tester);
    expect(client.pins, [r'$welcome', r'$hierarchy']);
  });

  testWidgets('a message pins from its hover bar', (tester) async {
    final client = await _channel(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.textContaining('ship it', findRichText: true).first));
    await tester.pump();
    await tester.tap(find.byTooltip('Pin message'));
    await _settle(tester);
    expect(client.pins, hasLength(3));
    expect(find.text('Message pinned'), findsOneWidget);
    // It goes away by itself, Undo button and all.
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Message pinned'), findsNothing);
  });

  testWidgets('without permission there\'s nothing to pin or unpin', (tester) async {
    await _channel(tester, mayPin: false);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.textContaining('ship it', findRichText: true).first));
    await tester.pump();
    expect(find.byTooltip('Pin message'), findsNothing);

    await tester.tap(find.byTooltip('Pinned messages'));
    await _settle(tester);
    expect(_inPanel(find.text('Jump')), findsNWidgets(2));
    expect(_inPanel(find.text('Unpin')), findsNothing);
  });
}
