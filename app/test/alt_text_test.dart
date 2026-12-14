import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/picture_edit/editor.dart';
import 'package:miscord/src/rust/api/timeline.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/message_tile.dart';
import 'package:miscord/src/timeline/timeline_controller.dart';
import 'package:miscord/src/timeline/uploads.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Records each file's alt text as it's sent.
class _Recorder implements RoomTimeline {
  final sent = <(String, String?)>[];

  @override
  Stream<List<TimelineDiff>> watch() => const Stream.empty();

  @override
  Stream<List<String>> watchTyping() => const Stream.empty();

  @override
  Future<bool> previewsAllowed() async => false;

  @override
  Future<bool> bundledPreviewsAllowed() async => false;

  @override
  Future<void> sendBytes({
    required List<int> data,
    required String filename,
    Draft? caption,
    String? replyTo,
    required UploadOptions options,
  }) async => sent.add((filename, options.altText));

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// A 1×1 PNG, so the card's preview draws.
final _png = Uint8List.fromList([
  0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x48, 0x44, 0x52, //
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1f, 0x15, 0xc4,
  0x89, 0x00, 0x00, 0x00, 0x0d, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9c, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0d, 0x0a, 0x2d, 0xb4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4e, 0x44, 0xae,
  0x42, 0x60, 0x82,
]);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a picture described in the tray is sent with its alt text; other files without', (tester) async {
    final timeline = _Recorder();
    final controller = TimelineController(timeline);
    addTearDown(controller.dispose);
    final picture = PendingUpload.bytes(_png, name: 'cat.png');
    final notes = PendingUpload.bytes(Uint8List(4), name: 'notes.txt');
    controller.attach([picture, notes]);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: AttachmentTray(files: controller.attachments, onRemove: controller.detach),
        ),
      ),
    );
    // Only the picture can be described.
    expect(find.byKey(const ValueKey('describe-upload')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('describe-upload')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('alt-text')), '  A cat asleep on a keyboard ');
    await tester.tap(find.byKey(const ValueKey('alt-text-save')));
    await tester.pumpAndSettle();
    expect(picture.altText, 'A cat asleep on a keyboard');
    expect(find.text('A cat asleep on a keyboard'), findsOneWidget, reason: 'shown on its card');

    await controller.submit('');
    expect(timeline.sent, [('cat.png', 'A cat asleep on a keyboard'), ('notes.txt', null)]);
  });

  testWidgets('a picture\'s alt text is read out, shown on hover, and opened from its badge', (tester) async {
    const alt = 'A heron standing in the reeds';
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Scaffold(
          body: Center(
            child: AltText(alt: alt, child: SizedBox(width: 200, height: 120)),
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel(alt), findsOneWidget);
    expect(find.byTooltip(alt), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('alt-badge')));
    await tester.pumpAndSettle();
    expect(find.text('Description'), findsOneWidget);
    expect(find.text(alt), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a picture edited in the tray goes instead, its alt text kept, and edits again from the original', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final encoded = <(int, int)>[];
    final before = pictureEncoder;
    addTearDown(() => pictureEncoder = before);
    pictureEncoder = (rgba, w, h) async {
      encoded.add((w, h));
      return (Uint8List.fromList([7, 7, 7]), 'jpg');
    };
    final timeline = _Recorder();
    final controller = TimelineController(timeline);
    addTearDown(controller.dispose);
    final picture = PendingUpload.bytes(File('test/fixtures/landscape.png').readAsBytesSync(), name: 'view.png')
      ..altText = 'Hills at dusk';
    controller.attach([picture]);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: ListenableBuilder(
            listenable: controller,
            builder: (_, _) => AttachmentTray(
              files: controller.attachments,
              onRemove: controller.detach,
              onReplace: controller.replaceAttachment,
            ),
          ),
        ),
      ),
    );
    Future<void> edit(Future<void> Function() inEditor) async {
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('edit-upload')));
        for (var i = 0; i < 40 && find.text('Edit picture').evaluate().isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
      await inEditor();
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('picture-done')));
        for (var i = 0; i < 40 && find.text('Edit picture').evaluate().isNotEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await tester.pump();
        }
      });
      await tester.pumpAndSettle();
    }

    await edit(() async {
      await tester.tap(find.byTooltip('Turn right'));
      await tester.pumpAndSettle();
    });
    final edited = controller.attachments.single;
    expect(edited.name, 'view.jpg');
    expect(edited.bytes, [7, 7, 7]);
    expect(edited.altText, 'Hills at dusk');
    expect(edited.edit!.quarterTurns, 1);
    expect(encoded.single, (450, 800), reason: 'turned');

    // Again: from the original, the turn still there.
    await edit(() async {
      await tester.tap(find.byTooltip('Turn right'));
      await tester.pumpAndSettle();
    });
    expect(controller.attachments.single.edit!.quarterTurns, 2);
    expect(controller.attachments.single.original, same(picture));
    expect(encoded.last, (800, 450));

    await controller.submit('');
    expect(timeline.sent, [('view.jpg', 'Hills at dusk')]);
  });
}
