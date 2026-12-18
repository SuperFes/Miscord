import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/clock.dart';
import 'package:miscord/src/rust/api/checklists.dart';
import 'package:miscord/src/rust/api/lfg.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/lfg.dart';

final _now = DateTime(2026, 12, 18, 18);

LfgGroup _group({int slots = 3, DateTime? at, String? note}) => LfgGroup(
  game: 'Helldivers 2',
  slots: slots,
  atMs: at == null ? null : BigInt.from(at.millisecondsSinceEpoch),
  note: note,
);

class _Room {
  var roster = const LfgRoster(players: ['@kai:x'], waiting: []);
  final sent = <bool>[];
  final changed = StreamController<ChecklistTicked>.broadcast();
  var asked = 0;
  var fail = false;

  LfgActions get actions => (
    roomId: '!r',
    me: '@me:x',
    roster: (eventId) async {
      asked++;
      return roster;
    },
    join: (eventId, join) async {
      if (fail) throw Exception('no');
      sent.add(join);
    },
    changed: () => changed.stream,
  );
}

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  home: Scaffold(body: child),
);

String _name(String id) => switch (id) {
  '@kai:x' => 'Kai',
  '@me:x' => 'Me',
  '@sam:x' => 'Sam',
  '@jo:x' => 'Jo',
  _ => id,
};

LfgCard _card(_Room room, LfgGroup group, {bool mine = false, List<String>? errors}) => LfgCard(
  group: group,
  eventId: r'$lfg',
  postedMs: _now.subtract(const Duration(minutes: 5)).millisecondsSinceEpoch,
  mine: mine,
  nameOf: _name,
  actions: room.actions,
  onError: errors?.add,
);

String _status(WidgetTester tester) => tester.widget<Text>(find.byKey(const ValueKey('lfg-status'))).data!;

void main() {
  setUp(() => clock = () => _now);
  tearDown(() => clock = DateTime.now);

  testWidgets('a group shows who is in, joins at once, and follows joins for it', (tester) async {
    final room = _Room();
    final errors = <String>[];
    await tester.pumpWidget(_app(_card(room, _group(note: 'Bring mics'), errors: errors)));
    await tester.pump();
    expect(find.text('Helldivers 2'), findsOneWidget);
    expect(find.text('Bring mics'), findsOneWidget);
    expect(_status(tester), 'Looking for group · 1 of 3');
    expect(find.text('Kai'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('lfg-join')));
    await tester.pump();
    expect(room.sent, [true]);
    expect(find.byKey(const ValueKey('lfg-leave')), findsOneWidget);

    // Another post's join isn't ours; ours is looked at again.
    room.roster = const LfgRoster(players: ['@kai:x', '@me:x', '@sam:x'], waiting: ['@jo:x']);
    room.changed.add(const ChecklistTicked(roomId: '!r', eventId: r'$other'));
    await tester.pump();
    expect(room.asked, 1);
    room.changed.add(const ChecklistTicked(roomId: '!r', eventId: r'$lfg'));
    await tester.pump();
    await tester.pump();
    expect(room.asked, 2);
    expect(_status(tester), 'Looking for group · 3 of 3 · Full');
    expect(find.text('Waiting: Jo'), findsOneWidget);

    // Leaving that fails puts the button back.
    room.fail = true;
    await tester.tap(find.byKey(const ValueKey('lfg-leave')));
    await tester.pump();
    await tester.pump();
    expect(errors, hasLength(1));
    expect(find.byKey(const ValueKey('lfg-leave')), findsOneWidget);
  });

  testWidgets('a full group offers its waitlist, and its poster no button', (tester) async {
    final room = _Room()..roster = const LfgRoster(players: ['@kai:x', '@sam:x'], waiting: []);
    await tester.pumpWidget(_app(_card(room, _group(slots: 2))));
    await tester.pump();
    expect(find.text('Join the waitlist'), findsOneWidget);

    await tester.pumpWidget(
      _app(_card(room..roster = const LfgRoster(players: ['@me:x'], waiting: []), _group(), mine: true)),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('lfg-join')), findsNothing);
    expect(find.text("You posted this, so you're in"), findsOneWidget);
  });

  testWidgets('a group is over two hours after its time', (tester) async {
    final room = _Room();
    await tester.pumpWidget(_app(_card(room, _group(at: _now.add(const Duration(hours: 1))))));
    await tester.pump();
    expect(_status(tester), 'Looking for group · today at 7:00 PM · 1 of 3');
    expect(find.byKey(const ValueKey('lfg-join')), findsOneWidget);

    await tester.pumpWidget(_app(_card(room, _group(at: _now.subtract(const Duration(hours: 3))))));
    await tester.pump();
    expect(_status(tester), 'Looking for group · today at 3:00 PM · 1 of 3 · Over');
    expect(find.byKey(const ValueKey('lfg-join')), findsNothing);
  });

  testWidgets('a new group takes a game, players and a note', (tester) async {
    final sent = <(String, int, DateTime?, String?)>[];
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => CreateLfgDialog(send: (game, slots, at, note) async => sent.add((game, slots, at, note))),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final post = find.byKey(const ValueKey('lfg-send'));
    expect(tester.widget<FilledButton>(post).onPressed, isNull);

    await tester.enterText(find.byKey(const ValueKey('lfg-game')), ' Deep Rock ');
    await tester.tap(find.byKey(const ValueKey('lfg-fewer')));
    await tester.tap(find.byKey(const ValueKey('lfg-fewer')));
    await tester.pump();
    expect(find.text('2 players, you included'), findsOneWidget);
    expect(tester.widget<IconButton>(find.byKey(const ValueKey('lfg-fewer'))).onPressed, isNull);
    await tester.enterText(find.byKey(const ValueKey('lfg-note')), 'Haz 5');
    await tester.pump();
    await tester.tap(post);
    await tester.pumpAndSettle();
    expect(sent, [('Deep Rock', 2, null, 'Haz 5')]);
    expect(find.byType(CreateLfgDialog), findsNothing);
  });
}
