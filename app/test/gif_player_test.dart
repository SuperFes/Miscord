import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/attachments.dart';
import 'package:miscord/src/timeline/gif_player.dart';

// Two 4×4 frames, red then blue, 100 ms each, looping forever.
final _gif = base64Decode(
  'R0lGODlhBAAEAIEAAP8AAAAAAAAAAAAAACH/C05FVFNDQVBFMi4wAwEAAAAh+QQACgAAACwAAAAABAAEAAAICQABCBxIsCCAgAAh+QQBCgABACwA'
  'AAAABAAEAIEAAP8AAAAAAAAAAAAICQABCBxIsCCAgAA7',
);

/// Lets frames decode (real time) and show (the test's clock).
Future<void> _run(WidgetTester tester, Duration time) async {
  final end = time.inMilliseconds;
  for (var ms = 0; ms < end; ms += 50) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('a GIF plays a few times, rests with its badge, and plays again when tapped', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Center(
          child: SizedBox.square(
            dimension: 100,
            child: GifPlayer(image: MemoryImage(_gif), onOpen: () => opened++),
          ),
        ),
      ),
    );
    final badge = find.byWidgetPredicate((w) => w is GifBadge && w.paused);
    await _run(tester, const Duration(milliseconds: 300));
    expect(badge, findsNothing, reason: 'playing, with no badge');
    // Tapped while playing: it opens.
    await tester.tap(find.byType(GifPlayer));
    expect(opened, 1);

    // Two frames of 100 ms, three times: resting by a second or so.
    await _run(tester, const Duration(milliseconds: 1500));
    expect(badge, findsOneWidget);

    // Tapped while resting: it plays again, and doesn't open.
    await tester.tap(find.byType(GifPlayer));
    await tester.pump();
    expect(badge, findsNothing);
    expect(opened, 1);
    await _run(tester, const Duration(milliseconds: 1500));
    expect(badge, findsOneWidget);
  });

  testWidgets('with reduced motion a GIF starts resting', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Center(
            child: SizedBox.square(dimension: 100, child: GifPlayer(image: MemoryImage(_gif))),
          ),
        ),
      ),
    );
    await _run(tester, const Duration(milliseconds: 200));
    expect(find.byWidgetPredicate((w) => w is GifBadge && w.paused), findsOneWidget);
  });
}
