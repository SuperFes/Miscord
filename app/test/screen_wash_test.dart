import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/themes.dart';

const _size = Size(200, 400);
const _red = Color(0xFFFF0000);

/// The screen as painted: a red page, a gradient theme's wash over all of
/// it unless [slid] is given, and a pane with a [ScreenWash] backing moved
/// [slid] to the right.
Future<ByteData> _paint(WidgetTester tester, {double? slid}) async {
  tester.view.physicalSize = _size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final boundary = GlobalKey();
  final aurora = gradientPalettes.first.colors;
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark, colors: aurora),
      home: RepaintBoundary(
        key: boundary,
        child: ColoredBox(
          color: _red,
          child: slid == null
              ? const ThemeWash(child: SizedBox.expand())
              : Transform.translate(
                  offset: Offset(slid, 0),
                  child: const ScreenWash(child: SizedBox.expand()),
                ),
        ),
      ),
    ),
  );
  final image = await tester.runAsync(() async {
    final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await render.toImage();
    return (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  });
  return image!;
}

Color _at(ByteData data, int x, int y) {
  final i = (y * _size.width.toInt() + x) * 4;
  return Color.fromARGB(data.getUint8(i + 3), data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2));
}

void main() {
  testWidgets('a sliding pane hides what is under it and its wash lines up with the screen\'s', (tester) async {
    final whole = await _paint(tester);
    final slid = await _paint(tester, slid: 80);
    for (final (x, y) in [(90, 10), (120, 200), (199, 399), (150, 300)]) {
      final pane = _at(slid, x, y);
      expect(pane, isNot(_red), reason: 'at ($x, $y)');
      expect(pane, _at(whole, x, y), reason: 'at ($x, $y)');
    }
    // Left of the pane, the page shows.
    expect(_at(slid, 40, 200), _red);
  });
}
