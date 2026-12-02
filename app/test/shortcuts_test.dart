import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/server_folders.dart';
import 'package:miscord/src/shortcuts.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/room_view.dart';

import 'screenshots/fake_client.dart';

const _places = [
  NavPlace('!a', unread: false, mentioned: false),
  NavPlace('!b', unread: true, mentioned: false),
  NavPlace('!c', unread: false, mentioned: false),
  NavPlace('!d', unread: true, mentioned: true),
];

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

String? _openRoom(WidgetTester tester) {
  final view = find.byType(RoomView);
  return view.evaluate().isEmpty ? null : tester.widget<RoomView>(view).roomId;
}

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key, {List<LogicalKeyboardKey> held = const []}) async {
  for (final k in held) {
    await tester.sendKeyDownEvent(k);
  }
  await tester.sendKeyEvent(key);
  for (final k in held.reversed) {
    await tester.sendKeyUpEvent(k);
  }
  await _settle(tester);
}

void main() {
  group('stepPlace', () {
    test('goes down and up, round past the ends', () {
      expect(stepPlace(_places, '!a', 1), '!b');
      expect(stepPlace(_places, '!d', 1), '!a');
      expect(stepPlace(_places, '!a', -1), '!d');
    });

    test('from nowhere starts at the top going down, the bottom going up', () {
      expect(stepPlace(_places, null, 1), '!a');
      expect(stepPlace(_places, '!elsewhere', -1), '!d');
    });

    test('only unread or mentioned ones when asked', () {
      expect(stepPlace(_places, '!b', 1, where: (p) => p.unread), '!d');
      expect(stepPlace(_places, '!d', 1, where: (p) => p.unread), '!b');
      expect(stepPlace(_places, '!a', -1, where: (p) => p.mentioned), '!d');
      expect(stepPlace(_places, '!d', 1, where: (p) => p.mentioned), isNull);
      expect(stepPlace(const [], null, 1), isNull);
    });
  });

  test('servers go Home first, then down the rail with folders in their order', () {
    final servers = sampleServers.servers;
    final order = railOrder(servers, [
      const ServerFolder(id: 'f', servers: ['!hike', '!rust']),
    ]);
    expect(order, [null, '!haven', '!hike', '!rust', '!art', '!book']);
    expect(stepServer(order, '!book', 1), isNull);
    expect(stepServer(order, null, -1), '!book');
    expect(stepServer(order, '!haven', 1), '!hike');
  });

  test('server places skip voice channels and those not joined', () {
    final ids = [for (final p in serverPlaces(sampleServers.servers.first)) p.id];
    expect(ids, contains('!gamenight'));
    expect(ids, isNot(contains('!hangout')));
    expect(ids, isNot(contains('!lfg')));
    expect(ids.take(3), ['!welcome', '!announcements', '!general']);
  });

  testWidgets('Alt+arrows go through channels, Shift for the unread', (tester) async {
    await _open(tester);
    await tester.tap(find.byTooltip('Nerd Haven'));
    await _settle(tester);
    await tester.tap(find.text('general'));
    await _settle(tester);
    expect(_openRoom(tester), '!general');

    await _press(tester, LogicalKeyboardKey.arrowDown, held: [LogicalKeyboardKey.altLeft]);
    expect(_openRoom(tester), '!showcase');
    await _press(tester, LogicalKeyboardKey.arrowUp, held: [LogicalKeyboardKey.altLeft]);
    expect(_openRoom(tester), '!general');

    // memes is muted, so the next unread after showcase is round to general.
    await _press(
      tester,
      LogicalKeyboardKey.arrowDown,
      held: [LogicalKeyboardKey.altLeft, LogicalKeyboardKey.shiftLeft],
    );
    expect(_openRoom(tester), '!showcase');
    await _press(
      tester,
      LogicalKeyboardKey.arrowDown,
      held: [LogicalKeyboardKey.altLeft, LogicalKeyboardKey.shiftLeft],
    );
    expect(_openRoom(tester), '!general');
  });

  testWidgets('Ctrl+Alt+arrows go through servers', (tester) async {
    await _open(tester);
    expect(find.text('general'), findsNothing);
    await _press(
      tester,
      LogicalKeyboardKey.arrowDown,
      held: [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.altLeft],
    );
    expect(find.text('Nerd Haven'), findsWidgets);
    expect(find.text('general'), findsOneWidget);
  });

  testWidgets('Ctrl+/ lists the shortcuts, Escape marks read', (tester) async {
    final client = await _open(tester);
    await _press(tester, LogicalKeyboardKey.slash, held: [LogicalKeyboardKey.controlLeft]);
    expect(find.text('Keyboard shortcuts'), findsOneWidget);
    expect(find.text('Previous or next unread channel'), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await _settle(tester);
    expect(find.text('Keyboard shortcuts'), findsNothing);

    await tester.tap(find.byTooltip('Nerd Haven'));
    await _settle(tester);
    await tester.tap(find.text('general'));
    await _settle(tester);
    await _press(tester, LogicalKeyboardKey.escape);
    expect(client.markedRead, ['!general']);
    await _press(tester, LogicalKeyboardKey.escape, held: [LogicalKeyboardKey.shiftLeft]);
    expect(client.markedRead, ['!general', '!haven']);
  });

  testWidgets('typing with nothing focused starts a message', (tester) async {
    final client = await _open(tester);
    await tester.tap(find.byTooltip('Nerd Haven'));
    await _settle(tester);
    await tester.tap(find.text('general'));
    await _settle(tester);
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await _press(tester, LogicalKeyboardKey.keyH);
    final field = tester.widget<EditableText>(find.byType(EditableText).last);
    expect(field.controller.text, 'h');
    expect(field.focusNode.hasFocus, isTrue);

    // From the box too, once it has no use for Escape.
    await _press(tester, LogicalKeyboardKey.escape);
    expect(client.markedRead, ['!general']);
  });
}
