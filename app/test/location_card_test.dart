import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/location_card.dart';

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
  home: Scaffold(body: child),
);

SharedLocation _place({
  String? description,
  bool own = true,
  BigInt? liveUntil,
  bool live = false,
  double? lat = 51.5,
}) => SharedLocation(
  latitude: lat,
  longitude: lat == null ? null : -0.12,
  uncertaintyM: 20,
  description: description,
  own: own,
  liveUntil: liveUntil,
  live: live,
);

void main() {
  test('a place opens on OpenStreetMap, or in a phone\'s maps app', () {
    expect(
      openStreetMap(51.5, -0.12).toString(),
      'https://www.openstreetmap.org/?mlat=51.500000&mlon=-0.120000#map=16/51.500000/-0.120000',
    );
    expect(geoUri(51.5, -0.12, 'Big Ben').toString(), 'geo:51.500000,-0.120000?q=51.500000,-0.120000(Big%20Ben)');
    expect(coordinates(51.5, -0.12), '51.50000, -0.12000');
  });

  test('a card is called by its place, else whose it is', () {
    expect(locationTitle(_place(description: 'Big Ben'), 'Ann'), 'Big Ben');
    expect(locationTitle(_place(), 'Ann'), 'Ann\'s location');
    expect(locationTitle(_place(own: false), 'Ann'), 'A place Ann pinned');
    expect(locationTitle(_place(liveUntil: BigInt.one), 'Ann'), 'Ann\'s live location');
  });

  testWidgets('a shared place shows where, and opens it as a link', (tester) async {
    final opened = <String>[];
    await tester.pumpWidget(
      _app(
        LocationCard(
          location: _place(description: 'Big Ben'),
          sender: 'Ann',
          onOpenLink: opened.add,
        ),
      ),
    );
    expect(find.text('Big Ben'), findsOneWidget);
    expect(find.text('51.50000, -0.12000 · ± 20 m'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('location-open')));
    await tester.pump();
    expect(opened.single, startsWith('https://www.openstreetmap.org/?mlat=51.5'));
  });

  testWidgets('a live location says when it ends, or that it has', (tester) async {
    await tester.pumpWidget(
      _app(
        LocationCard(
          location: _place(liveUntil: BigInt.one, lat: null),
          sender: 'Ann',
        ),
      ),
    );
    expect(find.textContaining('Live location ended'), findsOneWidget);
    expect(find.textContaining('No place sent yet'), findsOneWidget);
    expect(find.byKey(const ValueKey('location-open')), findsNothing);
  });
}
