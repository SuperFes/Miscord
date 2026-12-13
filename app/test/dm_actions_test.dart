import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/room_view.dart';
import 'package:miscord/src/widgets/channel_list.dart';
import 'package:miscord/src/widgets/dm_profile.dart';

import 'screenshots/fake_client.dart';

Future<FakeClient> _open(WidgetTester tester) async {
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
  return client;
}

// Not pumpAndSettle: the typing dots in an open channel never stop.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _menu(WidgetTester tester, String row) async {
  await tester.tap(find.text(row).first, buttons: kSecondaryButton);
  await _settle(tester);
}

String? _openRoom(WidgetTester tester) {
  final view = find.byType(RoomView);
  return view.evaluate().isEmpty ? null : tester.widget<RoomView>(view).roomId;
}

void main() {
  testWidgets('closing the open DM shuts it; groups can be renamed and left', (tester) async {
    final client = await _open(tester);
    await tester.tap(find.text('Mira'));
    await _settle(tester);
    expect(_openRoom(tester), '!dm1');

    await _menu(tester, 'Mira');
    // A one-to-one DM can't be renamed or left from the list.
    expect(find.text('Rename group'), findsNothing);
    expect(find.text('Leave group'), findsNothing);
    await tester.tap(find.text('Close DM'));
    await _settle(tester);
    expect(client.dmCalls, ['close !dm1']);
    expect(_openRoom(tester), isNull);

    await _menu(tester, 'Kai, Lena, Theo');
    await tester.tap(find.text('Rename group'));
    await _settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Kai, Lena, Theo'), 'The crew');
    await tester.tap(find.text('Save'));
    await _settle(tester);

    await _menu(tester, 'Kai, Lena, Theo');
    await tester.tap(find.text('Leave group'));
    await _settle(tester);
    expect(find.text('Leave Kai, Lena, Theo?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Leave group'));
    await _settle(tester);
    expect(client.dmCalls, ['close !dm1', 'rename !group The crew', 'leave !group']);
  });

  testWidgets('a closed DM is found by the quick switcher and comes back on opening', (tester) async {
    final client = await _open(tester);
    expect(find.text('Theo'), findsNothing);
    await tester.tap(find.text('Find or start a conversation'));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).last, 'theo');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await _settle(tester);
    expect(_openRoom(tester), '!dm4');
    expect(client.dmCalls, ['reopen !dm4']);
  });

  testWidgets('a one-to-one DM shows their profile and the servers you share', (tester) async {
    await _open(tester);
    await tester.tap(find.text('Jonas').first);
    await _settle(tester);
    expect(find.byType(DmProfilePanel), findsOneWidget);
    expect(find.text('MUTUAL SERVERS — 2'), findsOneWidget);

    await tester.tap(find.byTooltip('Hide user profile'));
    await _settle(tester);
    expect(find.byType(DmProfilePanel), findsNothing);
    await tester.tap(find.byTooltip('Show user profile'));
    await _settle(tester);

    await tester.ensureVisible(find.text('Rustaceans'));
    await _settle(tester);
    await tester.tap(find.text('Rustaceans'));
    await _settle(tester);
    expect(tester.widget<ChannelList>(find.byType(ChannelList)).server.spaceId, '!rust');
  });

  testWidgets('a group DM keeps its member list', (tester) async {
    await _open(tester);
    await tester.tap(find.text('Kai, Lena, Theo'));
    await _settle(tester);
    expect(find.byType(DmProfilePanel), findsNothing);
    expect(find.byTooltip('Hide member list'), findsOneWidget);
  });
}
