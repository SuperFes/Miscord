import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/pressable.dart';

void main() {
  testWidgets('reached with Tab, pressed with Enter or Space, its menu with Shift+F10, ringed while focused', (
    tester,
  ) async {
    final pressed = <String>[];
    Offset? menuAt;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Material(
          child: Center(
            child: Pressable(
              onTap: () => pressed.add('tap'),
              onMenu: (at) => menuAt = at,
              child: const SizedBox(width: 100, height: 40, child: Text('general')),
            ),
          ),
        ),
      ),
    );
    DecoratedBox? ring() => tester
        .widgetList<DecoratedBox>(find.descendant(of: find.byType(Pressable), matching: find.byType(DecoratedBox)))
        .where((d) => d.position == DecorationPosition.foreground)
        .firstOrNull;
    expect(ring(), isNull);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(ring(), isNotNull, reason: 'the keyboard is on it');

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(pressed, ['tap', 'tap']);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.f10);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(menuAt, tester.getCenter(find.byType(Pressable)));

    await tester.tap(find.text('general'));
    expect(pressed, hasLength(3));
  });

  testWidgets('one item to a screen reader: a button, named by what it holds', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Pressable(onTap: () {}, selected: true, child: const Text('general')),
        ),
      ),
    );
    final data = tester.getSemantics(find.byType(Pressable)).getSemanticsData();
    expect(data.label, 'general');
    expect(data.hasAction(SemanticsAction.tap), isTrue);
    expect(data.hasAction(SemanticsAction.focus), isTrue);
    handle.dispose();
  });
}
