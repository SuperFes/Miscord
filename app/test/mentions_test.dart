import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/room_view.dart';
import 'package:miscord/src/timeline/threads.dart';

import 'screenshots/fake_client.dart';

Future<FakeClient> _home(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final client = FakeClient();
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
      home: HomeScreen(client: client, media: FixtureMedia(), onSessionChanged: () {}, onLogout: () {}),
    ),
  );
  await _settle(tester);
  await tester.tap(find.text('Mentions'));
  await _settle(tester);
  return client;
}

// Not pumpAndSettle: the typing dots in an open channel never stop.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  testWidgets('a mention in a thread opens its channel with the thread beside it', (tester) async {
    await _home(tester);
    await tester.tap(find.text('Sam would know, they wrote the sync code'));
    await _settle(tester);
    expect(find.byType(RoomView), findsOneWidget);
    expect(tester.widget<RoomView>(find.byType(RoomView)).name, 'general');
    expect(find.byType(ThreadPanel), findsOneWidget);
  });

  testWidgets('a mention scrolls its channel to the message', (tester) async {
    await _home(tester);
    await tester.tap(find.textContaining('Context is in #announcements'));
    await _settle(tester);
    expect(tester.widget<RoomView>(find.byType(RoomView)).name, 'miscord-dev');
    final message = find.textContaining('can you review the member list PR tonight', findRichText: true);
    expect(message.hitTestable(), findsOneWidget);
    expect(find.text('Couldn\'t find that message.'), findsNothing);
  });

  testWidgets('a mention too old to scroll back to opens the history around it', (tester) async {
    final client = await _home(tester);
    await tester.tap(find.text('@Sam review when you get a chance?'));
    await _settle(tester);
    expect(client.openedAround, [sampleMentions.last.message.eventId]);
    expect(find.textContaining('Long ago, in this very channel', findRichText: true), findsOneWidget);
    expect(find.text('Couldn\'t find that message.'), findsNothing);

    // Old history doesn't get live messages; the bar goes back to them,
    // keeping what was being typed.
    await tester.enterText(find.byType(TextField), 'half a thought');
    await tester.tap(find.text('Jump to present'));
    await _settle(tester);
    expect(find.textContaining('Long ago, in this very channel', findRichText: true), findsNothing);
    expect(find.text('Jump to present'), findsNothing);
    expect(find.widgetWithText(TextField, 'half a thought'), findsOneWidget);
  });

  testWidgets('a channel\'s header opens the channel', (tester) async {
    await _home(tester);
    await tester.tap(find.text('miscord-dev').first);
    await _settle(tester);
    expect(tester.widget<RoomView>(find.byType(RoomView)).name, 'miscord-dev');
    expect(find.byType(ThreadPanel), findsNothing);
  });

  testWidgets('dismissing a mention takes it out', (tester) async {
    final client = await _home(tester);
    final row = find.text('@Sam review when you get a chance?');
    await tester.tap(
      find.descendant(
        of: find.ancestor(of: row, matching: find.byType(Row)).first,
        matching: find.byTooltip('Dismiss'),
      ),
    );
    await _settle(tester);
    expect(row, findsNothing);
    expect(client.dismissed, [sampleMentions.last.message.eventId]);
  });

  testWidgets('unread only hides what you\'ve read', (tester) async {
    await _home(tester);
    await tester.tap(find.byTooltip('Show unread only'));
    await _settle(tester);
    expect(find.text('Sam would know, they wrote the sync code'), findsNothing);
    expect(find.text('Sam: screenshot of the dark theme please 🙏'), findsOneWidget);
  });
}
