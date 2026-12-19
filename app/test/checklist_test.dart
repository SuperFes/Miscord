import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/l10n.dart';
import 'package:miscord/src/rust/api/checklists.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/checklists.dart';

const _list = Checklist(
  title: 'Game night',
  items: [
    ChecklistItem(id: '1', text: 'Snacks'),
    ChecklistItem(id: '2', text: 'Dice'),
  ],
  anyone: true,
);

ChecklistTick _tick(String item, bool done) =>
    ChecklistTick(item: item, done: done, by: '@kai:x', atMs: BigInt.from(1));

class _Room {
  var ticks = [_tick('1', true)];
  final sent = <(List<String>, bool)>[];
  final added = <String>[];
  final ticked = StreamController<ChecklistTicked>.broadcast();
  var asked = 0;
  var fail = false;

  ChecklistActions get actions => (
    ticks: (eventId) async {
      asked++;
      return ticks;
    },
    tick: (eventId, items, done) async {
      if (fail) throw Exception('no');
      sent.add((items, done));
    },
    add: (eventId, items) async => added.addAll(items),
    ticked: () => ticked.stream,
  );
}

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  localizationsDelegates: L.localizationsDelegates,
  home: Scaffold(body: child),
);

IconData? _box(WidgetTester tester, String item) => tester
    .widget<Icon>(find.descendant(of: find.byKey(ValueKey('checklist-item-$item')), matching: find.byType(Icon)))
    .icon;

void main() {
  testWidgets('a checklist shows where its items stand, ticks at once, and follows ticks for it', (tester) async {
    final room = _Room();
    final errors = <String>[];
    await tester.pumpWidget(
      _app(
        ChecklistCard(
          list: _list,
          eventId: r'$list',
          mine: false,
          sender: 'Kai',
          actions: room.actions,
          onError: errors.add,
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Game night'), findsOneWidget);
    expect(find.text('1 of 2 done · Anyone can tick'), findsOneWidget);
    expect(_box(tester, '1'), Icons.check_box_rounded);
    expect(_box(tester, '2'), Icons.check_box_outline_blank_rounded);

    // Ticked at once, before the room agrees.
    await tester.tap(find.text('Dice'));
    await tester.pump();
    expect(room.sent.single.$1, ['2']);
    expect(room.sent.single.$2, isTrue);
    expect(find.text('2 of 2 done · Anyone can tick'), findsOneWidget);

    // Another checklist's tick isn't ours; ours is looked at again.
    room.ticks = [_tick('1', false), _tick('2', true)];
    room.ticked.add(const ChecklistTicked(roomId: '!r', eventId: r'$other'));
    await tester.pump();
    expect(room.asked, 1);
    room.ticked.add(const ChecklistTicked(roomId: '!r', eventId: r'$list'));
    await tester.pump();
    await tester.pump();
    expect(room.asked, 2);
    expect(_box(tester, '1'), Icons.check_box_outline_blank_rounded);
    expect(find.text('1 of 2 done · Anyone can tick'), findsOneWidget);

    // A tick that fails goes back, and says so.
    room.fail = true;
    await tester.tap(find.text('Snacks'));
    await tester.pump();
    await tester.pump();
    expect(_box(tester, '1'), Icons.check_box_outline_blank_rounded);
    expect(errors, hasLength(1));
  });

  testWidgets('only its sender ticks a checklist that says so', (tester) async {
    final room = _Room()..ticks = [];
    const theirs = Checklist(
      title: 'Chores',
      items: [ChecklistItem(id: '1', text: 'Dishes')],
      anyone: false,
    );
    await tester.pumpWidget(
      _app(ChecklistCard(list: theirs, eventId: r'$l', mine: false, sender: 'Kai', actions: room.actions)),
    );
    await tester.pump();
    expect(find.text('0 of 1 done · Only Kai can tick'), findsOneWidget);
    await tester.tap(find.text('Dishes'));
    await tester.pump();
    expect(room.sent, isEmpty);

    await tester.pumpWidget(
      _app(ChecklistCard(list: theirs, eventId: r'$l', mine: true, sender: 'Kai', actions: room.actions)),
    );
    await tester.tap(find.text('Dishes'));
    await tester.pump();
    expect(room.sent.single.$1, ['1']);
    expect(room.sent.single.$2, isTrue);
  });

  testWidgets('a new checklist takes a title and items, Enter adding the next, and who may tick', (tester) async {
    final sent = <(String, List<String>, bool)>[];
    await tester.pumpWidget(
      _app(CreateChecklistDialog(send: (title, items, anyone) async => sent.add((title, items, anyone)))),
    );
    final post = find.byKey(const ValueKey('checklist-send'));
    expect(tester.widget<FilledButton>(post).onPressed, isNull);

    await tester.enterText(find.byKey(const ValueKey('checklist-title')), ' Groceries ');
    await tester.enterText(find.byKey(const ValueKey('checklist-item-field-0')), 'Milk');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('checklist-item-field-1')), 'Eggs');
    await tester.tap(find.byKey(const ValueKey('checklist-anyone')));
    await tester.pump();
    expect(find.text('Only you can tick them off.'), findsOneWidget);

    await tester.tap(post);
    await tester.pump();
    expect(sent.single.$1, 'Groceries');
    expect(sent.single.$2, ['Milk', 'Eggs']);
    expect(sent.single.$3, isFalse);
  });

  testWidgets('who ticked each item is said, by name', (tester) async {
    final room = _Room();
    await tester.pumpWidget(
      _app(
        ChecklistCard(
          list: _list,
          eventId: r'$list',
          mine: false,
          sender: 'Sam',
          actions: room.actions,
          nameOf: (id) => id == '@kai:x' ? 'Kai' : id,
        ),
      ),
    );
    await tester.pump();
    expect(
      find.descendant(of: find.byKey(const ValueKey('checklist-item-1')), matching: find.text('Kai')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('checklist-item-2')),
        matching: find.byKey(const ValueKey('checklist-ticked-by')),
      ),
      findsNothing,
      reason: 'not ticked',
    );
  });

  testWidgets('its sender adds items to the end; nobody else is offered to', (tester) async {
    final room = _Room();
    await tester.pumpWidget(
      _app(ChecklistCard(list: _list, eventId: r'$l', mine: false, sender: 'Kai', actions: room.actions)),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('checklist-add')), findsNothing);

    await tester.pumpWidget(
      _app(ChecklistCard(list: _list, eventId: r'$l', mine: true, sender: 'Kai', actions: room.actions)),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('checklist-add')));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('checklist-add-field')), 'Chairs');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(room.added, ['Chairs']);
    expect(
      tester.widget<TextField>(find.byKey(const ValueKey('checklist-add-field'))).controller!.text,
      isEmpty,
      reason: 'ready for the next',
    );
  });
}
