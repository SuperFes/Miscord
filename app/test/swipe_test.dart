import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/room_view.dart';
import 'package:miscord/src/widgets/channel_list.dart';
import 'package:miscord/src/widgets/roles.dart';

import 'screenshots/fake_client.dart';

Future<void> _phone(WidgetTester tester) async {
  tester.view.physicalSize = const Size(400, 860);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: HomeScreen(
        client: FakeClient(),
        media: FixtureMedia(),
        onSessionChanged: () {},
        onLogout: () {},
        initialServer: '!haven',
        initialRoom: '!miscord',
      ),
    ),
  );
  await _settle(tester);
}

// Not pumpAndSettle: the typing dots in an open channel never stop.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

bool _chatShowing() => find.byType(RoomView).evaluate().isNotEmpty;
bool _listShowing() => find.byType(ChannelList).evaluate().isNotEmpty;

void main() {
  testWidgets('swiping right goes to the channel list, left comes back', (tester) async {
    await _phone(tester);
    expect(_chatShowing(), isTrue);
    expect(_listShowing(), isFalse);

    await tester.flingFrom(const Offset(100, 400), const Offset(250, 0), 1500);
    await _settle(tester);
    expect(_chatShowing(), isFalse);
    expect(_listShowing(), isTrue);

    await tester.flingFrom(const Offset(300, 400), const Offset(-250, 0), 1500);
    await _settle(tester);
    expect(_chatShowing(), isTrue);
    expect(_listShowing(), isFalse);
  });

  testWidgets('a short slow drag springs back', (tester) async {
    await _phone(tester);
    await tester.timedDragFrom(const Offset(100, 400), const Offset(80, 0), const Duration(seconds: 1));
    await _settle(tester);
    expect(_chatShowing(), isTrue);
    expect(_listShowing(), isFalse);
  });

  testWidgets('what was being typed is still there after swiping away and back', (tester) async {
    await _phone(tester);
    await tester.enterText(find.byType(TextField), 'half a thought');
    await tester.flingFrom(const Offset(100, 400), const Offset(250, 0), 1500);
    await _settle(tester);
    await tester.flingFrom(const Offset(300, 400), const Offset(-250, 0), 1500);
    await _settle(tester);
    expect(find.widgetWithText(TextField, 'half a thought'), findsOneWidget);
  });

  testWidgets('swiping left in a conversation brings in the member list', (tester) async {
    await _phone(tester);
    await tester.flingFrom(const Offset(300, 400), const Offset(-250, 0), 1500);
    await _settle(tester);
    expect(find.byType(MemberList), findsOneWidget);
    expect(find.text('Mira'), findsWidgets);
  });

  testWidgets('back goes from a conversation to the list', (tester) async {
    await _phone(tester);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(_chatShowing(), isFalse);
    expect(_listShowing(), isTrue);
  });

  testWidgets('swiping right on a mention goes back; left dismisses it', (tester) async {
    await _phone(tester);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    await tester.tap(find.text('Mentions'));
    await _settle(tester);
    final row = find.textContaining('can you review the member list PR');
    expect(row, findsOneWidget);

    await tester.flingFrom(tester.getCenter(row), const Offset(250, 0), 1500);
    await _settle(tester);
    expect(_listShowing(), isTrue, reason: 'back at the channel list');

    await tester.flingFrom(const Offset(300, 400), const Offset(-250, 0), 1500);
    await _settle(tester);
    await tester.flingFrom(tester.getCenter(row), const Offset(-300, 0), 1500);
    await _settle(tester);
    expect(row, findsNothing, reason: 'dismissed');
  });
}
