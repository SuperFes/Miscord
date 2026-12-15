import 'dart:convert';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'widgets/avatar.dart' show parseHexColor;

/// A colour theme to pick in Settings → Appearance.
@immutable
class AppTheme {
  const AppTheme({required this.id, required this.name, required this.colors, this.file});

  final String id;
  final String name;
  final MiscordColors colors;

  /// Where a theme someone made lives; null for the built-in ones.
  final String? file;

  Brightness get brightness => colors.chat.computeLuminance() < 0.4 ? Brightness.dark : Brightness.light;

  static const miscordDark = AppTheme(id: 'miscord-dark', name: 'Miscord Dark', colors: MiscordColors.dark);
  static const miscordLight = AppTheme(id: 'miscord-light', name: 'Miscord Light', colors: MiscordColors.light);

  /// A theme read from a JSON file: a name and colours, where only
  /// `background`, `foreground` and `accent` are needed. The other palette
  /// colours default from those, and any of Miscord's own colours (`rail`,
  /// `sidebar`, `mention`...) can be set directly on top.
  static AppTheme? fromJson(String id, String source, {String? file}) {
    try {
      final json = jsonDecode(source);
      if (json is! Map<String, dynamic>) return null;
      final raw = json['colors'];
      if (raw is! Map<String, dynamic>) return null;
      final colors = {
        for (final MapEntry(:key, :value) in raw.entries)
          if (value is String) key: ?parseHexColor(value),
      };
      final wash = switch (json['gradient']) {
        final List<dynamic> list => [
          for (final value in list.take(4))
            if (value is String) ?parseHexColor(value),
        ],
        _ => const <Color>[],
      };
      final gradient = wash.length >= 2 ? wash : null;
      final background = colors['background'] ?? (gradient == null ? null : averageColor(gradient));
      final foreground = colors['foreground'];
      final accent = colors['accent'];
      if (background == null || foreground == null || accent == null) return null;
      final dark = background.computeLuminance() < 0.4;
      final base = dark ? MiscordColors.dark : MiscordColors.light;
      final palette = ThemePalette(
        id: id,
        name: id,
        brightness: dark ? Brightness.dark : Brightness.light,
        background: background,
        foreground: foreground,
        subtleForeground: colors['subtleForeground'] ?? Color.lerp(foreground, background, 0.5)!,
        red: colors['red'] ?? base.mention,
        orange: colors['orange'] ?? base.warning,
        yellow: colors['yellow'] ?? base.warning,
        green: colors['green'] ?? base.online,
        cyan: colors['cyan'] ?? base.link,
        blue: colors['blue'] ?? base.link,
        purple: colors['purple'] ?? accent,
        magenta: colors['magenta'] ?? accent,
        chromeBackground: colors['chromeBackground'] ?? background,
        chromeBackgroundEmphasis: colors['chromeBackgroundEmphasis'] ?? background,
        chromeForeground: colors['chromeForeground'] ?? foreground,
        border: colors['border'] ?? Color.lerp(background, foreground, 0.2)!,
        accent: accent,
        selectionBackground: colors['selectionBackground'] ?? accent.withAlpha(0x60),
        wash: gradient,
      );
      final name = json['name'];
      return AppTheme(
        id: id,
        name: name is String && name.trim().isNotEmpty ? name.trim() : id,
        colors: palette.colors.withColors(colors),
        file: file,
      );
    } on FormatException {
      return null;
    }
  }
}

/// The themes that come with Miscord: its own, then the palettes from the
/// NED editor's themes.
final List<AppTheme> builtInThemes = [
  AppTheme.miscordDark,
  AppTheme.miscordLight,
  for (final p in [...palettes, ...gradientPalettes]) AppTheme(id: p.id, name: p.name, colors: p.colors),
];

/// An editor-style palette: a background and text, eight hues, and the
/// colours for chrome. Miscord's surfaces are worked out from it.
@immutable
class ThemePalette {
  const ThemePalette({
    required this.id,
    required this.name,
    required this.brightness,
    required this.background,
    required this.foreground,
    required this.subtleForeground,
    required this.red,
    required this.orange,
    required this.yellow,
    required this.green,
    required this.cyan,
    required this.blue,
    required this.purple,
    required this.magenta,
    required this.chromeBackground,
    required this.chromeBackgroundEmphasis,
    required this.chromeForeground,
    required this.border,
    required this.accent,
    required this.selectionBackground,
    this.wash,
  });

  /// A gradient theme's colours, top-left to bottom-right; null for a flat
  /// one. [background] is then their average.
  final List<Color>? wash;

  final String id;
  final String name;
  final Brightness brightness;
  final Color background;
  final Color foreground;
  final Color subtleForeground;
  final Color red;
  final Color orange;
  final Color yellow;
  final Color green;
  final Color cyan;
  final Color blue;
  final Color purple;
  final Color magenta;
  final Color chromeBackground;
  final Color chromeBackgroundEmphasis;
  final Color chromeForeground;
  final Color border;
  final Color accent;
  final Color selectionBackground;

