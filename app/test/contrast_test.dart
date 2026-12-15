import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/themes.dart';

/// What falls short in [c], as "muted on panel 4.1".
List<String> shortfalls(MiscordColors c) {
  final names = ['chat', 'sidebar', 'panel', 'elevated'];
  final found = <String>[];
  final surfaces = textSurfaces(c);
  for (var i = 0; i < surfaces.length; i++) {
    final on = surfaces[i];
    for (final (name, color, minimum) in [
      ('text', c.text, textContrast),
      ('muted', c.textMuted, textContrast),
      ('link', c.link, textContrast),
      ('mention', c.mention, textContrast),
      ('faint', c.textFaint, faintContrast),
    ]) {
      final ratio = contrast(Color.alphaBlend(color, on), on);
      if (ratio < minimum) found.add('$name on ${names[i % names.length]} ${ratio.toStringAsFixed(2)}');
    }
  }
  if (contrast(c.onAccent, c.accent) < textContrast) found.add('on the accent');
  return found;
}

void main() {
  test('every theme\'s text reads at WCAG AA on every surface, as the app shows it', () {
    for (final theme in builtInThemes) {
      final shown = buildTheme(theme.brightness, colors: theme.colors).extension<MiscordColors>()!;
      expect(shortfalls(shown), isEmpty, reason: theme.name);
    }
  });

  test('so does a theme someone made, however pale', () {
    final theme = AppTheme.fromJson(
      'pale',
      '{"name": "Pale", "colors": {"background": "#ffffff", "foreground": "#9a9a9a", "accent": "#ffd0e0"}}',
    )!;
    final shown = buildTheme(theme.brightness, colors: theme.colors).extension<MiscordColors>()!;
    expect(shortfalls(shown), isEmpty);
  });

  test('a theme that already reads well keeps its colours', () {
    final theme = builtInThemes.firstWhere((t) => t.id == 'high-contrast-dark');
    final shown = legibleColors(theme.colors);
    expect(shown.text, theme.colors.text);
    expect(shown.link, theme.colors.link);
  });

  test('a server\'s accent is made readable under its text too', () {
    final c = MiscordColors.dark.withAccent(const Color(0xFF7C5CFF));
    expect(contrast(c.onAccent, c.accent), greaterThanOrEqualTo(textContrast));
  });
}
