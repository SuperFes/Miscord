import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/picture_edit/edit.dart';
import 'package:miscord/src/picture_edit/editor.dart';
import 'package:miscord/src/theme.dart';

final _landscape = File('test/fixtures/landscape.png').readAsBytesSync();
final _gif = File('test/fixtures/animated.gif').readAsBytesSync();

/// What the editor handed the encoder: the rendered size.
final _encoded = <(int, int)>[];

Future<(Uint8List, String)?> _fakeEncode(Uint8List rgba, int width, int height) async {
  expect(rgba.length, width * height * 4);
  _encoded.add((width, height));
  return (Uint8List.fromList([1, 2, 3]), 'jpg');
}

/// A button that opens the editor on [bytes]; what it gives back lands in
/// [results].
Future<List<EditedPicture?>> _open(
  WidgetTester tester,
  Uint8List bytes,
  PictureFrame frame, {
  Set<EditTool> tools = const {},
  Size size = const Size(1000, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _encoded.clear();
  final results = <EditedPicture?>[];
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async =>
                results.add(await editPicture(context, bytes, 'Holiday.png', frame, tools: tools, encode: _fakeEncode)),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.runAsync(() async {
    await tester.tap(find.text('open'));
    // Decoding happens off the fake clock.
    for (var i = 0; i < 20 && find.text('Done').evaluate().isEmpty && results.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump();
    }
  });
  await tester.pumpAndSettle();
  return results;
}

Future<void> _done(WidgetTester tester) async {
  await tester.runAsync(() async {
    await tester.tap(find.byKey(const ValueKey('picture-done')));
    for (var i = 0; i < 40 && find.byKey(const ValueKey('picture-done')).evaluate().isNotEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await tester.pump();
    }
  });
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => editPickedPictures = true);

  testWidgets('an avatar is cropped square and saved afresh', (tester) async {
    final results = await _open(tester, _landscape, PictureFrame.avatar);
    expect(find.text('Edit avatar'), findsOneWidget);
    await _done(tester);
    final (w, h) = _encoded.single;
    expect(w, h, reason: 'square');
    expect(results.single!.filename, 'Holiday.jpg');
    expect(results.single!.bytes, [1, 2, 3]);
  });

  testWidgets('turned, a banner stays a banner', (tester) async {
    await _open(tester, _landscape, PictureFrame.serverBanner);
    await tester.tap(find.byTooltip('Turn right'));
    await tester.pumpAndSettle();
    await _done(tester);
    final (w, h) = _encoded.single;
    expect(w / h, closeTo(16 / 9, 0.02));
  });

  testWidgets('a sticker can be any shape, or one picked', (tester) async {
    await _open(tester, _landscape, PictureFrame.sticker);
    // Any shape: the whole picture, turned.
    await tester.tap(find.byTooltip('Turn right'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Square'));
    await tester.pumpAndSettle();
    await _done(tester);
    final (w, h) = _encoded.single;
    expect(w, h);
  });

  testWidgets('dragging the crop moves it, and Undo brings it back', (tester) async {
    final results = await _open(tester, _landscape, PictureFrame.avatar);
    final stage = tester.getCenter(find.byType(CustomPaint).first);
    await tester.dragFrom(stage, const Offset(-400, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    await tester.dragFrom(stage, const Offset(-400, 0));
    await tester.pumpAndSettle();
    await _done(tester);
    // Moved as far left as it goes: the crop starts at the picture's edge.
    expect(results.single!.edit.crop.left, 0);
  });

  testWidgets('cancelled, nothing comes back', (tester) async {
    final results = await _open(tester, _landscape, PictureFrame.icon);
    await tester.runAsync(() async {
      await tester.tap(find.text('Cancel'));
      for (var i = 0; i < 20 && results.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    expect(results, [null]);
    expect(_encoded, isEmpty);
  });

  testWidgets('a picture that moves goes as it is', (tester) async {
    final results = await _open(tester, _gif, PictureFrame.emoji);
    expect(find.text('Done'), findsNothing);
    expect(results.single!.bytes, _gif);
  });

  testWidgets('sending: drawn on and part hidden, on a phone', (tester) async {
    final results = await _open(
      tester,
      _landscape,
      PictureFrame.message,
      tools: {EditTool.draw, EditTool.hide},
      size: const Size(400, 800),
    );
    await tester.tap(find.text('Draw'));
    await tester.pumpAndSettle();
    final stage = tester.getCenter(find.byType(CustomPaint).first);
    await tester.dragFrom(stage, const Offset(60, 30));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hide'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Black out'));
    await tester.dragFrom(stage - const Offset(40, 40), const Offset(50, 50));
    await tester.pumpAndSettle();
    await _done(tester);
    final edit = results.single!.edit;
    expect(edit.strokes, hasLength(1));
    expect(edit.hidden.single.black, isTrue);
  });
}
