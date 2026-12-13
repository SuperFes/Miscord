import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/media.dart';
import 'package:miscord/src/screens/discover_screen.dart';
import 'package:miscord/src/theme.dart';

import 'screenshots/fake_client.dart';

Future<List<String>> _open(WidgetTester tester, FakeClient client, {Set<String> joined = const {}}) async {
  tester.view.physicalSize = const Size(1200, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final opened = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: MediaScope(
        cache: MediaCache(FixtureMedia()),
        child: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => DiscoverScreen(client: client, joined: joined, onOpen: opened.add),
                  ),
                ),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('go'));
  await tester.pumpAndSettle();
  return opened;
}

void main() {
  testWidgets('lists public servers from our homeserver', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    expect(client.discoverCalls.first, (null, '', null));
    expect(find.text('Synth Lab'), findsOneWidget);
    expect(find.text('4,210 members'), findsOneWidget);
    expect(find.text('1 member'), findsOneWidget);
    expect(find.text('Browsing example.org'), findsOneWidget);
  });

  testWidgets('searching asks again with the words', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    await tester.enterText(find.byType(TextField), 'synth');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    expect(client.discoverCalls.last.$2, 'synth');
    expect(find.text('Synth Lab'), findsOneWidget);
    expect(find.text('Bouldering Crew'), findsNothing);
  });

  testWidgets('coming back to Discover shows the same search without asking again', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    await tester.enterText(find.byType(TextField), 'synth');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
    final asked = client.discoverCalls.length;
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'synth'), findsOneWidget);
    expect(find.text('Synth Lab'), findsOneWidget);
    expect(find.text('Bouldering Crew'), findsNothing);
    expect(client.discoverCalls.length, asked, reason: 'fresh enough');
  });

  testWidgets('joining closes Discover and opens the server', (tester) async {
    final client = FakeClient()..madeServer = '!synth';
    final opened = await _open(tester, client);
    await tester.tap(find.widgetWithText(FilledButton, 'Join').at(1));
    await tester.pumpAndSettle();
    expect(client.serverCalls, ['join !synth']);
    expect(opened, ['!synth']);
    expect(find.byType(DiscoverScreen), findsNothing);
  });

  testWidgets('servers that take knocks are asked instead', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    await tester.tap(find.text('Ask to join'));
    await tester.pump();
    expect(client.serverCalls, ['knock !climb example.org']);
    expect(find.text('Asked'), findsOneWidget);
  });

  testWidgets('servers we are in open', (tester) async {
    final client = FakeClient();
    final opened = await _open(tester, client, joined: {'!haven'});
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(opened, ['!haven']);
    expect(client.serverCalls, isEmpty);
  });

  testWidgets('another homeserver\'s directory', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    await tester.tap(find.text('Browsing example.org'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ActionChip, 'matrix.org'));
    await tester.pumpAndSettle();
    expect(client.discoverCalls.last.$1, 'matrix.org');
    expect(find.text('Browsing matrix.org'), findsOneWidget);
  });

  testWidgets('an empty directory explains itself', (tester) async {
    final client = FakeClient()..publicServers = const [];
    await _open(tester, client);
    expect(find.text('No public servers here yet'), findsOneWidget);
  });

  test('counts get thousands separators', () {
    expect(formatCount(7), '7');
    expect(formatCount(1234567), '1,234,567');
  });
}