  /// Miscord's surfaces from the palette. The conversation gets the
  /// background; the sidebar and rail are shades of it, darker on dark
  /// themes and tinted towards the text on light ones, as Miscord's own
  /// themes are. Raised surfaces lean towards the text.
  MiscordColors get colors {
    final dark = brightness == Brightness.dark;
    Color toward(Color to, double t) => Color.lerp(background, to, t)!;
    final shade = dark ? const Color(0xFF000000) : foreground;
    return MiscordColors(
      rail: toward(shade, dark ? 0.45 : 0.11),
      sidebar: toward(shade, dark ? 0.22 : 0.06),
      chat: background,
      panel: toward(foreground, dark ? 0.05 : 0.09),
      elevated: dark ? toward(foreground, 0.08) : background,
      border: Color.lerp(toward(foreground, dark ? 0.05 : 0.14), border, 0.3)!,
      hover: foreground.withAlpha(0x0F),
      selected: foreground.withAlpha(dark ? 0x1F : 0x1A),
      text: foreground,
      textMuted: Color.lerp(foreground, subtleForeground, 0.5)!,
      textFaint: subtleForeground,
      accent: accent,
      onAccent: readableOn(accent),
      mention: red,
      online: green,
      warning: yellow,
      link: blue,
      wash: switch (wash) {
        // The surfaces veil the wash as much as they'd differ from the
        // background, so they come out the same where it's the average.
        final colors? => Wash(
          colors,
          rail: shade.withValues(alpha: dark ? 0.45 : 0.11),
          sidebar: shade.withValues(alpha: dark ? 0.22 : 0.06),
          chat: const Color(0x00000000),
        ),
        null => null,
      },
    );
  }
}

/// The average of [colors].
Color averageColor(List<Color> colors) {
  double mean(double Function(Color) of) => colors.map(of).reduce((a, b) => a + b) / colors.length;
  return Color.from(alpha: 1, red: mean((c) => c.r), green: mean((c) => c.g), blue: mean((c) => c.b));
}

/// A gradient theme: [wash] behind everything, text in [foreground], and
/// the other colours Miscord's own for its brightness unless given.
ThemePalette gradientPalette({
  required String id,
  required String name,
  required List<Color> wash,
  required Color foreground,
  required Color accent,
  Color? subtleForeground,
}) {
  final background = averageColor(wash);
  final dark = background.computeLuminance() < 0.4;
  final base = dark ? MiscordColors.dark : MiscordColors.light;
  return ThemePalette(
    id: id,
    name: name,
    brightness: dark ? Brightness.dark : Brightness.light,
    background: background,
    foreground: foreground,
    subtleForeground: subtleForeground ?? Color.lerp(foreground, background, 0.45)!,
    red: base.mention,
    orange: base.warning,
    yellow: base.warning,
    green: base.online,
    cyan: base.link,
    blue: base.link,
    purple: accent,
    magenta: accent,
    chromeBackground: background,
    chromeBackgroundEmphasis: background,
    chromeForeground: foreground,
    border: Color.lerp(background, foreground, 0.2)!,
    accent: accent,
    selectionBackground: accent.withAlpha(0x60),
    wash: wash,
  );
}

/// Miscord's gradient themes, like Discord's paid client themes.
final gradientPalettes = [
  gradientPalette(
    id: 'aurora',
    name: 'Aurora',
    wash: const [Color(0xFF0B3A3E), Color(0xFF1B2152), Color(0xFF3A1650)],
    foreground: const Color(0xFFEEF1F7),
    accent: const Color(0xFF4FD8B8),
  ),
  gradientPalette(
    id: 'ember',
    name: 'Ember',
    wash: const [Color(0xFF2E0E22), Color(0xFF4A1818), Color(0xFF55300F)],
    foreground: const Color(0xFFF7EEE8),
    accent: const Color(0xFFFF8A4C),
  ),
  gradientPalette(
    id: 'deep-sea',
    name: 'Deep Sea',
    wash: const [Color(0xFF041E36), Color(0xFF07384A), Color(0xFF0E2550)],
    foreground: const Color(0xFFE9F3F8),
    accent: const Color(0xFF3FC1E8),
  ),
  gradientPalette(
    id: 'nightshade',
    name: 'Nightshade',
    wash: const [Color(0xFF170F33), Color(0xFF3A1244)],
    foreground: const Color(0xFFF2ECF7),
    accent: const Color(0xFFE36BD9),
  ),
  gradientPalette(
    id: 'evergreen',
    name: 'Evergreen',
    wash: const [Color(0xFF0B271C), Color(0xFF1F2E14)],
    foreground: const Color(0xFFEDF3E9),
    accent: const Color(0xFF7ED957),
  ),
  gradientPalette(
    id: 'cotton-candy',
    name: 'Cotton Candy',
    wash: const [Color(0xFFFFE2F0), Color(0xFFE7E2FF), Color(0xFFDAF1FF)],
    foreground: const Color(0xFF1E1B2E),
    accent: const Color(0xFF7A45F0),
  ),
  gradientPalette(
    id: 'peach',
    name: 'Peach',
    wash: const [Color(0xFFFFE6D2), Color(0xFFFFD9E1)],
    foreground: const Color(0xFF2A1A1A),
    accent: const Color(0xFFD9452F),
  ),
  gradientPalette(
    id: 'mint',
    name: 'Mint',
    wash: const [Color(0xFFDDF6EA), Color(0xFFE1EEFF)],
    foreground: const Color(0xFF14231E),
    accent: const Color(0xFF138467),
  ),
];

/// Near-black or white text, whichever reads better on [color].
Color readableOn(Color color) {
  const dark = Color(0xFF16171D);
  const light = Color(0xFFFFFFFF);
  final l = color.computeLuminance();
  final onDark = (l + 0.05) / (dark.computeLuminance() + 0.05);
  final onLight = 1.05 / (l + 0.05);
  return onDark > onLight ? dark : light;
}

