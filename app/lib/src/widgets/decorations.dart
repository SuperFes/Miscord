import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../appearance.dart' show chatLook;
import '../clock.dart';
import '../message_header.dart' show Flair;
import '../presence.dart';
import '../profiles.dart';
import '../theme.dart';
import 'avatar.dart';
import '../calm_ticker.dart';

/// One of the built-in frames drawn around an avatar, Miscord's free take
/// on Discord's avatar decorations.
class AvatarDecoration {
  const AvatarDecoration(this.id, this.name);

  /// What's saved in `com.miscord.avatar_decoration`.
  final String id;
  final String name;
}

const avatarDecorations = [
  AvatarDecoration('aurora', 'Aurora'),
  AvatarDecoration('neon', 'Neon'),
  AvatarDecoration('orbit', 'Orbit'),
  AvatarDecoration('sparkles', 'Sparkles'),
  AvatarDecoration('bubbles', 'Bubbles'),
  AvatarDecoration('halo', 'Halo'),
  AvatarDecoration('crown', 'Crown'),
];

AvatarDecoration? decorationById(String? id) => avatarDecorations.where((d) => d.id == id).firstOrNull;

/// The colours someone's decoration is drawn in: their profile theme's,
/// else their accent, else [fallback], always three.
List<Color> decorationColors({List<String> theme = const [], String? accent, required Color fallback}) {
  final picked = [...theme.map(parseHexColor).nonNulls];
  if (picked.isEmpty) picked.add(parseHexColor(accent) ?? fallback);
  if (picked.length == 1) {
    final hsl = HSLColor.fromColor(picked.first);
    picked.add(hsl.withHue((hsl.hue + 60) % 360).toColor());
  }
  return [picked[0], Color.lerp(picked[0], picked[1], 0.5)!, picked[1]];
}

/// [child], an avatar [size] across, with [decoration] drawn around it. The
/// frame plays a couple of times when it appears (if [playOnShow]) and
/// whenever the pointer is over it, then rests, and stays still for those
/// who've asked for less motion. Nothing plays on a clock: once each
/// played on its own every 20 to 60 seconds, and a member list full of them
/// kept Miscord drawing every few seconds, even minimised.
class DecoratedAvatar extends StatefulWidget {
  const DecoratedAvatar({
    super.key,
    required this.decoration,
    required this.size,
    required this.colors,
    required this.child,
    this.playOnShow = false,
    this.play = false,
    this.dot,
  });

  /// A decoration id; unknown ones draw nothing.
  final String? decoration;
  final double size;
  final List<Color> colors;
  final Widget child;
  final bool playOnShow;

  /// Plays once each time this turns true, as when the pointer comes onto
  /// the row the avatar is in.
  final bool play;

  /// The avatar's status dot, drawn again over the frame in a bite out of
  /// it, as the picture has one: a frame would otherwise paint across it.
  final PresenceDot? dot;

  @override
  State<DecoratedAvatar> createState() => _DecoratedAvatarState();
}

class _DecoratedAvatarState extends State<DecoratedAvatar> with CalmTickerProviderStateMixin {
  late final _loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 2800));
  bool _shown = false;

  bool get _canPlay =>
      decorationById(widget.decoration) != null && MediaQuery.maybeDisableAnimationsOf(context) != true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_shown && widget.playOnShow) {
      _shown = true;
      _play(2);
    }
  }

  @override
  void didUpdateWidget(DecoratedAvatar old) {
    super.didUpdateWidget(old);
    // A new pick shows itself off.
    if (widget.playOnShow && old.decoration != widget.decoration) _play(1);
    if (widget.play && !old.play) _play(1);
  }

  void _play(int times) {
    if (!_canPlay) return;
    if (_loop.isAnimating) return;
    _loop
      ..value = 0
      ..repeat(count: times);
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final decoration = decorationById(widget.decoration);
    if (decoration == null) return widget.child;
    final size = widget.size;
    // Its own layer, with the picture in another, so a frame of the
    // decoration repaints neither the list nor the avatar.
    final framed = RepaintBoundary(
      child: CustomPaint(
        foregroundPainter: DecorationPainter(
          decoration.id,
          progress: _loop,
          colors: widget.colors,
          shape: (s) => context.shapes.avatar(s),
        ),
        child: RepaintBoundary(
          child: SizedBox.square(dimension: size, child: widget.child),
        ),
      ),
    );
    final dot = widget.dot;
    return MouseRegion(
      onEnter: (_) => _play(1),
      child: dot == null
          ? framed
          : SizedBox.square(
              dimension: size,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  ClipPath(clipper: PresenceBite(size), child: framed),
                  dot,
                ],
              ),
            ),
    );
  }
}

