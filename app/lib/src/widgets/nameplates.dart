import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../appearance.dart' show chatLook;
import '../message_header.dart' show Flair;
import '../profiles.dart';
import '../theme.dart';
import 'decorations.dart';
import '../l10n.dart';
import '../calm_ticker.dart';

/// One of the built-in pictures drawn behind a name in the member list,
/// Miscord's free take on Discord's nameplates.
class Nameplate {
  const Nameplate(this.id, this.name);

  /// What's saved in `com.miscord.nameplate`.
  final String id;
  final String name;
}

List<Nameplate> get nameplates => [
  Nameplate('glow', words.glow),
  Nameplate('tide', words.tide),
  Nameplate('stars', words.stars),
  Nameplate('petals', words.petals),
  Nameplate('lights', words.northernLights),
  Nameplate('embers', words.embers),
  Nameplate('circuit', words.circuit),
  Nameplate('skyline', words.skyline),
];

Nameplate? nameplateById(String? id) => nameplates.where((p) => p.id == id).firstOrNull;

/// [child] with [nameplate] behind it, clipped to [shape]. The picture
/// moves while the pointer is over it (and once when it appears, if
/// [playOnShow]), settles when the pointer leaves, and stays still for
/// those who've asked for less motion.
class NameplateBackdrop extends StatefulWidget {
  const NameplateBackdrop({
    super.key,
    required this.nameplate,
    required this.colors,
    required this.child,
    this.shape,
    this.opacity = 1,
    this.playOnShow = false,
  });

  /// A nameplate id; unknown ones draw nothing.
  final String? nameplate;
  final List<Color> colors;
  final Widget child;

  /// The row's shape; the theme's control shape when not given.
  final ShapeBorder? shape;

  /// Dims the picture, as for offline members.
  final double opacity;
  final bool playOnShow;

  @override
  State<NameplateBackdrop> createState() => _NameplateBackdropState();
}

class _NameplateBackdropState extends State<NameplateBackdrop> with CalmTickerProviderStateMixin {
  late final _loop = AnimationController(vsync: this, duration: const Duration(seconds: 6));
  bool _shown = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_shown && widget.playOnShow) {
      _shown = true;
      _once();
    }
  }

  bool get _still => nameplateById(widget.nameplate) == null || MediaQuery.maybeDisableAnimationsOf(context) == true;

  void _once() {
    if (_still || _loop.isAnimating) return;
    _loop
      ..value = 0
      ..forward();
  }

  void _start() {
    if (_still) return;
    _loop.repeat();
  }

  // Runs on to the end of the loop, which is the resting pose.
  void _settle() {
    if (_loop.isAnimating) _loop.forward();
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final plate = nameplateById(widget.nameplate);
    if (plate == null || widget.opacity <= 0) return widget.child;
    final shape = widget.shape ?? context.shapes.control();
    return MouseRegion(
      onEnter: (_) => _start(),
      onExit: (_) => _settle(),
      // Its own layer, with the row's text in another, so a frame of the
      // picture repaints neither the list nor the name over it.
      child: RepaintBoundary(
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: shape, textDirection: Directionality.maybeOf(context)),
          child: CustomPaint(
            painter: NameplatePainter(
              plate.id,
              progress: _loop,
              colors: widget.colors,
              dark: context.colors.chat.computeLuminance() <= 0.4,
              opacity: widget.opacity,
            ),
            child: RepaintBoundary(child: widget.child),
          ),
        ),
      ),
    );
  }
}

/// [child] with [userId]'s nameplate behind it, in their colours, once
/// their profile has come in.
class FlairNameplate extends StatelessWidget {
  const FlairNameplate({super.key, required this.userId, required this.child, this.opacity = 1});

  final String userId;
  final Widget child;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final card = ProfileScope.maybeOf(context)?.of(userId);
    if (nameplateById(card?.nameplate) == null || !chatLook(context).showsFlair(Flair.nameplates)) return child;
    return NameplateBackdrop(
      nameplate: card!.nameplate,
      colors: decorationColors(theme: card.themeColors, accent: card.accentColor, fallback: context.colors.accent),
      opacity: opacity,
      child: child,
    );
  }
}

/// Paints a nameplate across its canvas, strongest at the right and faded
/// out towards the left, where the avatar and name sit. [progress] runs 0
/// to 1 per loop, and 0 and 1 are the same resting pose.
class NameplatePainter extends CustomPainter {
  NameplatePainter(this.id, {required this.progress, required this.colors, this.dark = true, this.opacity = 1})
    : super(repaint: progress);

  final String id;
  final Animation<double> progress;

  /// Three colours, as [decorationColors] gives.
  final List<Color> colors;

