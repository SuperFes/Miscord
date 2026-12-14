import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/room_view.dart';
import 'package:miscord/src/timeline/search.dart';
import 'package:miscord/src/timeline/threads.dart';

import 'screenshots/fake_client.dart';

Future<FakeClient> _channel(WidgetTester tester, {Size size = const Size(1440, 900)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final client = FakeClient();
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

Finder _inPanel(Finder f) => find.descendant(of: find.byType(SearchPanel), matching: f);

Future<void> _search(WidgetTester tester, String query) async {
  await tester.enterText(_inPanel(find.byType(TextField)), query);
  await tester.testTextInput.receiveAction(TextInputAction.search);
  await _settle(tester);
}

void main() {
  testWidgets('searches the server\'s joined channels, newest first', (tester) async {
    final client = await _channel(tester);
    await tester.tap(find.text('Search'));
    await _settle(tester);
    await _search(tester, 'space');

    final (query, rooms, _) = client.searches.last;
    expect(query, 'space');
    expect(rooms, containsAll(['!welcome', '!general', '!miscord']));
    expect(rooms, isNot(contains('!lfg')), reason: 'not joined');

    final kai = _inPanel(find.textContaining('Is the space list any faster', findRichText: true));
    final mira = _inPanel(find.textContaining('keep spaces tidy', findRichText: true));
    expect(kai, findsOneWidget);
    expect(tester.getTopLeft(kai).dy, lessThan(tester.getTopLeft(mira).dy));
    expect(_inPanel(find.text('#general')), findsOneWidget);
    expect(_inPanel(find.text('4 results')), findsOneWidget);
  });

  testWidgets('a result here scrolls the channel to it', (tester) async {
    await _channel(tester);
    await tester.tap(find.text('Search'));
    await _settle(tester);
    await _search(tester, 'hierarchy');
    final inChannel = find.descendant(
      of: find.byType(RoomView),
      matching: find.textContaining('space hierarchy fix landed', findRichText: true),
    );
    // Only the result: the message is scrolled out of view up the channel.
    expect(inChannel.hitTestable(), findsOneWidget);
    await tester.tap(_inPanel(find.textContaining('space hierarchy fix landed', findRichText: true)));
    await _settle(tester);
    expect(inChannel.hitTestable(), findsNWidgets(2));
    expect(find.byType(SearchPanel), findsOneWidget, reason: 'results stay open');
  });

  testWidgets('a result in another channel opens it, keeping the results', (tester) async {
    await _channel(tester);
    await tester.tap(find.text('Search'));
    await _settle(tester);
    await _search(tester, 'faster');
    await tester.tap(_inPanel(find.textContaining('Is the space list any faster', findRichText: true)));
    await _settle(tester);
    expect(tester.widget<RoomView>(find.byType(RoomView)).roomId, '!general');
    expect(_inPanel(find.textContaining('Is the space list any faster', findRichText: true)), findsOneWidget);
  });

  testWidgets('a result in a thread opens the thread', (tester) async {
    await _channel(tester);
    await tester.tap(find.text('Search'));
    await _settle(tester);
    await _search(tester, 'blink');
    await tester.tap(_inPanel(find.textContaining('Spaces load in a blink', findRichText: true)));
    await _settle(tester);
    expect(find.byType(ThreadPanel), findsOneWidget);
  });

  testWidgets('"this channel" searches only the channel', (tester) async {
    final client = await _channel(tester);
    await tester.tap(find.text('Search'));
    await _settle(tester);
    await _search(tester, 'space');
    await tester.tap(_inPanel(find.text('#miscord-dev')).first);
    await _settle(tester);
    expect(client.searches.last.$2, ['!miscord']);
    expect(_inPanel(find.textContaining('Is the space list any faster', findRichText: true)), findsNothing);
    expect(_inPanel(find.text('2 results')), findsOneWidget);
  });

  testWidgets('closed and opened again, search comes back with its scope and results, not searching again', (
    tester,
  ) async {
    final client = await _channel(tester);
    await tester.tap(find.text('Search'));
    await _settle(tester);
    await _search(tester, 'space');
    await tester.tap(_inPanel(find.text('#miscord-dev')).first);
    await _settle(tester);
    final searched = client.searches.length;
    expect(_inPanel(find.text('2 results')), findsOneWidget);

    await tester.tap(_inPanel(find.byTooltip('Close')));
    await _settle(tester);
    expect(find.byType(SearchPanel), findsNothing);
    await tester.tap(find.text('Search'));
    await _settle(tester);
    expect(_inPanel(find.text('2 results')), findsOneWidget);
    expect(client.searches.length, searched, reason: 'the results were kept');
    expect(tester.widget<TextField>(_inPanel(find.byType(TextField))).controller!.text, 'space');
  });

  testWidgets('on a phone, search is a page that closes on opening a result', (tester) async {
    await _channel(tester, size: const Size(400, 860));
    await tester.tap(find.byTooltip('Search'));
    await _settle(tester);
    await _search(tester, 'faster');
    await tester.tap(_inPanel(find.textContaining('Is the space list any faster', findRichText: true)));
    await _settle(tester);
    expect(find.byType(SearchPanel), findsNothing);
    expect(tester.widget<RoomView>(find.byType(RoomView)).roomId, '!general');
  });

  test('query words light up where they start a word', () {
    const plain = TextStyle();
    const hit = TextStyle(fontWeight: FontWeight.bold);
    final span = highlightTerms('Spaces and namespace', ['space'], plain, hit);
    final lit = [
      for (final s in span.children!.cast<TextSpan>())
        if (s.style == hit) s.text,
    ];
    expect(lit, ['Space']);
  });

  testWidgets('typing from: suggests people, and the filter narrows the search', (tester) async {
    final client = await _channel(tester);
    await tester.tap(find.text('Search'));
    await _settle(tester);
    // An empty box offers the filters.
    expect(_inPanel(find.text('from:')), findsOneWidget);
    await tester.enterText(_inPanel(find.byType(TextField)), 'space from:ka');
    await tester.pump();
    await tester.tap(_inPanel(find.text('Kai')));
    await tester.pump();
    expect(tester.widget<TextField>(_inPanel(find.byType(TextField))).controller!.text, 'space from:Kai ');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await _settle(tester);
    final (words, _, filters) = client.searches.last;
    expect(words, 'space');
    expect(filters.senders, ['@kai:example.org']);
    expect(_inPanel(find.text('1 result')), findsOneWidget);
  });

  testWidgets('a filter naming no one says so instead of searching', (tester) async {
    final client = await _channel(tester);
    await tester.tap(find.text('Search'));
    await _settle(tester);
    await _search(tester, 'space from:nobody');
    expect(_inPanel(find.textContaining('No one here is called "nobody"')), findsOneWidget);
    expect(client.searches, isEmpty);
  });

  testWidgets('everywhere searches every room', (tester) async {
    final client = await _channel(tester);
    await tester.tap(find.text('Search'));
    await _settle(tester);
    await _search(tester, 'space');
    await tester.tap(_inPanel(find.text('Everywhere')));
    await _settle(tester);
    expect(client.searches.last.$2, isEmpty);
  });

  testWidgets('Ctrl+F opens search while typing a message', (tester) async {
    await _channel(tester);
    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await _settle(tester);
    expect(find.byType(SearchPanel), findsOneWidget);
  });

  testWidgets('arrow keys pick a result and Enter opens it', (tester) async {
    await _channel(tester);
    await tester.tap(find.text('Search'));
    await _settle(tester);
    await _search(tester, 'space');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await _settle(tester);
    // The second result: Lena's, in a thread.
    expect(find.byType(ThreadPanel), findsOneWidget);
  });
}