/// A message sent this recently is landing as it's shown, rather than
/// history scrolled to: its author's decoration plays as it comes.
const landingWithin = Duration(seconds: 10);

/// Whether a message sent at [sentMs] is landing now; see [landingWithin].
bool landing(int sentMs) {
  final age = clock().millisecondsSinceEpoch - sentMs;
  return age > -landingWithin.inMilliseconds && age < landingWithin.inMilliseconds;
}

/// Someone's avatar in a list, with their presence dot and, once their
/// profile has come in, their decoration in their colours.
class FlairAvatar extends StatelessWidget {
  const FlairAvatar({
    super.key,
    required this.userId,
    required this.name,
    this.mxc,
    this.size = 40,
    this.presence = true,
    this.play = false,
    this.playOnShow = false,
  });

  final String userId;
  final String name;
  final String? mxc;
  final double size;

  /// Shows their presence dot.
  final bool presence;

  /// See [DecoratedAvatar.play].
  final bool play;

  /// See [DecoratedAvatar.playOnShow]: as their message lands, say.
  final bool playOnShow;

  @override
  Widget build(BuildContext context) {
    final avatar = presence
        ? PresenceAvatar(userId: userId, name: name, mxc: mxc, size: size)
        : Avatar(userId: userId, name: name, mxc: mxc, size: size);
    final card = ProfileScope.maybeOf(context)?.of(userId);
    if (decorationById(card?.avatarDecoration) == null || !chatLook(context).showsFlair(Flair.decorations)) {
      return avatar;
    }
    return DecoratedAvatar(
      decoration: card!.avatarDecoration,
      size: size,
      colors: decorationColors(theme: card.themeColors, accent: card.accentColor, fallback: context.colors.accent),
      play: play,
      playOnShow: playOnShow,
      dot: presence ? presenceDotFor(context, userId, size) : null,
      child: avatar,
    );
  }
}

/// Paints a decoration around a square avatar the size of its canvas,
/// reaching a little past its edges. [progress] runs 0 to 1 per loop, and
/// 0 and 1 are the same resting pose.
class DecorationPainter extends CustomPainter {
  DecorationPainter(this.id, {required this.progress, required this.colors, required this.shape})
    : super(repaint: progress);

  final String id;
  final Animation<double> progress;

  final List<Color> colors;

  /// The avatar's shape at a size, so frames follow round, squircle or
  /// clipped avatars alike.
  final ShapeBorder Function(double size) shape;

  static const _gold = Color(0xFFFFD86B);

  @override
  void paint(Canvas canvas, Size size) {
    _paintAt(canvas, size, progress.value);
  }

