import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/limits.dart';
import 'package:miscord/src/rust/api/screen.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/composer.dart';
import 'package:miscord/src/timeline/timeline_controller.dart';
import 'package:miscord/src/widgets/screen_picker.dart';

import 'screenshots/fake_client.dart';

ServerLimits _limits({int? upload, int? height, int? fps}) => ServerLimits(
  upload: upload == null ? null : BigInt.from(upload),
  message: BigInt.from(65536),
  streamHeight: height,
  streamFps: fps,
);

void main() {
  tearDown(() => serverLimits.value = null);

  test('sizes read as people say them', () {
    expect(sizeText(100 << 20), '100 MB');
    expect(sizeText(1536 << 10), '1.5 MB');
    expect(sizeText(64 << 10), '64 KB');
    expect(sizeText(2 << 30), '2 GB');
    expect(sizeText(1300), '1.3 KB');
  });

  test('a stream is within what the server says, or anything goes', () {
    expect(streamAllowed(1440, 60, null), isTrue);
    expect(streamAllowed(0, 60, null), isTrue);
    final capped = _limits(height: 1080, fps: 30);
    expect(streamAllowed(1080, 30, capped), isTrue);
    expect(streamAllowed(720, 30, capped), isTrue);
    expect(streamAllowed(1080, 60, capped), isFalse);
    expect(streamAllowed(1440, 30, capped), isFalse);
    // The source's own size could be anything.
    expect(streamAllowed(0, 30, capped), isFalse);
    expect(streamWithin(1440, 60, capped), (1080, 30));
    expect(streamWithin(0, 60, capped), (1080, 30));
    expect(streamWithin(720, 60, capped), (720, 30));
    expect(streamWithin(0, 60, null), (0, 60));
  });

  testWidgets('a message too long for the server says so, as the server\'s, and waits', (tester) async {
    final timeline = FakeTimeline(const [])..over = (text) => text.length > 5000 ? 2048 : 0;
    final controller = TimelineController(timeline);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: Composer(controller: controller, roomName: 'dev', onError: (_) {}),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'a' * 6000);
    await tester.pump();
    expect(find.text('2 KB too long: your server takes messages up to 64 KB.'), findsOneWidget);
    // Send isn't offered, and Enter doesn't send.
    expect(find.byIcon(Icons.send_rounded), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(timeline.drafts, isEmpty);

    // Cut down, it goes.
    await tester.enterText(find.byType(TextField), 'a' * 4500);
    await tester.pump();
    expect(find.textContaining('too long'), findsNothing);
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();
    expect(timeline.drafts.single.text, 'a' * 4500);
  });

  testWidgets('sharper streams than the server allows show, greyed, with its limit', (tester) async {
    serverLimits.value = _limits(height: 1080, fps: 30);
    ScreenPick? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => picked = await pickScreen(
                context,
                sources: [ShareSource(id: BigInt.one, title: 'Desktop', window: false)],
                picture: (_) async => null,
                goLive: (height: 1440, fps: 60),
              ),
              child: const Text('share'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('share'));
    await tester.pumpAndSettle();
    expect(find.text('This server streams up to 1080p, 30 fps.'), findsOneWidget);
    // Asked for sharper than allowed: the sharpest allowed, instead.
    expect(find.text('1080p, 30 fps'), findsOneWidget);

    await tester.tap(find.text('1080p, 30 fps'));
    await tester.pumpAndSettle();
    final sixty = tester.widget<DropdownMenuItem<({int height, int fps})>>(
      find.ancestor(
        of: find.text('1080p, 60 fps').last,
        matching: find.byType(DropdownMenuItem<({int height, int fps})>),
      ),
    );
    expect(sixty.enabled, isFalse);
    final seven = tester.widget<DropdownMenuItem<({int height, int fps})>>(
      find.ancestor(
        of: find.text('720p, 30 fps').last,
        matching: find.byType(DropdownMenuItem<({int height, int fps})>),
      ),
    );
    expect(seven.enabled, isTrue);
    await tester.tap(find.text('720p, 30 fps').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Screen 1'));
    await tester.pump();
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    expect(picked?.goLive, (height: 720, fps: 30));
  });
}
