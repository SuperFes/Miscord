import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/last_place.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/message_list.dart';
import 'package:miscord/src/timeline/room_view.dart';
import 'package:miscord/src/widgets/quick_switcher.dart';

import 'screenshots/fake_client.dart';

class _Places implements PlaceStore {
  _Places(this.recent);

  List<String> recent;

  @override
  Future<Place?> load() async => null;

  @override
  Future<void> save(Place place) async {}

  @override
  Future<Map<String, ReadingPosition>> loadPositions() async => {};

  @override
  Future<void> savePositions(Map<String, ReadingPosition> positions) async {}

  @override
  Future<List<String>> loadRecent() async => recent;

  @override
  Future<void> saveRecent(List<String> recent) async => this.recent = recent;
}

List<String> _names(String query, {List<String> recent = const []}) => [
  for (final t in rankTargets(query, switchTargets(sampleServers), recent)) t.name,
];

Future<void> _open(WidgetTester tester, _Places places, {Size size = const Size(1440, 900)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
      home: HomeScreen(
        client: FakeClient(),
        media: FixtureMedia(),
        onSessionChanged: () {},
        onLogout: () {},
        places: places,
      ),
    ),
  );
  await _settle(tester);
}

// Not pumpAndSettle: the typing dots in an open channel never stop.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _ctrlK(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await _settle(tester);
}

String? _openRoom(WidgetTester tester) {
  final view = find.byType(RoomView);
  return view.evaluate().isEmpty ? null : tester.widget<RoomView>(view).roomId;
}

void main() {
  setUp(readingPositions.clear);

  test('names match from the start first, then words, then anywhere, then initials', () {
    expect(_names('gen'), ['general']);
    expect(_names('help').first, 'ask-for-help');
    expect(_names('hh'), contains('Hacking Hangout'));
    expect(_names('nerd'), ['Nerd Haven']);
    expect(_names('zzz'), isEmpty);
  });

  test('# keeps to channels, @ to people and * to servers', () {
    expect(_names('#ha'), ['Hacking Hangout']);
    expect(_names('@j'), ['Jonas']);
    expect(_names('*r'), ['Rustaceans', 'Nerd Haven', 'Trail Club']);
  });

  test('with nothing typed: recent places, then unread ones with mentions first', () {
    final names = _names('', recent: ['!dm1', '!welcome']);
    expect(names.take(4), ['Mira', 'welcome', 'Jonas', 'showcase']);
    // Joined only: a channel that isn't joined can't be switched to.
    expect(_names('looking'), isEmpty);
  });

  test('recent places break ties', () {
    expect(_names('g').take(2), ['general', 'game-night']);
    expect(_names('g', recent: ['!gamenight']).take(2), ['game-night', 'general']);
  });

  testWidgets('Ctrl+K, a few letters and Enter open a channel', (tester) async {
    final places = _Places([]);
    await _open(tester, places);
    await _ctrlK(tester);
    expect(find.byType(QuickSwitcher), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'show');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await _settle(tester);
    expect(find.byType(QuickSwitcher), findsNothing);
    expect(_openRoom(tester), '!showcase');
    expect(places.recent.first, '!showcase');
  });

  testWidgets('arrow keys pick the row; a DM opens under Home', (tester) async {
    await _open(tester, _Places(['!dm1', '!dm3']));
    await _ctrlK(tester);
    expect(find.text('RECENT'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await _settle(tester);
    expect(_openRoom(tester), '!dm3');
  });

  testWidgets('the Find box opens it on a phone, and it can start a new message', (tester) async {
    await _open(tester, _Places([]), size: const Size(400, 800));
    await tester.tap(find.text('Find or start a conversation'));
    await _settle(tester);
    expect(find.byType(QuickSwitcher), findsOneWidget);
    await tester.tap(find.text('New message'));
    await _settle(tester);
    expect(find.text('Pick one person for a DM, or up to 9 for a group DM.'), findsOneWidget);
  });
}