  void _paintAt(Canvas canvas, Size size, double t) {
    final s = size.width;
    final turn = t * 2 * math.pi;
    Path frame(double grow) {
      final rect = (Offset.zero & size).inflate(s * grow);
      return shape(rect.width).getOuterPath(rect);
    }

    Paint stroke(double width, Color color) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * width
      ..color = color;
    Paint glow(double width, Color color, double blur) =>
        stroke(width, color)..maskFilter = MaskFilter.blur(BlurStyle.normal, s * blur);

    switch (id) {
      case 'aurora':
        final rect = (Offset.zero & size).inflate(s * 0.07);
        final sweep = SweepGradient(
          colors: [...colors, colors.first],
          transform: GradientRotation(turn),
        ).createShader(rect);
        final path = frame(0.07);
        canvas.drawPath(path, glow(0.08, Colors.white, 0.05)..shader = sweep);
        canvas.drawPath(path, stroke(0.06, Colors.white)..shader = sweep);
      case 'neon':
        final path = frame(0.06);
        final pulse = 0.5 + 0.5 * math.cos(turn * 2);
        canvas.drawPath(path, glow(0.07, colors.first.withValues(alpha: 0.9), 0.04 + 0.05 * pulse));
        canvas.drawPath(path, stroke(0.035, Color.lerp(colors.first, Colors.white, 0.55)!));
      case 'orbit':
        final path = frame(0.08);
        canvas.drawPath(path, stroke(0.02, colors.first.withValues(alpha: 0.45)));
        final metric = path.computeMetrics().firstOrNull;
        if (metric == null) return;
        for (var i = 0; i < 3; i++) {
          final at = metric.getTangentForOffset(((t + i / 3) % 1) * metric.length)?.position;
          if (at == null) continue;
          final color = colors[i % colors.length];
          canvas.drawCircle(
            at,
            s * 0.07,
            Paint()
              ..color = color.withValues(alpha: 0.5)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.04),
          );
          canvas.drawCircle(at, s * 0.045, Paint()..color = Color.lerp(color, Colors.white, 0.3)!);
        }
      case 'sparkles':
        final centre = size.center(Offset.zero);
        for (var i = 0; i < 6; i++) {
          final angle = -math.pi / 2 + i * math.pi / 3 + 0.35;
          final reach = s * (i.isEven ? 0.62 : 0.68);
          final twinkle = 0.55 + 0.45 * math.cos(turn * 2 + i * 1.7);
          final at = centre + Offset(math.cos(angle), math.sin(angle)) * reach;
          _star(canvas, at, s * 0.09 * twinkle, colors[i % colors.length], s);
        }
      case 'bubbles':
        for (var i = 0; i < 9; i++) {
          final rise = (t + i / 9) % 1;
          final left = i.isEven;
          final x = left ? s * (-0.08 + 0.1 * math.sin(i + rise * 4)) : s * (1.08 - 0.1 * math.sin(i + rise * 4));
          final y = s * (1.05 - rise * 1.2);
          final fade = math.sin(rise * math.pi);
          final r = s * (0.035 + 0.02 * (i % 3));
          canvas.drawCircle(Offset(x, y), r, stroke(0.018, colors[i % colors.length].withValues(alpha: 0.9 * fade)));
          canvas.drawCircle(
            Offset(x - r * 0.35, y - r * 0.35),
            r * 0.25,
            Paint()..color = Colors.white.withValues(alpha: 0.7 * fade),
          );
        }
      case 'halo':
        final bob = math.sin(turn) * s * 0.03;
        final ring = Rect.fromCenter(center: Offset(s / 2, -s * 0.06 + bob), width: s * 0.62, height: s * 0.17);
        canvas.drawOval(ring, glow(0.06, _gold.withValues(alpha: 0.8), 0.05));
        canvas.drawOval(ring, stroke(0.045, const Color(0xFFFFF1B8)));
      case 'crown':
        final bob = math.sin(turn) * s * 0.025;
        canvas.save();
        canvas.translate(s * 0.8, s * 0.02 + bob);
        canvas.rotate(0.38 + math.sin(turn) * 0.05);
        final w = s * 0.42;
        final h = s * 0.3;
        final crown = Path()
          ..moveTo(-w / 2, h / 2)
          ..lineTo(-w / 2, -h * 0.25)
          ..lineTo(-w / 4, h * 0.08)
          ..lineTo(0, -h / 2)
          ..lineTo(w / 4, h * 0.08)
          ..lineTo(w / 2, -h * 0.25)
          ..lineTo(w / 2, h / 2)
          ..close();
        canvas.drawPath(
          crown,
          Paint()
            ..color = Colors.black.withValues(alpha: 0.35)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.03),
        );
        canvas.drawPath(
          crown,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFFF1B8), _gold, Color(0xFFE0A526)],
            ).createShader(Rect.fromCenter(center: Offset.zero, width: w, height: h)),
        );
        canvas.drawPath(crown, stroke(0.012, const Color(0xFFB57E10)));
        final gleam = 0.6 + 0.4 * math.cos(turn * 2);
        canvas.drawCircle(Offset(0, h * 0.22), s * 0.04, Paint()..color = colors.first);
        canvas.drawCircle(
          Offset(-s * 0.012, h * 0.22 - s * 0.012),
          s * 0.014,
          Paint()..color = Colors.white.withValues(alpha: gleam),
        );
        canvas.restore();
    }
  }

  /// A four-pointed sparkle.
  void _star(Canvas canvas, Offset at, double r, Color color, double s) {
    final star = Path()
      ..moveTo(at.dx, at.dy - r)
      ..quadraticBezierTo(at.dx, at.dy, at.dx + r, at.dy)
      ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy + r)
      ..quadraticBezierTo(at.dx, at.dy, at.dx - r, at.dy)
      ..quadraticBezierTo(at.dx, at.dy, at.dx, at.dy - r)
      ..close();
    canvas.drawPath(
      star,
      Paint()
        ..color = color.withValues(alpha: 0.6)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.025),
    );
    canvas.drawPath(star, Paint()..color = Color.lerp(color, Colors.white, 0.45)!);
  }

  @override
  bool shouldRepaint(DecorationPainter old) =>
      old.id != id || old.progress != progress || !listEquals(old.colors, colors) || old.shape != shape;
}