  /// Drawn on a dark theme; light themes get softer pictures.
  final bool dark;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final strength = (dark ? 0.75 : 0.6) * opacity;
    canvas.saveLayer(rect, Paint());
    _picture(canvas, size, progress.value);
    // Fades the picture in from the left, keeping the name readable.
    canvas.drawRect(
      rect,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0),
            Colors.white.withValues(alpha: strength * 0.35),
            Colors.white.withValues(alpha: strength),
          ],
          stops: const [0.05, 0.45, 1],
        ).createShader(rect),
    );
    canvas.restore();
  }

  void _picture(Canvas canvas, Size size, double t) {
    final w = size.width, h = size.height;
    final turn = t * 2 * math.pi;
    final rect = Offset.zero & size;
    final [a, b, c] = colors;
    // The same picture every time, everywhere.
    final random = math.Random(id.codeUnits.fold<int>(0, (seed, unit) => seed * 31 + unit));
    Paint fill(Color color) => Paint()..color = color;

    void wash(List<Color> colors, {Alignment begin = Alignment.centerLeft, Alignment end = Alignment.centerRight}) =>
        canvas.drawRect(
          rect,
          Paint()..shader = LinearGradient(begin: begin, end: end, colors: colors).createShader(rect),
        );

    switch (id) {
      case 'glow':
        wash([a, b, c]);
        // A sheen that sweeps across and is off the plate at rest.
        final x = -w * 0.4 + t * w * 1.8;
        canvas.drawRect(
          rect,
          Paint()
            ..shader = LinearGradient(
              colors: [
                Colors.white.withValues(alpha: 0),
                Colors.white.withValues(alpha: 0.35),
                Colors.white.withValues(alpha: 0),
              ],
            ).createShader(Rect.fromLTWH(x - w * 0.2, 0, w * 0.4, h)),
        );
      case 'tide':
        wash(
          [a.withValues(alpha: 0.5), b.withValues(alpha: 0.7)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        );
        for (var i = 0; i < 3; i++) {
          final level = h * (0.35 + i * 0.2);
          final amplitude = h * (0.09 - i * 0.015);
          final waves = 2.0 + i;
          final path = Path()..moveTo(0, h);
          for (var x = 0.0; x <= w; x += 4) {
            final phase = x / w * waves * 2 * math.pi + turn * (i.isEven ? 1 : -1) + i;
            path.lineTo(x, level + math.sin(phase) * amplitude);
          }
          path
            ..lineTo(w, h)
            ..close();
          canvas.drawPath(path, fill(Color.lerp(b, c, i / 2)!.withValues(alpha: 0.55 + i * 0.15)));
        }
      case 'stars':
        wash(
          [Color.lerp(a, Colors.black, 0.55)!, Color.lerp(c, Colors.black, 0.35)!],
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
        );
        for (var i = 0; i < 38; i++) {
          final p = Offset(random.nextDouble() * w, random.nextDouble() * h);
          final r = 0.6 + random.nextDouble() * 1.3;
          final twinkle = 0.55 + 0.45 * math.cos(turn * (1 + i % 3) + i * 1.7);
          canvas.drawCircle(p, r, fill(Color.lerp(Colors.white, b, 0.25)!.withValues(alpha: twinkle)));
          if (r > 1.6) {
            final glint = Paint()
              ..color = Colors.white.withValues(alpha: twinkle * 0.7)
              ..strokeWidth = 0.8;
            canvas
              ..drawLine(p - Offset(r * 2.5, 0), p + Offset(r * 2.5, 0), glint)
              ..drawLine(p - Offset(0, r * 2.5), p + Offset(0, r * 2.5), glint);
          }
        }
      case 'petals':
        wash([a.withValues(alpha: 0.35), Color.lerp(b, Colors.white, 0.2)!.withValues(alpha: 0.7)]);
        for (var i = 0; i < 16; i++) {
          final x0 = random.nextDouble() * w, y0 = random.nextDouble() * h;
          final size = h * (0.1 + random.nextDouble() * 0.08);
          // A whole number of widths and heights per loop, so it wraps.
          final x = (x0 + t * w) % w, y = (y0 + t * h * 2) % h;
          final spin = turn * (i.isEven ? 1 : -1) + i;
          for (final dx in [0.0, -w]) {
            for (final dy in [0.0, -h]) {
              canvas
                ..save()
                ..translate(x + dx, y + dy)
                ..rotate(spin);
              final petal = Path()
                ..moveTo(0, -size)
                ..quadraticBezierTo(size * 0.8, 0, 0, size)
                ..quadraticBezierTo(-size * 0.8, 0, 0, -size);
              canvas
                ..drawPath(petal, fill(Color.lerp(c, Colors.white, 0.45)!.withValues(alpha: 0.9)))
                ..restore();
            }
          }
        }
      case 'lights':
        wash([Color.lerp(a, Colors.black, 0.6)!, Color.lerp(b, Colors.black, 0.5)!]);
        for (var i = 0; i < 3; i++) {
          final color = [a, b, c][i];
          final path = Path();
          for (var x = 0.0; x <= w; x += 4) {
            final y = h * (0.3 + 0.15 * i) + math.sin(x / w * 3 * math.pi + turn + i * 2) * h * 0.18;
            x == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
          }
          canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = h * 0.28
              ..color = Color.lerp(color, Colors.white, 0.2)!.withValues(alpha: 0.5)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.12),
          );
        }
      case 'embers':
        wash(
          [Color.lerp(a, Colors.black, 0.4)!, Color.lerp(c, Colors.black, 0.2)!],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        );
        canvas.drawRect(
          Rect.fromLTWH(0, h * 0.55, w, h * 0.45),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [b.withValues(alpha: 0), b.withValues(alpha: 0.7)],
            ).createShader(Rect.fromLTWH(0, h * 0.55, w, h * 0.45)),
        );
        for (var i = 0; i < 22; i++) {
          final x0 = random.nextDouble() * w;
          final rise = (random.nextDouble() + t) % 1;
          final x = x0 + math.sin(rise * 2 * math.pi + i) * h * 0.15;
          final y = h * (1.1 - rise * 1.2);
          final fade = math.sin(rise * math.pi);
          canvas.drawCircle(
            Offset(x, y),
            0.8 + random.nextDouble() * 1.4,
            fill(Color.lerp(Colors.amber, c, 0.3)!.withValues(alpha: fade)),
          );
        }
      case 'circuit':
        wash([Color.lerp(a, Colors.black, 0.55)!, Color.lerp(c, Colors.black, 0.45)!]);
        final line = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = b.withValues(alpha: 0.7);
        for (var i = 0; i < 7; i++) {
          final y = h * (0.15 + random.nextDouble() * 0.7);
          final x1 = w * (0.1 + random.nextDouble() * 0.4);
          final x2 = x1 + w * (0.15 + random.nextDouble() * 0.3);
          final y2 = (y + (random.nextBool() ? 1 : -1) * h * 0.25).clamp(h * 0.1, h * 0.9);
          final trace = Path()
            ..moveTo(0, y)
            ..lineTo(x1, y)
            ..lineTo(x1 + (y2 - y).abs(), y2)
            ..lineTo(x2, y2);
          canvas
            ..drawPath(trace, line)
            ..drawCircle(Offset(x2, y2), 2.2, fill(c));
          // A pulse running along the trace.
          for (final metric in trace.computeMetrics()) {
            final at = metric.getTangentForOffset(((t + i / 7) % 1) * metric.length);
            if (at != null) {
              canvas.drawCircle(
                at.position,
                2,
                fill(Color.lerp(c, Colors.white, 0.5)!)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
              );
            }
          }
        }
      case 'skyline':
        wash(
          [Color.lerp(a, Colors.black, 0.3)!, Color.lerp(c, Colors.white, 0.1)!],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        );
        canvas.drawCircle(
          Offset(w * 0.78, h * 0.42),
          h * 0.26,
          fill(Color.lerp(b, Colors.white, 0.5)!.withValues(alpha: 0.85)),
        );
        final dusk = Color.lerp(a, Colors.black, 0.75)!;
        var x = 0.0;
        var n = 0;
        while (x < w) {
          final width = h * (0.25 + random.nextDouble() * 0.35);
          final top = h * (0.3 + random.nextDouble() * 0.45);
          canvas.drawRect(Rect.fromLTRB(x, top, x + width - 1, h), fill(dusk));
          for (var wy = top + 4; wy < h - 3; wy += 5) {
            for (var wx = x + 3; wx < x + width - 4; wx += 5) {
              n++;
              if (n % 3 != 0) continue;
              final lit = 0.5 + 0.5 * math.cos(turn + n * 0.9);
              canvas.drawRect(
                Rect.fromLTWH(wx, wy, 2, 2),
                fill(Color.lerp(Colors.amber, b, 0.3)!.withValues(alpha: 0.3 + lit * 0.6)),
              );
            }
          }
          x += width;
        }
    }
  }

  @override
  bool shouldRepaint(NameplatePainter old) =>
      old.id != id || old.dark != dark || old.opacity != opacity || !_sameColors(old.colors, colors);

  static bool _sameColors(List<Color> a, List<Color> b) =>
      a.length == b.length && [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((s) => s);
}
