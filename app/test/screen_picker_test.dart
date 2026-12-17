import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/screen_picker.dart';

void main() {
  final screen = ShareSource(window: false, id: BigInt.one, title: r'\\.\DISPLAY1');
  final editor = ShareSource(window: true, id: BigInt.two, title: 'Editor');
  final browser = ShareSource(window: true, id: BigInt.from(3), title: 'Browser');

  Future<Future<ScreenPick?> Function()> open(
    WidgetTester tester, {
    List<SoundApp>? apps,
    List<ShareSource>? sources,
  }) async {
    ScreenPick? picked;
    var done = false;
    final asked = <BigInt>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              picked = await pickScreen(
                context,
                sources: sources ?? [screen, editor, browser],
                picture: (s) async {
                  asked.add(s.id);
                  return null;
                },
                soundApps: apps,
              );
              done = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    return () async {
      expect(done, isTrue);
      return picked;
    };
  }

  testWidgets('one screen is picked already; a window is picked from its tab, with whose sound goes along', (
    tester,
  ) async {
    final result = await open(tester, apps: [SoundApp(name: 'Music player')]);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Screen 1'), findsOneWidget, reason: "a screen's own name is a device's");
    expect(find.text('Editor'), findsNothing, reason: 'windows have a tab of their own');

    await tester.tap(find.text('Windows'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Browser'));
    await tester.pump();
    await tester.tap(find.text('Without sound'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('With Music player').last);
    await tester.pumpAndSettle();
    // As last shared, unless picked otherwise.
    expect(find.text('1080p, 30 fps'), findsOneWidget);
    await tester.tap(find.text('1080p, 30 fps'));
    await tester.pumpAndSettle();
    expect(find.text('Source, 60 fps'), findsOneWidget);
    await tester.tap(find.text('1440p, 60 fps').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    final pick = await result();
    expect(pick?.source, browser);
    expect(pick?.sound, const ScreenSound.app(name: 'Music player'));
    expect(pick?.goLive, (height: 1440, fps: 60));
  });

  testWidgets('with no screens to list, the windows show; nothing picked, nothing shares; cancelled, none', (
    tester,
  ) async {
    final result = await open(tester, sources: [editor, browser]);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Editor'), findsOneWidget);
    expect(find.text('Sound'), findsNothing, reason: 'no sound goes with it here');
    final share = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Share'));
    expect(share.onPressed, isNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await result(), isNull);
  });

  testWidgets('a double tap shares at once', (tester) async {
    final result = await open(tester);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Windows'));
    await tester.pumpAndSettle();
    final editorTile = find.text('Editor');
    await tester.tap(editorTile);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(editorTile);
    await tester.pumpAndSettle();
    final pick = await result();
    expect(pick?.source, editor);
    expect(pick?.sound, const ScreenSound.none());
    expect(pick?.goLive, (height: 1080, fps: 30));
  });
}