/// How much two colours stand apart, from 1 to 21 (WCAG's contrast ratio).
double contrast(Color a, Color b) {
  final (x, y) = (a.computeLuminance(), b.computeLuminance());
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

/// [color] darkened on light backgrounds, or lightened on dark ones, until
/// it stands out from [background] by [minimum]: pastel role colours made
/// for dark themes stay readable on light ones.
Color legible(Color color, Color background, {double minimum = 3}) {
  final to = background.computeLuminance() > 0.4 ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
  var shown = color;
  for (var step = 1; step <= 20 && contrast(shown, background) < minimum; step++) {
    shown = Color.lerp(color, to, step / 20)!;
  }
  return shown;
}

/// What WCAG's AA asks of text: 4.5 to 1 against what's behind it.
const textContrast = 4.5;

/// Faint text marks what's secondary (times, hints, placeholders) beside
/// text that reads well, so it keeps to 3 to 1: AA's minimum for large
/// text and for the parts of a control.
const faintContrast = 3.0;

/// What text sits on in [c]: the conversation, the sidebar, cards and
/// menus, over each of a gradient's colours.
List<Color> textSurfaces(MiscordColors c) => [
  for (final under in c.wash?.colors ?? [c.chat])
    for (final surface in [c.chatFill, c.sidebarFill, c.panel, c.elevated]) Color.alphaBlend(surface, under),
];

/// [color] moved only as far as it takes to stand out by [minimum] from
/// every one of [surfaces].
Color legibleOnAll(Color color, List<Color> surfaces, double minimum) {
  var shown = color;
  for (var round = 0; round < 3; round++) {
    final worst = surfaces.reduce((a, b) => contrast(shown, a) <= contrast(shown, b) ? a : b);
    if (contrast(shown, worst) >= minimum) break;
    shown = legible(shown, worst, minimum: minimum);
  }
  return shown;
}

/// [accent], darkened or lightened as little as it takes for the text on
/// it to read at AA, and that text.
(Color, Color) legibleAccent(Color accent) {
  final on = readableOn(accent);
  final away = on.computeLuminance() > 0.5 ? const Color(0xFF000000) : const Color(0xFFFFFFFF);
  var shown = accent;
  for (var step = 1; step <= 20 && contrast(on, shown) < textContrast; step++) {
    shown = Color.lerp(accent, away, step / 40)!;
  }
  return (shown, on);
}

/// [color] darkened as little as it takes for white on it to read at AA:
/// a red filled behind white, as a badge or a dangerous button is.
Color underWhite(Color color) {
  const white = Color(0xFFFFFFFF);
  var shown = color;
  for (var step = 1; step <= 20 && contrast(white, shown) < textContrast; step++) {
    shown = Color.lerp(color, const Color(0xFF000000), step / 40)!;
  }
  return shown;
}

/// [c] with its text, links and mentions reading at AA on every surface
/// they're shown on, and faint text at [faintContrast]; a theme's colours
/// are kept wherever they already do.
MiscordColors legibleColors(MiscordColors c) {
  final on = textSurfaces(c);
  final (accent, onAccent) = legibleAccent(c.accent);
  return c
      .withColors({
        'text': legibleOnAll(c.text, on, textContrast),
        'textMuted': legibleOnAll(c.textMuted, on, textContrast),
        'textFaint': legibleOnAll(c.textFaint, on, faintContrast),
        'link': legibleOnAll(c.link, on, textContrast),
        'mention': legibleOnAll(c.mention, on, textContrast),
      })
      .copyWith(accent: accent, onAccent: onAccent);
}

/// [color] pulled towards [toward], so a server's colour sits well in the
/// theme it's shown in: its hue turns up to 15° towards the theme's accent,
/// and its saturation and lightness move part of the way there. A neon
/// green in a pastel theme comes out a pastel green, and stays green.
Color harmonize(Color color, Color toward, {double amount = 0.4}) {
  final from = HSLColor.fromColor(color);
  final to = HSLColor.fromColor(toward);
  var turn = (to.hue - from.hue + 540) % 360 - 180;
  turn = turn.clamp(-15.0, 15.0) * amount / 0.4;
  double mix(double a, double b) => a + (b - a) * amount;
  return HSLColor.fromAHSL(
    color.a,
    (from.hue + turn + 360) % 360,
    mix(from.saturation, to.saturation).clamp(0, 1),
    mix(from.lightness, to.lightness).clamp(0, 1),
  ).toColor();
}

/// A server's colour as shown in someone's theme: a quarter of the way
/// towards the theme's accent, so it belongs to both.
Color serverColor(Color server, MiscordColors theme) => harmonize(server, theme.accent, amount: 0.25);

/// Where a server's flair meets yours: the server's colour at the top of
/// its channel list, fading out, and yours coming in at the bottom, where
/// you sit in the user panel.
///
/// Each fade is drawn in two-colour pieces rather than one gradient through
/// many stops: on some Linux GPUs a four-stop gradient jumped to its last
/// colour an eighth of the way down, leaving a hard band under the server's
/// colour.
class FlairWash extends CustomPainter {
  const FlairWash(this.server, this.you);

  final Color server;
  final Color you;

  @override
  void paint(Canvas canvas, Size size) {
    // Each fade eases out to nothing (smoothstep) rather than ramping
    // linearly, which leaves a visible edge where the ramp stops. The curve
    // is drawn as short two-colour pieces, as two stops render everywhere.
    void fade(double top, double bottom, Color color, double alpha, {required bool down}) {
      const pieces = 16;
      double at(double t) {
        final u = down ? 1 - t : t;
        return alpha * u * u * (3 - 2 * u);
      }

      for (var i = 0; i < pieces; i++) {
        final rect = Rect.fromLTRB(
          0,
          top + (bottom - top) * i / pieces,
          size.width,
          top + (bottom - top) * (i + 1) / pieces,
        );
        canvas.drawRect(
          rect,
          Paint()
            // Unsmoothed, so neighbouring pieces meet without a seam.
            ..isAntiAlias = false
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                color.withValues(alpha: at(i / pieces)),
                color.withValues(alpha: at((i + 1) / pieces)),
              ],
            ).createShader(rect),
        );
      }
    }

    fade(0, size.height * 0.7, server, 0.16, down: true);
    fade(size.height * 0.55, size.height, you, 0.14, down: false);
  }

  @override
  bool shouldRepaint(FlairWash old) => old.server != server || old.you != you;
}

