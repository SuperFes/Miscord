import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/message_tile.dart';

// A 1×1 PNG, still, so the dialog can settle.
final _picture = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

void main() {
  testWidgets('a picture opened full size closes with a tap beside it, not on it', (tester) async {
    late BuildContext home;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) {
            home = context;
            return const SizedBox();
          },
        ),
      ),
    );
    final image = MemoryImage(_picture);
    await tester.runAsync(() => precacheImage(image, home));
    showImageViewer(home, Future.value(image), filename: 'cat.png');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('cat.png'), findsOneWidget);

    await tester.tap(find.byType(Image));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('cat.png'), findsOneWidget, reason: 'a tap on the picture keeps it open');

    // Beside the picture, though over the zoomable area that fills the screen.
    await tester.tapAt(tester.getCenter(find.byType(Image)) + const Offset(-200, 100));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('cat.png'), findsNothing);
  });
}
