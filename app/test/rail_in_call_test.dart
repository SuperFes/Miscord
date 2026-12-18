import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/server_rail.dart';

import 'screenshots/fake_client.dart';

Future<void> _icon(WidgetTester tester, {required int inCall, bool ours = false}) => tester.pumpWidget(
  MaterialApp(
    theme: buildTheme(Brightness.dark),
    home: Scaffold(
      body: RailIcon(
        tooltip: 'Game Night',
        selected: false,
        onTap: () {},
        inCall: inCall,
        ours: ours,
        child: const Text('G'),
      ),
    ),
  ),
);

void main() {
  test('people in a server\'s calls are counted once each, across its channels and categories', () {
    final server = sampleServers.servers.first;
    final rooms = serverRooms(server).toList();
    expect(rooms, isNotEmpty);
    expect(peopleInCalls(server, const {}), 0);
    expect(
      peopleInCalls(server, {
        '!elsewhere': ['@kai:x'],
      }),
      0,
    );
    expect(
      peopleInCalls(server, {
        rooms.first: ['@kai:x', '@ann:x'],
        rooms.last: ['@kai:x', '@bo:x'],
      }),
      rooms.length == 1 ? 2 : 3,
    );
  });

  testWidgets('a server with people in its calls has a speaker badge, and none without', (tester) async {
    await _icon(tester, inCall: 0);
    expect(find.byKey(const ValueKey('rail-in-call')), findsNothing);
    await _icon(tester, inCall: 2);
    expect(find.byType(InCallBadge), findsOneWidget);
    expect(tester.widget<InCallBadge>(find.byType(InCallBadge)).ours, isFalse);
    expect(find.byTooltip('2 people in voice'), findsOneWidget);
    expect(find.byTooltip('Game Night'), findsOneWidget);
    await _icon(tester, inCall: 2, ours: true);
    expect(tester.widget<InCallBadge>(find.byType(InCallBadge)).ours, isTrue);
  });
}
