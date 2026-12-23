import 'emoji_style.dart';

import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart' show RenderProxyBox;

import 'package:material_ui/material_ui.dart';

import 'themes.dart' show legibleAccent, legibleColors, underWhite;
import 'sailfish.dart' show isSailfish;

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
    required this.link,
    this.wash,
  });

  /// A gradient theme's colours across the app, or null for a flat one.
  final Wash? wash;

  /// What the rail, sidebar and conversation are filled with: their colour,
  /// or on a gradient theme a veil over the wash painted behind them.
  Color get railFill => wash?.rail ?? rail;
  Color get sidebarFill => wash?.sidebar ?? sidebar;
  Color get chatFill => wash?.chat ?? chat;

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

  /// Links in messages and embeds.
  final Color link;

  /// [mention] filled behind white: badges, and buttons that can't be undone.
  Color get mentionFill => underWhite(mention);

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
    link: Color(0xFF4FA3F7),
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
    link: Color(0xFF1F6FD1),
  );

  @override
  MiscordColors copyWith({Color? accent, Color? onAccent}) => MiscordColors(
    rail: rail,
    sidebar: sidebar,
    chat: chat,
    panel: panel,
    elevated: elevated,
    border: border,
    hover: hover,
    selected: selected,
    text: text,
    textMuted: textMuted,
    textFaint: textFaint,
    accent: accent ?? this.accent,
    onAccent: onAccent ?? this.onAccent,
    mention: mention,
    online: online,
    warning: warning,
    link: link,
    wash: wash,
  );

  /// These colours with [accent] in place of the app's, and text on it
  /// that stays readable.
  MiscordColors withAccent(Color accent) {
    final (shown, on) = legibleAccent(accent);
    return copyWith(accent: shown, onAccent: on);
  }

  /// These colours with any of [colors] put in their place, by field name.
  MiscordColors withColors(Map<String, Color> colors) => MiscordColors(
    rail: colors['rail'] ?? rail,
    sidebar: colors['sidebar'] ?? sidebar,
    chat: colors['chat'] ?? chat,
    panel: colors['panel'] ?? panel,
    elevated: colors['elevated'] ?? elevated,
    border: colors['divider'] ?? border,
    hover: colors['hover'] ?? hover,
    selected: colors['selected'] ?? selected,
    text: colors['text'] ?? text,
    textMuted: colors['textMuted'] ?? textMuted,
    textFaint: colors['textFaint'] ?? textFaint,
    accent: accent,
    onAccent: colors['onAccent'] ?? onAccent,
    mention: colors['mention'] ?? mention,
    online: colors['online'] ?? online,
    warning: colors['warning'] ?? warning,
    link: colors['link'] ?? link,
    wash: wash,
  );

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
      link: l(link, other.link),
      wash: t < 0.5 ? wash : other.wash,
    );
  }
}

/// A gradient theme's wash: two or three colours from the top-left corner
/// to the bottom-right, painted behind the rail, sidebar and conversation,
/// which veil it as much as a flat theme's surfaces differ from its
/// background.
@immutable
class Wash {
  const Wash(this.colors, {required this.rail, required this.sidebar, required this.chat});

  final List<Color> colors;
  final Color rail;
  final Color sidebar;
  final Color chat;

  @override
  bool operator ==(Object other) =>
      other is Wash &&
      listEquals(other.colors, colors) &&
      other.rail == rail &&
      other.sidebar == sidebar &&
      other.chat == chat;

  @override
  int get hashCode => Object.hash(Object.hashAll(colors), rail, sidebar, chat);
}

/// Paints a [Wash]'s colours across its box.
///
/// Each step is a two-colour gradient, the next laid over the last fading
/// in, since on some Linux GPUs a gradient through more stops jumps to its
/// last colour part of the way (see FlairWash).
class WashPainter extends CustomPainter {
  const WashPainter(this.colors);

  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) => paintWash(canvas, Offset.zero & size, colors);

  /// Paints [colors] as a wash across [rect].
  static void paintWash(Canvas canvas, Rect rect, List<Color> colors) {
    if (colors.length == 1) {
      canvas.drawRect(rect, Paint()..color = colors.first);
      return;
    }
    final steps = colors.length - 1;
    Alignment at(double t) => Alignment(-1 + 2 * t, -1 + 2 * t);
    for (var i = 0; i < steps; i++) {
      final to = colors[i + 1];
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: at(i / steps),
            end: at((i + 1) / steps),
            colors: [i == 0 ? colors.first : to.withValues(alpha: 0), to],
          ).createShader(rect),
      );
    }
  }

  @override
  bool shouldRepaint(WashPainter old) => !listEquals(old.colors, colors);
}