/// How far apart two colours' hues are, in degrees (0 to 180).
double hueDistance(Color a, Color b) {
  final d = (HSLColor.fromColor(a).hue - HSLColor.fromColor(b).hue).abs() % 360;
  return math.min(d, 360 - d);
}

/// The palette themes from the NED editor. Most follow well-known upstream
/// themes (Nord, Dracula, Catppuccin, Solarized...), which are MIT licensed.
const palettes = [
  ThemePalette(
    id: 'major-dark',
    name: 'Major Dark',
    brightness: Brightness.dark,
    background: Color(0xFF14141C),
    foreground: Color(0xFFE8E8E8),
    subtleForeground: Color(0xFF7A8296),
    red: Color(0xFFFF4D4D),
    orange: Color(0xFFFF9933),
    yellow: Color(0xFFFFD633),
    green: Color(0xFF33CC66),
    cyan: Color(0xFF2BD6D6),
    blue: Color(0xFF4D94FF),
    purple: Color(0xFFB366FF),
    magenta: Color(0xFFFF4DD2),
    chromeBackground: Color(0xFF1C1C28),
    chromeBackgroundEmphasis: Color(0xFF28283A),
    chromeForeground: Color(0xFFF0F0F5),
    border: Color(0xFF3C3C55),
    accent: Color(0xFF8F80FF),
    selectionBackground: Color(0xFF2E4A80),
  ),
  ThemePalette(
    id: 'major-light',
    name: 'Major Light',
    brightness: Brightness.light,
    background: Color(0xFFFCFCFA),
    foreground: Color(0xFF1C1C24),
    subtleForeground: Color(0xFF70707C),
    red: Color(0xFFD42030),
    orange: Color(0xFFC26010),
    yellow: Color(0xFFA8830A),
    green: Color(0xFF1A9E37),
    cyan: Color(0xFF0A8FA8),
    blue: Color(0xFF1F5FE0),
    purple: Color(0xFF8B2FC9),
    magenta: Color(0xFFC4189C),
    chromeBackground: Color(0xFFEFEFEC),
    chromeBackgroundEmphasis: Color(0xFFE2E2DE),
    chromeForeground: Color(0xFF24242C),
    border: Color(0xFFC6C6C0),
    accent: Color(0xFF5A48D6),
    selectionBackground: Color(0xFFCFE0F7),
  ),
  ThemePalette(
    id: 'minor-dark',
    name: 'Minor Dark',
    brightness: Brightness.dark,
    background: Color(0xFF232529),
    foreground: Color(0xFFC5C8CE),
    subtleForeground: Color(0xFF7D828C),
    red: Color(0xFFD48A8A),
    orange: Color(0xFFD4A878),
    yellow: Color(0xFFD6C58F),
    green: Color(0xFFA3C293),
    cyan: Color(0xFF8FBCBB),
    blue: Color(0xFF92AECC),
    purple: Color(0xFFB3A0CC),
    magenta: Color(0xFFC79EC4),
    chromeBackground: Color(0xFF1D1F23),
    chromeBackgroundEmphasis: Color(0xFF2B2E34),
    chromeForeground: Color(0xFFD8DADE),
    border: Color(0xFF3A3D45),
    accent: Color(0xFF9A8FC2),
    selectionBackground: Color(0xFF3A4250),
  ),
  ThemePalette(
    id: 'minor-light',
    name: 'Minor Light',
    brightness: Brightness.light,
    background: Color(0xFFF5F2EC),
    foreground: Color(0xFF4A4A48),
    subtleForeground: Color(0xFF9A968C),
    red: Color(0xFFA85F5C),
    orange: Color(0xFFA07648),
    yellow: Color(0xFF94804A),
    green: Color(0xFF6E8F5E),
    cyan: Color(0xFF50888F),
    blue: Color(0xFF5A7CA6),
    purple: Color(0xFF84719E),
    magenta: Color(0xFF9D6B94),
    chromeBackground: Color(0xFFE9E5DC),
    chromeBackgroundEmphasis: Color(0xFFDCD7CC),
    chromeForeground: Color(0xFF3C3C3A),
    border: Color(0xFFC8C2B4),
    accent: Color(0xFF7A6AA8),
    selectionBackground: Color(0xFFD6DCED),
  ),
  ThemePalette(
    id: 'high-contrast-dark',
    name: 'High Contrast Dark',
    brightness: Brightness.dark,
    background: Color(0xFF000000),
    foreground: Color(0xFFFFFFFF),
    subtleForeground: Color(0xFFB0B0B0),
    red: Color(0xFFFF5252),
    orange: Color(0xFFFFA040),
    yellow: Color(0xFFFFE135),
    green: Color(0xFF4DFF6E),
    cyan: Color(0xFF40E8FF),
    blue: Color(0xFF66B2FF),
    purple: Color(0xFFCC8AFF),
    magenta: Color(0xFFFF6EF2),
    chromeBackground: Color(0xFF0A0A0A),
    chromeBackgroundEmphasis: Color(0xFF1F1F1F),
    chromeForeground: Color(0xFFFFFFFF),
    border: Color(0xFF9A9A9A),
    accent: Color(0xFFFFE135),
    selectionBackground: Color(0xFF2160C4),
  ),
  ThemePalette(
    id: 'high-contrast-light',
    name: 'High Contrast Light',
    brightness: Brightness.light,
    background: Color(0xFFFFFFFF),
    foreground: Color(0xFF000000),
    subtleForeground: Color(0xFF4A4A4A),
    red: Color(0xFFC00000),
    orange: Color(0xFF9A4A00),
    yellow: Color(0xFF806000),
    green: Color(0xFF006E00),
    cyan: Color(0xFF006070),
    blue: Color(0xFF0000D0),
    purple: Color(0xFF6A00B0),
    magenta: Color(0xFFA00080),
    chromeBackground: Color(0xFFF2F2F2),
    chromeBackgroundEmphasis: Color(0xFFE0E0E0),
    chromeForeground: Color(0xFF000000),
    border: Color(0xFF666666),
    accent: Color(0xFF0000D0),
    selectionBackground: Color(0xFFA6C8FF),
  ),
  ThemePalette(
    id: 'mono-dark',
    name: 'Mono Dark',
    brightness: Brightness.dark,
    background: Color(0xFF101010),
    foreground: Color(0xFFDADADA),
    subtleForeground: Color(0xFF8A8A8A),
    red: Color(0xFFF5F5F5),
    orange: Color(0xFFCFCFCF),
    yellow: Color(0xFFBDBDBD),
    green: Color(0xFFA8A8A8),
    cyan: Color(0xFFE3E3E3),
    blue: Color(0xFFFFFFFF),
    purple: Color(0xFFB3B3B3),
    magenta: Color(0xFF9C9C9C),
    chromeBackground: Color(0xFF1A1A1A),
    chromeBackgroundEmphasis: Color(0xFF2A2A2A),
    chromeForeground: Color(0xFFECECEC),
    border: Color(0xFF484848),
    accent: Color(0xFFFFFFFF),
    selectionBackground: Color(0xFF3C3C3C),
  ),
  ThemePalette(
    id: 'mono-light',
    name: 'Mono Light',
    brightness: Brightness.light,
    background: Color(0xFFFAFAFA),
    foreground: Color(0xFF202020),
    subtleForeground: Color(0xFF8C8C8C),
    red: Color(0xFF0A0A0A),
    orange: Color(0xFF3A3A3A),
    yellow: Color(0xFF505050),
    green: Color(0xFF6A6A6A),
    cyan: Color(0xFF2A2A2A),
    blue: Color(0xFF000000),
    purple: Color(0xFF4A4A4A),
    magenta: Color(0xFF606060),
    chromeBackground: Color(0xFFECECEC),
    chromeBackgroundEmphasis: Color(0xFFDEDEDE),
    chromeForeground: Color(0xFF101010),
    border: Color(0xFFB4B4B4),
    accent: Color(0xFF000000),
    selectionBackground: Color(0xFFD2D2D2),
  ),
  ThemePalette(
    id: 'fuchsia',
    name: 'Fuchsia',
    brightness: Brightness.dark,
    background: Color(0xFF1E1526),
    foreground: Color(0xFFE8DFF0),
    subtleForeground: Color(0xFF8A7A99),
    red: Color(0xFFFF5577),
    orange: Color(0xFFFF9070),
    yellow: Color(0xFFF0C060),
    green: Color(0xFF5FE0A8),
    cyan: Color(0xFF52D5E8),
    blue: Color(0xFFF042D6),
    purple: Color(0xFFB48CFA),
    magenta: Color(0xFFFF6EC7),
    chromeBackground: Color(0xFF170F1E),
    chromeBackgroundEmphasis: Color(0xFF2C2038),
    chromeForeground: Color(0xFFF2E6F7),
    border: Color(0xFF4A3A5C),
    accent: Color(0xFFF042D6),
    selectionBackground: Color(0xFF4D2B54),
  ),
  ThemePalette(
    id: 'solarized-dark',
    name: 'Solarized Dark',
    brightness: Brightness.dark,
    background: Color(0xFF002B36),
    foreground: Color(0xFF839496),
    subtleForeground: Color(0xFF586E75),
    red: Color(0xFFDC322F),
    orange: Color(0xFFCB4B16),
    yellow: Color(0xFFB58900),
    green: Color(0xFF859900),
    cyan: Color(0xFF2AA198),
    blue: Color(0xFF268BD2),
    purple: Color(0xFF6C71C4),
    magenta: Color(0xFFD33682),
    chromeBackground: Color(0xFF073642),
    chromeBackgroundEmphasis: Color(0xFF0E4B5A),
    chromeForeground: Color(0xFF93A1A1),
    border: Color(0xFF586E75),
    accent: Color(0xFF6C71C4),
    selectionBackground: Color(0xFF073642),
  ),
  ThemePalette(
    id: 'solarized-light',
    name: 'Solarized Light',
    brightness: Brightness.light,
    background: Color(0xFFFDF6E3),
    foreground: Color(0xFF657B83),
    subtleForeground: Color(0xFF93A1A1),
    red: Color(0xFFDC322F),
    orange: Color(0xFFCB4B16),
    yellow: Color(0xFFB58900),
    green: Color(0xFF859900),
    cyan: Color(0xFF2AA198),
    blue: Color(0xFF268BD2),
    purple: Color(0xFF6C71C4),
    magenta: Color(0xFFD33682),
    chromeBackground: Color(0xFFEEE8D5),
    chromeBackgroundEmphasis: Color(0xFFE0DAC6),
    chromeForeground: Color(0xFF586E75),
    border: Color(0xFFC5BFAB),
    accent: Color(0xFF6C71C4),
    selectionBackground: Color(0xFFEEE8D5),
  ),
  ThemePalette(
    id: 'gruvbox-dark',
    name: 'Gruvbox Dark',
    brightness: Brightness.dark,
    background: Color(0xFF282828),
    foreground: Color(0xFFEBDBB2),
    subtleForeground: Color(0xFF928374),
    red: Color(0xFFFB4934),
    orange: Color(0xFFFE8019),
    yellow: Color(0xFFFABD2F),
    green: Color(0xFFB8BB26),
    cyan: Color(0xFF8EC07C),
    blue: Color(0xFF83A598),
    purple: Color(0xFFD3869B),
    magenta: Color(0xFFB16286),
    chromeBackground: Color(0xFF1D2021),
    chromeBackgroundEmphasis: Color(0xFF3C3836),
    chromeForeground: Color(0xFFEBDBB2),
    border: Color(0xFF504945),
    accent: Color(0xFFFE8019),
    selectionBackground: Color(0xFF504945),
  ),
  ThemePalette(
    id: 'gruvbox-light',
    name: 'Gruvbox Light',
    brightness: Brightness.light,
    background: Color(0xFFFBF1C7),
    foreground: Color(0xFF3C3836),
    subtleForeground: Color(0xFF928374),
    red: Color(0xFF9D0006),
    orange: Color(0xFFAF3A03),
    yellow: Color(0xFFB57614),
    green: Color(0xFF79740E),
    cyan: Color(0xFF427B58),
    blue: Color(0xFF076678),
    purple: Color(0xFF8F3F71),
    magenta: Color(0xFFB16286),
    chromeBackground: Color(0xFFEBDBB2),
    chromeBackgroundEmphasis: Color(0xFFD5C4A1),
    chromeForeground: Color(0xFF3C3836),
    border: Color(0xFFBDAE93),
    accent: Color(0xFFAF3A03),
    selectionBackground: Color(0xFFD5C4A1),
  ),
  ThemePalette(
    id: 'nord',
    name: 'Nord',
    brightness: Brightness.dark,
    background: Color(0xFF2E3440),
    foreground: Color(0xFFD8DEE9),
    subtleForeground: Color(0xFF616E88),
    red: Color(0xFFBF616A),
    orange: Color(0xFFD08770),
    yellow: Color(0xFFEBCB8B),
    green: Color(0xFFA3BE8C),
    cyan: Color(0xFF88C0D0),
    blue: Color(0xFF81A1C1),
    purple: Color(0xFFB48EAD),
    magenta: Color(0xFFB48EAD),
    chromeBackground: Color(0xFF272C36),
    chromeBackgroundEmphasis: Color(0xFF3B4252),
    chromeForeground: Color(0xFFECEFF4),
    border: Color(0xFF4C566A),
    accent: Color(0xFF88C0D0),
    selectionBackground: Color(0xFF434C5E),
  ),
  ThemePalette(
    id: 'dracula',
    name: 'Dracula',
    brightness: Brightness.dark,
    background: Color(0xFF282A36),
    foreground: Color(0xFFF8F8F2),
    subtleForeground: Color(0xFF6272A4),
    red: Color(0xFFFF5555),
    orange: Color(0xFFFFB86C),
    yellow: Color(0xFFF1FA8C),
    green: Color(0xFF50FA7B),
    cyan: Color(0xFF8BE9FD),
    blue: Color(0xFFBD93F9),
    purple: Color(0xFFBD93F9),
    magenta: Color(0xFFFF79C6),
    chromeBackground: Color(0xFF21222C),
    chromeBackgroundEmphasis: Color(0xFF343746),
    chromeForeground: Color(0xFFF8F8F2),
    border: Color(0xFF44475A),
    accent: Color(0xFFBD93F9),
    selectionBackground: Color(0xFF44475A),
  ),
  ThemePalette(
    id: 'monokai',
    name: 'Monokai',
    brightness: Brightness.dark,
    background: Color(0xFF272822),
    foreground: Color(0xFFF8F8F2),
    subtleForeground: Color(0xFF75715E),
    red: Color(0xFFF92672),
    orange: Color(0xFFFD971F),
    yellow: Color(0xFFE6DB74),
    green: Color(0xFFA6E22E),
    cyan: Color(0xFF66D9EF),
    blue: Color(0xFF66D9EF),
    purple: Color(0xFFAE81FF),
    magenta: Color(0xFFF92672),
    chromeBackground: Color(0xFF1E1F1A),
    chromeBackgroundEmphasis: Color(0xFF34352E),
    chromeForeground: Color(0xFFF8F8F2),
    border: Color(0xFF49483E),
    accent: Color(0xFFFD971F),
    selectionBackground: Color(0xFF49483E),
  ),
  ThemePalette(
    id: 'one-dark',
    name: 'One Dark',
    brightness: Brightness.dark,
    background: Color(0xFF282C34),
    foreground: Color(0xFFABB2BF),
    subtleForeground: Color(0xFF5C6370),
    red: Color(0xFFE06C75),
    orange: Color(0xFFD19A66),
    yellow: Color(0xFFE5C07B),
    green: Color(0xFF98C379),
    cyan: Color(0xFF56B6C2),
    blue: Color(0xFF61AFEF),
    purple: Color(0xFFC678DD),
    magenta: Color(0xFFC678DD),
    chromeBackground: Color(0xFF21252B),
    chromeBackgroundEmphasis: Color(0xFF2C313A),
    chromeForeground: Color(0xFFD7DAE0),
    border: Color(0xFF3E4452),
    accent: Color(0xFF528BFF),
    selectionBackground: Color(0xFF3E4452),
  ),
  ThemePalette(
    id: 'one-light',
    name: 'One Light',
    brightness: Brightness.light,
    background: Color(0xFFFAFAFA),
    foreground: Color(0xFF383A42),
    subtleForeground: Color(0xFFA0A1A7),
    red: Color(0xFFE45649),
    orange: Color(0xFF986801),
    yellow: Color(0xFFC18401),
    green: Color(0xFF50A14F),
    cyan: Color(0xFF0184BC),
    blue: Color(0xFF4078F2),
    purple: Color(0xFFA626A4),
    magenta: Color(0xFFA626A4),
    chromeBackground: Color(0xFFEAEAEB),
    chromeBackgroundEmphasis: Color(0xFFDBDBDC),
    chromeForeground: Color(0xFF383A42),
    border: Color(0xFFD4D4D5),
    accent: Color(0xFF526FFF),
    selectionBackground: Color(0xFFCFD8E8),
  ),
  ThemePalette(
    id: 'catppuccin-mocha',
    name: 'Catppuccin Mocha',
    brightness: Brightness.dark,
    background: Color(0xFF1E1E2E),
    foreground: Color(0xFFCDD6F4),
    subtleForeground: Color(0xFF6C7086),
    red: Color(0xFFF38BA8),
    orange: Color(0xFFFAB387),
    yellow: Color(0xFFF9E2AF),
    green: Color(0xFFA6E3A1),
    cyan: Color(0xFF94E2D5),
    blue: Color(0xFF89B4FA),
    purple: Color(0xFFCBA6F7),
    magenta: Color(0xFFF5C2E7),
    chromeBackground: Color(0xFF181825),
    chromeBackgroundEmphasis: Color(0xFF313244),
    chromeForeground: Color(0xFFCDD6F4),
    border: Color(0xFF45475A),
    accent: Color(0xFFB4BEFE),
    selectionBackground: Color(0xFF45475A),
  ),
  ThemePalette(
    id: 'catppuccin-latte',
    name: 'Catppuccin Latte',
    brightness: Brightness.light,
    background: Color(0xFFEFF1F5),
    foreground: Color(0xFF4C4F69),
    subtleForeground: Color(0xFF9CA0B0),
    red: Color(0xFFD20F39),
    orange: Color(0xFFFE640B),
    yellow: Color(0xFFDF8E1D),
    green: Color(0xFF40A02B),
    cyan: Color(0xFF179299),
    blue: Color(0xFF1E66F5),
    purple: Color(0xFF8839EF),
    magenta: Color(0xFFEA76CB),
    chromeBackground: Color(0xFFE6E9EF),
    chromeBackgroundEmphasis: Color(0xFFDCE0E8),
    chromeForeground: Color(0xFF4C4F69),
    border: Color(0xFFBCC0CC),
    accent: Color(0xFF7287FD),
    selectionBackground: Color(0xFFCCD0DA),
  ),
  ThemePalette(
    id: 'tokyo-night',
    name: 'Tokyo Night',
    brightness: Brightness.dark,
    background: Color(0xFF1A1B26),
    foreground: Color(0xFFC0CAF5),
    subtleForeground: Color(0xFF565F89),
    red: Color(0xFFF7768E),
    orange: Color(0xFFFF9E64),
    yellow: Color(0xFFE0AF68),
    green: Color(0xFF9ECE6A),
    cyan: Color(0xFF7DCFFF),
    blue: Color(0xFF7AA2F7),
    purple: Color(0xFF9D7CD8),
    magenta: Color(0xFFBB9AF7),
    chromeBackground: Color(0xFF16161E),
    chromeBackgroundEmphasis: Color(0xFF292E42),
    chromeForeground: Color(0xFFC0CAF5),
    border: Color(0xFF3B4261),
    accent: Color(0xFF7AA2F7),
    selectionBackground: Color(0xFF283457),
  ),
  ThemePalette(
    id: 'tokyo-night-day',
    name: 'Tokyo Night Day',
    brightness: Brightness.light,
    background: Color(0xFFE1E2E7),
    foreground: Color(0xFF3760BF),
    subtleForeground: Color(0xFF848CB5),
    red: Color(0xFFF52A65),
    orange: Color(0xFFB15C00),
    yellow: Color(0xFF8C6C3E),
    green: Color(0xFF587539),
    cyan: Color(0xFF007197),
    blue: Color(0xFF2E7DE9),
    purple: Color(0xFF7847BD),
    magenta: Color(0xFF9854F1),
    chromeBackground: Color(0xFFD0D5E3),
    chromeBackgroundEmphasis: Color(0xFFC4C8DA),
    chromeForeground: Color(0xFF3760BF),
    border: Color(0xFFA8AECB),
    accent: Color(0xFF2E7DE9),
    selectionBackground: Color(0xFFB2BCE2),
  ),
  ThemePalette(
    id: 'rose-pine',
    name: 'Rosé Pine',
    brightness: Brightness.dark,
    background: Color(0xFF191724),
    foreground: Color(0xFFE0DEF4),
    subtleForeground: Color(0xFF6E6A86),
    red: Color(0xFFEB6F92),
    orange: Color(0xFFF6C177),
    yellow: Color(0xFFF6C177),
    green: Color(0xFF31748F),
    cyan: Color(0xFF9CCFD8),
    blue: Color(0xFF31748F),
    purple: Color(0xFFC4A7E7),
    magenta: Color(0xFFEBBCBA),
    chromeBackground: Color(0xFF1F1D2E),
    chromeBackgroundEmphasis: Color(0xFF26233A),
    chromeForeground: Color(0xFFE0DEF4),
    border: Color(0xFF403D52),
    accent: Color(0xFFC4A7E7),
    selectionBackground: Color(0xFF403D52),
  ),
  ThemePalette(
    id: 'everforest',
    name: 'Everforest',
    brightness: Brightness.dark,
    background: Color(0xFF2D353B),
    foreground: Color(0xFFD3C6AA),
    subtleForeground: Color(0xFF7A8478),
    red: Color(0xFFE67E80),
    orange: Color(0xFFE69875),
    yellow: Color(0xFFDBBC7F),
    green: Color(0xFFA7C080),
    cyan: Color(0xFF83C092),
    blue: Color(0xFF7FBBB3),
    purple: Color(0xFFD699B6),
    magenta: Color(0xFFD699B6),
    chromeBackground: Color(0xFF272E33),
    chromeBackgroundEmphasis: Color(0xFF343F44),
    chromeForeground: Color(0xFFD3C6AA),
    border: Color(0xFF4F585E),
    accent: Color(0xFFA7C080),
    selectionBackground: Color(0xFF3D484D),
  ),
  ThemePalette(
    id: 'zenburn',
    name: 'Zenburn',
    brightness: Brightness.dark,
    background: Color(0xFF3F3F3F),
    foreground: Color(0xFFDCDCCC),
    subtleForeground: Color(0xFF709070),
    red: Color(0xFFCC9393),
    orange: Color(0xFFDFAF8F),
    yellow: Color(0xFFF0DFAF),
    green: Color(0xFF7F9F7F),
    cyan: Color(0xFF8CD0D3),
    blue: Color(0xFF94BFF3),
    purple: Color(0xFFDC8CC3),
    magenta: Color(0xFFDC8CC3),
    chromeBackground: Color(0xFF2B2B2B),
    chromeBackgroundEmphasis: Color(0xFF4F4F4F),
    chromeForeground: Color(0xFFDCDCCC),
    border: Color(0xFF5F5F5F),
    accent: Color(0xFFDFAF8F),
    selectionBackground: Color(0xFF4F4F4F),
  ),
  ThemePalette(
    id: 'catppuccin-frappe',
    name: 'Catppuccin Frappé',
    brightness: Brightness.dark,
    background: Color(0xFF303446),
    foreground: Color(0xFFC6D0F5),
    subtleForeground: Color(0xFF737994),
    red: Color(0xFFE78284),
    orange: Color(0xFFEF9F76),
    yellow: Color(0xFFE5C890),
    green: Color(0xFFA6D189),
    cyan: Color(0xFF81C8BE),
    blue: Color(0xFF8CAAEE),
    purple: Color(0xFFCA9EE6),
    magenta: Color(0xFFF4B8E4),
    chromeBackground: Color(0xFF292C3C),
    chromeBackgroundEmphasis: Color(0xFF414559),
    chromeForeground: Color(0xFFC6D0F5),
    border: Color(0xFF51576D),
    accent: Color(0xFFBABBF1),
    selectionBackground: Color(0xFF51576D),
  ),
  ThemePalette(
    id: 'catppuccin-macchiato',
    name: 'Catppuccin Macchiato',
    brightness: Brightness.dark,
    background: Color(0xFF24273A),
    foreground: Color(0xFFCAD3F5),
    subtleForeground: Color(0xFF6E738D),
    red: Color(0xFFED8796),
    orange: Color(0xFFF5A97F),
    yellow: Color(0xFFEED49F),
    green: Color(0xFFA6DA95),
    cyan: Color(0xFF8BD5CA),
    blue: Color(0xFF8AADF4),
    purple: Color(0xFFC6A0F6),
    magenta: Color(0xFFF5BDE6),
    chromeBackground: Color(0xFF1E2030),
    chromeBackgroundEmphasis: Color(0xFF363A4F),
    chromeForeground: Color(0xFFCAD3F5),
    border: Color(0xFF494D64),
    accent: Color(0xFFB7BDF8),
    selectionBackground: Color(0xFF494D64),
  ),
  ThemePalette(
    id: 'tokyo-night-storm',
    name: 'Tokyo Night Storm',
    brightness: Brightness.dark,
    background: Color(0xFF24283B),
    foreground: Color(0xFFC0CAF5),
    subtleForeground: Color(0xFF565F89),
    red: Color(0xFFF7768E),
    orange: Color(0xFFFF9E64),
    yellow: Color(0xFFE0AF68),
    green: Color(0xFF9ECE6A),
    cyan: Color(0xFF7DCFFF),
    blue: Color(0xFF7AA2F7),
    purple: Color(0xFF9D7CD8),
    magenta: Color(0xFFBB9AF7),
    chromeBackground: Color(0xFF1F2335),
    chromeBackgroundEmphasis: Color(0xFF292E42),
    chromeForeground: Color(0xFFC0CAF5),
    border: Color(0xFF3B4261),
    accent: Color(0xFF7AA2F7),
    selectionBackground: Color(0xFF283457),
  ),
];
