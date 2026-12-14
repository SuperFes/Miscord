import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/picture_edit/edit.dart';

/// A 4×2 picture: red and green on top, blue and white below, each a 2×1
/// block.
Future<ui.Image> _quarters() {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  void block(double x, double y, Color color) => canvas.drawRect(Rect.fromLTWH(x, y, 2, 1), Paint()..color = color);
  block(0, 0, const Color(0xFFFF0000));
  block(2, 0, const Color(0xFF00FF00));
  block(0, 1, const Color(0xFF0000FF));
  block(2, 1, const Color(0xFFFFFFFF));
  return recorder.endRecording().toImage(4, 2);
}

const _frame = PictureFrame(maxSide: 4096, label: 'test');

/// Each pixel of [image], by row, as names.
Future<List<List<String>>> _pixels(ui.Image image) async {
  final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  String name(int r, int g, int b) => switch ((r > 128, g > 128, b > 128)) {
    (true, false, false) => 'R',
    (false, true, false) => 'G',
    (false, false, true) => 'B',
    (true, true, true) => 'W',
    (false, false, false) => 'K',
    _ => '?',
  };
  return [
    for (var y = 0; y < image.height; y++)
      [
        for (var x = 0; x < image.width; x++)
          name(
            data.getUint8((y * image.width + x) * 4),
            data.getUint8((y * image.width + x) * 4 + 1),
            data.getUint8((y * image.width + x) * 4 + 2),
          ),
      ],
  ];
}

Future<List<List<String>>> _render(PictureEdit edit) async {
  final image = await _quarters();
  return _pixels(await renderEdited(image, edit, _frame));
}

void main() {
  test('left alone, it comes out as it was', () async {
    expect(await _render(const PictureEdit()), [
      ['R', 'R', 'G', 'G'],
      ['B', 'B', 'W', 'W'],
    ]);
  });

  test('turned a quarter right, the left side goes to the top', () async {
    expect(await _render(const PictureEdit().turn(1)), [
      ['B', 'R'],
      ['B', 'R'],
      ['W', 'G'],
      ['W', 'G'],
    ]);
  });

  test('flipped, then turned: as the picture on screen was turned', () async {
    final flipped = const PictureEdit().flip();
    expect(await _render(flipped), [
      ['G', 'G', 'R', 'R'],
      ['W', 'W', 'B', 'B'],
    ]);
    expect(await _render(flipped.turn(1)), [
      ['W', 'G'],
      ['W', 'G'],
      ['B', 'R'],
      ['B', 'R'],
    ]);
    // Four turns come back round.
    expect(flipped.turn(4).quarterTurns, flipped.quarterTurns);
  });

  test('a crop keeps its part through turns', () async {
    // The top right quarter: green.
    final edit = const PictureEdit(crop: Rect.fromLTWH(0.5, 0, 0.5, 0.5));
    expect(await _render(edit), [
      ['G', 'G'],
    ]);
    expect(await _render(edit.turn(1)), [
      ['G'],
      ['G'],
    ]);
    expect(await _render(edit.flip().turn(3)), [
      ['G'],
      ['G'],
    ]);
  });

  test('a part blacked out stays where it was put', () async {
    final edit = const PictureEdit(hidden: [Hidden(Rect.fromLTWH(0, 0, 0.5, 0.5), black: true)]);
    expect((await _render(edit))[0], ['K', 'K', 'G', 'G']);
    expect((await _render(edit.turn(1)))[0], ['B', 'K']);
  });

  test('crops fit the shape they\'re shown in', () {
    expect(PictureEdit.fitted(const Size(400, 200), 1), const Rect.fromLTWH(0.25, 0, 0.5, 1));
    expect(PictureEdit.fitted(const Size(100, 400), 1), const Rect.fromLTWH(0, 0.375, 1, 0.25));
    expect(PictureEdit.fitted(const Size(100, 400), null), const Rect.fromLTWH(0, 0, 1, 1));
    const edit = PictureEdit(crop: Rect.fromLTWH(0, 0, 0.5, 1));
    expect(edit.outputSize(const Size(8000, 2000), 2048), const Size(2048, 1024));
  });

  test('toning reads back what was saved, kept to its range', () {
    const tone = Tone(brightness: -0.4, blur: 0.5, dim: 0.3);
    expect(Tone.fromJson(tone.toJson()), tone);
    expect(Tone.fromJson({'brightness': 9, 'blur': -2, 'tint': 'red'}), const Tone(brightness: 1));
    expect(Tone.none.matrix, isNull);
  });
}
