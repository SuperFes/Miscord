import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/last_place.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/message_list.dart';
import 'package:miscord/src/timeline/room_view.dart';
import 'package:miscord/src/widgets/mentions_inbox.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screenshots/fake_client.dart';

class _MemoryPlaces implements PlaceStore {
  _MemoryPlaces({this.place, Map<String, ReadingPosition>? positions}) : positions = positions ?? {};

  Place? place;
  Map<String, ReadingPosition> positions;

  @override
  Future<Place?> load() async => place;

  @override
  Future<void> save(Place place) async => this.place = place;

  @override
  Future<Map<String, ReadingPosition>> loadPositions() async => positions;

  @override
  Future<void> savePositions(Map<String, ReadingPosition> positions) async => this.positions = positions;

  List<String> recent = [];

  @override
  Future<List<String>> loadRecent() async => recent;

  @override
  Future<void> saveRecent(List<String> recent) async => this.recent = recent;
}

Future<void> _open(WidgetTester tester, PlaceStore places, {Size size = const Size(1440, 900)}) async {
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

String? _openRoom(WidgetTester tester) {
  final view = find.byType(RoomView);
  return view.evaluate().isEmpty ? null : tester.widget<RoomView>(view).roomId;
}

void main() {
  setUp(readingPositions.clear);

  testWidgets('opens the channel that was open last time', (tester) async {
    final places = _MemoryPlaces(place: (server: '!haven', room: '!miscord', view: PlaceView.room, chat: true));
    await _open(tester, places);
    expect(_openRoom(tester), '!miscord');
  });

  testWidgets('remembers where the user goes', (tester) async {
    final places = _MemoryPlaces();
    await _open(tester, places);
    expect(_openRoom(tester), isNull);

    await tester.tap(find.byTooltip('Nerd Haven'));
    await _settle(tester);
    await tester.tap(find.text('general'));
    await _settle(tester);
    expect(places.place, (server: '!haven', room: '!general', view: PlaceView.room, chat: true));

    await tester.tap(find.text('Mentions'));
    await _settle(tester);
    expect(places.place, (server: '!haven', room: null, view: PlaceView.mentions, chat: true));
  });

  testWidgets('a server\'s mentions inbox opens again', (tester) async {
    final places = _MemoryPlaces(place: (server: '!haven', room: null, view: PlaceView.mentions, chat: true));
    await _open(tester, places);
    expect(find.byType(MentionsInbox), findsOneWidget);
  });

  testWidgets('on a phone, the channel list stays in front if that\'s where the user was', (tester) async {
    final places = _MemoryPlaces(place: (server: '!haven', room: '!miscord', view: PlaceView.room, chat: false));
    await _open(tester, places, size: const Size(400, 860));
    expect(find.byType(RoomView), findsNothing);
    expect(find.text('general'), findsOneWidget);

    places.place = (server: '!haven', room: '!miscord', view: PlaceView.room, chat: true);
    await tester.pumpWidget(const SizedBox());
    await _open(tester, places, size: const Size(400, 860));
    expect(_openRoom(tester), '!miscord');
  });

  testWidgets('a channel opens where the user was reading', (tester) async {
    final places = _MemoryPlaces(
      place: (server: '!haven', room: '!miscord', view: PlaceView.room, chat: true),
      positions: {'!miscord/serverChannel': (eventId: r'$welcome', fromBottom: 200)},
    );
    await _open(tester, places);
    expect(find.textContaining('Post what you are working on', findRichText: true).hitTestable(), findsOneWidget);
  });

  testWidgets('a room that\'s gone leaves the app on Home', (tester) async {
    final places = _MemoryPlaces(place: (server: null, room: '!left', view: PlaceView.room, chat: true));
    await _open(tester, places);
    expect(_openRoom(tester), isNull);
    // Gives up waiting for the room instead of opening it out of the blue later.
    await tester.pump(const Duration(seconds: 16));
  });

  test('places and reading positions survive a restart', () async {
    SharedPreferences.setMockInitialValues({});
    final store = PrefsPlaceStore('@sam:example.org');
    const place = (server: '!haven', room: '!miscord', view: PlaceView.room, chat: false);
    await store.save(place);
    await store.savePositions({'!miscord/serverChannel': (eventId: r'$welcome', fromBottom: 12.5)});

    final again = PrefsPlaceStore('@sam:example.org');
    expect(await again.load(), place);
    expect(await again.loadPositions(), {'!miscord/serverChannel': (eventId: r'$welcome', fromBottom: 12.5)});
    expect(await PrefsPlaceStore('@kai:example.org').load(), isNull);
    await store.saveRecent(['!miscord', '!dm2']);
    expect(await again.loadRecent(), ['!miscord', '!dm2']);

    await PrefsPlaceStore.forget('@sam:example.org');
    expect(await again.load(), isNull);
    expect(await again.loadRecent(), isEmpty);
  });
}
