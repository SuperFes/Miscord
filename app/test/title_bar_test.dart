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

  test("Plasma's title bar is the rail's colour with the theme's words, active or not", () {
    final dark = buildTheme(Brightness.dark).extension<MiscordColors>()!;
    final scheme = TitleBar.kdeColorScheme(dark);
    String rgb(Color c) {
      final o = Color.alphaBlend(c, dark.rail);
      return [o.r, o.g, o.b].map((v) => (v * 255).round()).join(',');
    }

    // Each group as KDE reads them: "[Group]" (or "[Group][Sub]") then key=value lines.
    final groups = <String, Map<String, String>>{};
    var group = '';
    for (final line in scheme.split('\n')) {
      if (line.startsWith('[')) {
        group = line;
      } else if (line.contains('=')) {
        final at = line.indexOf('=');
        (groups[group] ??= {})[line.substring(0, at)] = line.substring(at + 1);
      }
    }
    expect(groups['[WM]']!['activeBackground'], rgb(dark.rail));
    expect(groups['[WM]']!['activeForeground'], rgb(dark.text));
    expect(groups['[WM]']!['inactiveForeground'], rgb(dark.textMuted));
    expect(groups['[Colors:Header]']!['BackgroundNormal'], rgb(dark.rail));
    expect(groups['[Colors:Header]']!['ForegroundNormal'], rgb(dark.text));
    expect(groups['[Colors:Header][Inactive]']!['ForegroundNormal'], rgb(dark.textMuted));
    expect(RegExp(r'^\d+,\d+,\d+$').hasMatch(groups['[WM]']!['frame']!), isTrue);

    final light = buildTheme(Brightness.light).extension<MiscordColors>()!;
    expect(TitleBar.kdeColorScheme(light), isNot(scheme), reason: 'a theme change is a new scheme');
  });
}