/// Paints the theme's wash, if it has one, behind [child].
class ThemeWash extends StatelessWidget {
  const ThemeWash({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => switch (context.colors.wash) {
    final wash? => CustomPaint(painter: WashPainter(wash.colors), child: child),
    null => child,
  };
}

/// The theme's wash behind [child] as though seen through it from the
/// screen's: laid across the whole screen and kept still while the child
/// moves, so a sliding pane is opaque yet matches the wash around it. With
/// no wash, the theme's rail colour.
class ScreenWash extends SingleChildRenderObjectWidget {
  const ScreenWash({super.key, super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderScreenWash(context.colors.wash?.colors, context.colors.rail, MediaQuery.sizeOf(context));

  @override
  void updateRenderObject(BuildContext context, RenderScreenWash renderObject) => renderObject
    ..colors = context.colors.wash?.colors
    ..rail = context.colors.rail
    ..screen = MediaQuery.sizeOf(context);
}

class RenderScreenWash extends RenderProxyBox {
  RenderScreenWash(this._colors, this._rail, this._screen);

  List<Color>? _colors;
  set colors(List<Color>? value) {
    if (listEquals(value, _colors)) return;
    _colors = value;
    markNeedsPaint();
  }

  Color _rail;
  set rail(Color value) {
    if (value == _rail) return;
    _rail = value;
    markNeedsPaint();
  }

  Size _screen;
  set screen(Size value) {
    if (value == _screen) return;
    _screen = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    final box = offset & size;
    canvas.drawRect(box, Paint()..color = _rail);
    if (_colors case final colors?) {
      canvas
        ..save()
        ..clipRect(box);
      // Where the screen's corner lies from here, so the wash stays put.
      final corner = offset - localToGlobal(Offset.zero);
      WashPainter.paintWash(canvas, corner & _screen, colors);
      canvas.restore();
    }
    super.paint(context, offset);
  }
}

/// How corners look across the app: Element's circles, Discord's rounded
/// squares, smooth squircles, Armada's rounded shapes with a corner cut
/// off, or sharp ones.
enum ShapeStyle { round, rounded, squircle, clipped, sharp }

/// Shapes for everything with corners, following a [ShapeStyle]. Sizes
/// are given as the rounded style's corner radius; the other styles scale
/// from it.
@immutable
class MiscordShapes extends ThemeExtension<MiscordShapes> {
  const MiscordShapes(this.style);

  final ShapeStyle style;

  /// A person's picture, [size] across.
  OutlinedBorder avatar(double size) => switch (style) {
    ShapeStyle.round || ShapeStyle.rounded || ShapeStyle.clipped => const CircleBorder(),
    ShapeStyle.squircle => _squircle(size * 0.8),
    ShapeStyle.sharp => _sharp,
  };

  /// A server's icon, [size] across; [active] while hovered or selected,
  /// when Discord's circle becomes a rounded square.
  OutlinedBorder icon(double size, {bool active = false}) => switch (style) {
    ShapeStyle.round => RoundedRectangleBorder(borderRadius: BorderRadius.circular(size / 2)),
    ShapeStyle.rounded => RoundedRectangleBorder(borderRadius: BorderRadius.circular(active ? size / 3 : size / 2)),
    ShapeStyle.squircle => _squircle(size * (active ? 0.6 : 0.8)),
    ShapeStyle.clipped => CutCornerBorder(
      radius: BorderRadius.circular(size * (active ? 0.18 : 0.24)),
      cut: size * 0.2,
      cutTopLeft: true,
    ),
    ShapeStyle.sharp => _sharp,
  };

  /// Buttons, chips, badges and row highlights.
  OutlinedBorder control([double radius = 8]) => switch (style) {
    ShapeStyle.round => const StadiumBorder(),
    ShapeStyle.rounded => RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
    ShapeStyle.squircle => _squircle(radius * 3),
    ShapeStyle.clipped => CutCornerBorder(radius: BorderRadius.circular(radius), cut: _clip(radius)),
    ShapeStyle.sharp => _sharp,
  };

  /// Text fields, which may grow to several lines.
  OutlinedBorder field([double radius = 8]) => switch (style) {
    ShapeStyle.round => RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius * 2.5)),
    _ => control(radius),
  };

  /// Dialogs, cards, menus and panels.
  OutlinedBorder surface([double radius = 10]) => switch (style) {
    ShapeStyle.round => RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius * 1.6)),
    ShapeStyle.rounded => RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
    ShapeStyle.squircle => _squircle(radius * 3),
    ShapeStyle.clipped => CutCornerBorder(radius: BorderRadius.circular(radius), cut: _clip(radius)),
    ShapeStyle.sharp => _sharp,
  };

