import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/widgets/escape_pages.dart';

void main() {
  Future<NavigatorState> app(WidgetTester tester) async {
    final key = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: key,
        builder: (context, child) => EscapeLeavesPages(child: child!),
        home: const Scaffold(body: Text('home')),
      ),
    );
    return key.currentState!;
  }

  testWidgets('Escape leaves a page, but not the first', (tester) async {
    final nav = await app(tester);
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: TextButton(autofocus: true, onPressed: () {}, child: const Text('a setting')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('a setting'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('a setting'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('a page that asks before it\'s left still asks', (tester) async {
    final nav = await app(tester);
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => PopScope(
          canPop: false,
          child: Scaffold(
            body: TextButton(autofocus: true, onPressed: () {}, child: const Text('unsaved')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('unsaved'), findsOneWidget);
  });

  testWidgets('a dialog that can\'t be dismissed stays', (tester) async {
    final nav = await app(tester);
    showDialog<void>(
      context: nav.context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: TextButton(autofocus: true, onPressed: () {}, child: const Text('working')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('from a box on a page too, but a menu open on it closes first', (tester) async {
    final nav = await app(tester);
    final menu = MenuController();
    nav.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Column(
            children: [
              const TextField(autofocus: true),
              MenuAnchor(
                controller: menu,
                menuChildren: [MenuItemButton(onPressed: () {}, child: const Text('an item'))],
                child: const Text('menu'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    menu.open();
    await tester.pumpAndSettle();
    expect(find.text('an item'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('an item'), findsNothing);
    expect(find.text('menu'), findsOneWidget, reason: 'the menu closed, the page stayed');

    await tester.showKeyboard(find.byType(TextField));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('menu'), findsNothing);
  });
}
