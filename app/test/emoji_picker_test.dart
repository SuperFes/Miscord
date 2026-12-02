import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/emoji_picker.dart';

Future<List<String>> _pump(WidgetTester tester) async {
  final picked = <String>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
      home: Scaffold(
        body: Center(child: EmojiGrid(onPick: picked.add)),
      ),
    ),
  );
  return picked;
}

Finder _glyph(String emoji) => find.byWidgetPredicate((w) => w is EmojiGlyph && w.emoji == emoji);

void main() {
  testWidgets('every group is in one list, scrolled through rather than paged', (tester) async {
    final picked = await _pump(tester);
    expect(_glyph('😀'), findsOneWidget);
    expect(find.text('SMILEYS & EMOTION'), findsOneWidget);

    // Not just the first screenful: keep scrolling and the later groups come.
    final list = find.byType(Scrollable).last;
    await tester.dragUntilVisible(_glyph('🐶'), list, const Offset(0, -300));
    expect(_glyph('🐶'), findsOneWidget);
    await tester.tap(_glyph('🐶'));
    expect(picked, ['🐶']);
  });

  testWidgets('a group\'s tab jumps to it and lights up as it is scrolled to', (tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('Flags'));
    await tester.pump();
    await tester.pump();
    expect(_glyph('😀'), findsNothing);
    expect(find.text('FLAGS'), findsOneWidget);
    expect(_glyph('🏁'), findsOneWidget);

    await tester.tap(find.byTooltip('Food & Drink'));
    await tester.pump();
    await tester.pump();
    expect(find.text('FOOD & DRINK'), findsOneWidget);
    expect(_glyph('🍇'), findsOneWidget);
  });

  testWidgets('searching finds emoji by name, Enter picks the first', (tester) async {
    final picked = await _pump(tester);
    await tester.enterText(find.byType(TextField), 'tada');
    await tester.pump();
    expect(_glyph('🎉'), findsOneWidget);
    expect(_glyph('😀'), findsNothing);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    expect(picked, ['🎉']);

    await tester.enterText(find.byType(TextField), 'zzzzqq');
    await tester.pump();
    expect(find.text('No emoji match that.'), findsOneWidget);

    // Cleared, the whole list is back.
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(_glyph('😀'), findsOneWidget);
  });
}