  /// A surface with its own corners, like a sheet rounded only on top.
  OutlinedBorder corners(BorderRadius radius) => switch (style) {
    ShapeStyle.round => RoundedRectangleBorder(borderRadius: radius * 1.6),
    ShapeStyle.rounded => RoundedRectangleBorder(borderRadius: radius),
    ShapeStyle.squircle => ContinuousRectangleBorder(borderRadius: radius * 3),
    ShapeStyle.clipped => CutCornerBorder(radius: radius, cut: _clip(radius.bottomRight.x)),
    ShapeStyle.sharp => _sharp,
  };

  /// iOS's smooth corners; they need a larger radius to look as round.
  static OutlinedBorder _squircle(double radius) =>
      ContinuousRectangleBorder(borderRadius: BorderRadius.circular(radius));

  /// Square, with just enough softening not to look jagged.
  static const OutlinedBorder _sharp = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(2)));

  /// Armada's cut is a little larger than the curves beside it.
  static double _clip(double radius) => (radius * 1.2).clamp(4, 14);

  @override
  MiscordShapes copyWith({ShapeStyle? style}) => MiscordShapes(style ?? this.style);

  @override
  MiscordShapes lerp(MiscordShapes? other, double t) => t < 0.5 ? this : (other ?? this);
}

/// Armada's shape: rounded corners, with the bottom-right one (and the
/// top-left, for server icons) cut off straight. Corners with no radius
/// stay square, cut or not.
class CutCornerBorder extends OutlinedBorder {
  const CutCornerBorder({
    super.side,
    this.radius = BorderRadius.zero,
    this.cut = 0,
    this.cutTopLeft = false,
    this.cutBottomRight = true,
  });

  final BorderRadius radius;
  final double cut;
  final bool cutTopLeft;
  final bool cutBottomRight;

  @override
  CutCornerBorder copyWith({BorderSide? side}) => CutCornerBorder(
    side: side ?? this.side,
    radius: radius,
    cut: cut,
    cutTopLeft: cutTopLeft,
    cutBottomRight: cutBottomRight,
  );

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.strokeInset);

  @override
  CutCornerBorder scale(double t) => CutCornerBorder(
    side: side.scale(t),
    radius: radius * t,
    cut: cut * t,
    cutTopLeft: cutTopLeft,
    cutBottomRight: cutBottomRight,
  );

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => a is CutCornerBorder && a.cutTopLeft == cutTopLeft
      ? CutCornerBorder(
          side: BorderSide.lerp(a.side, side, t),
          radius: BorderRadius.lerp(a.radius, radius, t)!,
          cut: lerpDouble(a.cut, cut, t)!,
          cutTopLeft: cutTopLeft,
          cutBottomRight: cutBottomRight,
        )
      : super.lerpFrom(a, t);

  Path _path(Rect rect) {
    final most = rect.shortestSide / 2;
    double size(Radius r, bool isCut) => r.x <= 0 ? 0 : (isCut ? cut : r.x).clamp(0, most);
    final tl = size(radius.topLeft, cutTopLeft);
    final tr = size(radius.topRight, false);
    final br = size(radius.bottomRight, cutBottomRight);
    final bl = size(radius.bottomLeft, false);
    final path = Path()..moveTo(rect.left + tl, rect.top);
    path.lineTo(rect.right - tr, rect.top);
    path.arcToPoint(Offset(rect.right, rect.top + tr), radius: Radius.circular(tr));
    path.lineTo(rect.right, rect.bottom - br);
    if (cutBottomRight) {
      path.lineTo(rect.right - br, rect.bottom);
    } else {
      path.arcToPoint(Offset(rect.right - br, rect.bottom), radius: Radius.circular(br));
    }
    path.lineTo(rect.left + bl, rect.bottom);
    path.arcToPoint(Offset(rect.left, rect.bottom - bl), radius: Radius.circular(bl));
    path.lineTo(rect.left, rect.top + tl);
    if (cutTopLeft) {
      path.lineTo(rect.left + tl, rect.top);
    } else {
      path.arcToPoint(Offset(rect.left + tl, rect.top), radius: Radius.circular(tl));
    }
    return path..close();
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _path(rect.deflate(side.strokeInset));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || side.width == 0) return;
    canvas.drawPath(_path(rect.deflate(side.strokeInset / 2)), side.toPaint());
  }

  @override
  bool operator ==(Object other) =>
      other is CutCornerBorder &&
      other.side == side &&
      other.radius == radius &&
      other.cut == cut &&
      other.cutTopLeft == cutTopLeft &&
      other.cutBottomRight == cutBottomRight;

  @override
  int get hashCode => Object.hash(side, radius, cut, cutTopLeft, cutBottomRight);
}

