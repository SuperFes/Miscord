import 'package:material_ui/material_ui.dart';

/// Links in messages and embeds.
const linkColor = Color(0xFF4FA3F7);

/// Miscord's colour tokens. Surfaces get darker the further they sit from
/// the conversation: rail < sidebar < chat.
@immutable
class MiscordColors extends ThemeExtension<MiscordColors> {
  const MiscordColors({
    required this.rail,
    required this.sidebar,
    required this.chat,
    required this.panel,
    required this.elevated,
    required this.border,
    required this.hover,
    required this.selected,
    required this.text,
    required this.textMuted,
    required this.textFaint,
    required this.accent,
    required this.onAccent,
    required this.mention,
    required this.online,
    required this.warning,
  });

  final Color rail;
  final Color sidebar;
  final Color chat;

  /// Inset cards on a surface: the user panel, composer, member list.
  final Color panel;
  final Color elevated;

  /// Hairlines between areas.
  final Color border;
  final Color hover;
  final Color selected;
  final Color text;
  final Color textMuted;
  final Color textFaint;
  final Color accent;
  final Color onAccent;
  final Color mention;
  final Color online;

  /// Attention without alarm: unverified sessions, highlighted messages.
  final Color warning;

  static const dark = MiscordColors(
    rail: Color(0xFF0E0F13),
    sidebar: Color(0xFF15161B),
    chat: Color(0xFF1B1C22),
    panel: Color(0xFF23242C),
    elevated: Color(0xFF2B2D36),
    border: Color(0xFF26272F),
    hover: Color(0x0FFFFFFF),
    selected: Color(0x1FFFFFFF),
    text: Color(0xFFEDEEF3),
    textMuted: Color(0xFFA5A9B8),
    textFaint: Color(0xFF6C7083),
    accent: Color(0xFF7C5CFF),
    onAccent: Color(0xFFFFFFFF),
    mention: Color(0xFFF2424B),
    online: Color(0xFF2FC57A),
    warning: Color(0xFFF0B232),
  );

  static const light = MiscordColors(
    rail: Color(0xFFE4E5EC),
    sidebar: Color(0xFFF0F1F5),
    chat: Color(0xFFFFFFFF),
    panel: Color(0xFFE9EAF0),
    elevated: Color(0xFFFFFFFF),
    border: Color(0xFFDCDDE4),
    hover: Color(0x0F000000),
    selected: Color(0x1A000000),
    text: Color(0xFF16171D),
    textMuted: Color(0xFF555A6B),
    textFaint: Color(0xFF8A8FA0),
    accent: Color(0xFF6A47F5),
    onAccent: Color(0xFFFFFFFF),
    mention: Color(0xFFD92F38),
    online: Color(0xFF1FA463),
    warning: Color(0xFFC98A00),
  );

  @override
  MiscordColors copyWith() => this;

  @override
  MiscordColors lerp(MiscordColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return MiscordColors(
      rail: l(rail, other.rail),
      sidebar: l(sidebar, other.sidebar),
      chat: l(chat, other.chat),
      panel: l(panel, other.panel),
      elevated: l(elevated, other.elevated),
      border: l(border, other.border),
      hover: l(hover, other.hover),
      selected: l(selected, other.selected),
      text: l(text, other.text),
      textMuted: l(textMuted, other.textMuted),
      textFaint: l(textFaint, other.textFaint),
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
      mention: l(mention, other.mention),
      online: l(online, other.online),
      warning: l(warning, other.warning),
    );
  }
}

extension MiscordTheme on BuildContext {
  MiscordColors get colors => Theme.of(this).extension<MiscordColors>()!;
}

ThemeData buildTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? MiscordColors.dark : MiscordColors.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: c.accent,
    brightness: brightness,
    primary: c.accent,
    onPrimary: c.onAccent,
    surface: c.chat,
    onSurface: c.text,
    error: c.mention,
  );
  return ThemeData(
    fontFamily: 'Inter',
    colorScheme: scheme,
    scaffoldBackgroundColor: c.chat,
    extensions: [c],
    visualDensity: VisualDensity.compact,
    splashFactory: NoSplash.splashFactory,
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(c.elevated),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.elevated,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    dividerTheme: DividerThemeData(color: c.border, space: 1, thickness: 1),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: c.rail, borderRadius: BorderRadius.circular(6)),
      textStyle: TextStyle(color: c.text, fontWeight: FontWeight.w600),
      waitDuration: const Duration(milliseconds: 250),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.rail,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide.none),
      labelStyle: TextStyle(color: c.textMuted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
  );
}
