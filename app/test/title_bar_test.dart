import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/title_bar.dart';

void main() {
  test('Windows is told the theme\'s colours as COLORREFs, red in the low byte', () {
    expect(TitleBar.colorRef(const Color(0xff112233)), 0x00332211);
    final dark = buildTheme(Brightness.dark).extension<MiscordColors>()!;
    final paint = TitleBar.colours(Brightness.dark, dark);
    expect(paint['dark'], isTrue);
    expect(paint['caption'], TitleBar.colorRef(dark.rail));
    expect(paint['text'], TitleBar.colorRef(Color.alphaBlend(dark.text, dark.rail)));
    final light = buildTheme(Brightness.light).extension<MiscordColors>()!;
    expect(TitleBar.colours(Brightness.light, light)['dark'], isFalse);
    expect(TitleBar.colours(Brightness.light, light)['caption'], isNot(paint['caption']));
  });
}