/// Clips [child] to [shape].
class ShapeClip extends StatelessWidget {
  const ShapeClip({super.key, required this.shape, required this.child});

  final ShapeBorder shape;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipPath(
    clipper: ShapeBorderClipper(shape: shape, textDirection: Directionality.maybeOf(context)),
    child: child,
  );
}

/// A text field's outline in any [OutlinedBorder] shape: filled inside,
/// with an optional line.
class ShapeInputBorder extends InputBorder {
  const ShapeInputBorder(this.shape, {super.borderSide = BorderSide.none});

  final OutlinedBorder shape;

  @override
  bool get isOutline => true;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(borderSide.width);

  @override
  ShapeInputBorder copyWith({BorderSide? borderSide}) =>
      ShapeInputBorder(shape, borderSide: borderSide ?? this.borderSide);

  @override
  ShapeInputBorder scale(double t) =>
      ShapeInputBorder(shape.scale(t) as OutlinedBorder, borderSide: borderSide.scale(t));

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      shape.getInnerPath(rect.deflate(borderSide.width), textDirection: textDirection);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      shape.getOuterPath(rect, textDirection: textDirection);

  @override
  void paint(
    Canvas canvas,
    Rect rect, {
    double? gapStart,
    double gapExtent = 0,
    double gapPercentage = 0,
    TextDirection? textDirection,
  }) {
    if (borderSide.style == BorderStyle.none) return;
    shape.copyWith(side: borderSide).paint(canvas, rect, textDirection: textDirection);
  }
}

extension MiscordTheme on BuildContext {
  MiscordColors get colors => Theme.of(this).extension<MiscordColors>()!;

  MiscordShapes get shapes => Theme.of(this).extension<MiscordShapes>() ?? const MiscordShapes(ShapeStyle.rounded);
}

ThemeData buildTheme(Brightness brightness, {ShapeStyle shape = ShapeStyle.rounded, MiscordColors? colors}) {
  final shapes = MiscordShapes(shape);
  // Whatever the theme, its text reads at WCAG's AA.
  final c = legibleColors(colors ?? (brightness == Brightness.dark ? MiscordColors.dark : MiscordColors.light));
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
    // Sailfish is a touch phone that Dart takes for Linux: behave as on Android.
    platform: isSailfish ? TargetPlatform.android : null,
    fontFamily: 'Inter',
    fontFamilyFallback: emojiFonts,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.chat,
    extensions: [c, shapes],
    visualDensity: VisualDensity.compact,
    splashFactory: NoSplash.splashFactory,
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(c.elevated),
        shape: WidgetStatePropertyAll(shapes.surface()),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(color: c.elevated, shape: shapes.surface()),
    dividerTheme: DividerThemeData(color: c.border, space: 1, thickness: 1),
    tooltipTheme: TooltipThemeData(
      decoration: ShapeDecoration(color: c.rail, shape: shapes.control(6)),
      textStyle: TextStyle(color: c.text, fontWeight: FontWeight.w600),
      waitDuration: const Duration(milliseconds: 250),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.rail,
      border: ShapeInputBorder(shapes.field()),
      labelStyle: TextStyle(color: c.textMuted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44), shape: shapes.control()),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(shape: shapes.control())),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: shapes.control())),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(shape: shapes.control())),
    menuButtonTheme: MenuButtonThemeData(style: MenuItemButton.styleFrom(shape: shapes.control(6))),
    dialogTheme: DialogThemeData(shape: shapes.surface(12)),
    chipTheme: ChipThemeData(shape: shapes.control()),
    cardTheme: CardThemeData(shape: shapes.surface()),
    listTileTheme: ListTileThemeData(shape: shapes.control()),
    bottomSheetTheme: BottomSheetThemeData(
      shape: shapes.corners(const BorderRadius.vertical(top: Radius.circular(16))),
    ),
  );
}
