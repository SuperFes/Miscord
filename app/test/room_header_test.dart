import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/room_view.dart';

void main() {
  testWidgets('on a narrow phone, the panels go under More, and each opens from there', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: Column(
            children: [
              RoomHeader(
                name: 'a-rather-long-channel-name',
                onBack: () {},
                onToggleMembers: () {},
                onToggleThreads: () => opened.add('threads'),
                onTogglePins: () => opened.add('pins'),
                onToggleActivity: () => opened.add('activity'),
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.byTooltip('Threads'), findsNothing);
    for (final (label, panel) in [('Threads', 'threads'), ('Pinned messages', 'pins')]) {
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(opened.last, panel);
      expect(find.text(label), findsNothing, reason: 'the menu closed');
    }
  });
}
