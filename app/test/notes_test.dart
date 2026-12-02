import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/profile_card.dart';

class _Notes implements NoteStore {
  _Notes([this.kept = const {}]);

  Map<String, String> kept;
  final saves = <(String, String)>[];

  @override
  Future<String?> load(String userId) async => kept[userId];

  @override
  Future<void> save(String userId, String text) async {
    saves.add((userId, text));
    kept = {...kept, userId: text};
  }
}

Future<void> _show(WidgetTester tester, NoteStore notes, {bool open = true}) => tester.pumpWidget(
  MaterialApp(
    theme: buildTheme(Brightness.dark),
    home: Scaffold(
      body: Column(
        children: [
          if (open) NoteField(userId: '@kai:x', notes: notes),
          const TextField(key: Key('elsewhere')),
        ],
      ),
    ),
  ),
);

void main() {
  testWidgets('a note shows as kept, and is kept once the field is left', (tester) async {
    final notes = _Notes({'@kai:x': 'Plays bass'});
    await _show(tester, notes);
    await tester.pump();
    expect(find.text('Plays bass'), findsOneWidget);

    await tester.enterText(find.byType(NoteField), '  Plays bass and drums ');
    await tester.pump();
    expect(notes.saves, isEmpty, reason: 'not while writing');
    await tester.tap(find.byKey(const Key('elsewhere')));
    await tester.pump();
    expect(notes.saves, [('@kai:x', 'Plays bass and drums')]);

    // Leaving it again unchanged writes nothing more.
    await tester.tap(find.byType(NoteField));
    await tester.pump();
    await tester.tap(find.byKey(const Key('elsewhere')));
    await tester.pump();
    expect(notes.saves, hasLength(1));
  });

  testWidgets('a card closed while writing still keeps the note', (tester) async {
    final notes = _Notes();
    await _show(tester, notes);
    await tester.pump();
    expect(find.text('Click to add a note'), findsOneWidget);
    await tester.enterText(find.byType(NoteField), 'Owes me a pizza');
    await _show(tester, notes, open: false);
    expect(notes.saves, [('@kai:x', 'Owes me a pizza')]);
  });
}
