import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../appearance.dart';

/// How long each effect plays.
Duration effectLength(String effect) => switch (effect) {
  'snowfall' || 'rainfall' => const Duration(seconds: 6),
  'fireworks' || 'spaceinvaders' => const Duration(seconds: 5),
  _ => const Duration(seconds: 4),
};

/// Plays [effects] over [child] as messages with them come in, unless
/// they're turned off or motion is reduced. Taps go through.
class EffectOverlay extends StatefulWidget {
  const EffectOverlay({super.key, required this.effects, required this.child});

  final ValueListenable<({String effect, int n})?> effects;
  final Widget child;

  @override
  State<EffectOverlay> createState() => _EffectOverlayState();
}

class _EffectOverlayState extends State<EffectOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(vsync: this);
  String? _playing;
  int _seed = 0;

  @override
  void initState() {
    super.initState();
    widget.effects.addListener(_arrived);
    _time.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) setState(() => _playing = null);
    });
  }

  @override
  void didUpdateWidget(EffectOverlay old) {
    super.didUpdateWidget(old);
    if (old.effects != widget.effects) {
      old.effects.removeListener(_arrived);
      widget.effects.addListener(_arrived);
    }
  }

  void _arrived() {
    final arrived = widget.effects.value;
    if (arrived == null || !mounted) return;
    final on = AppearanceScope.maybeOf(context)?.value.effects ?? true;
    if (!on || (MediaQuery.maybeDisableAnimationsOf(context) ?? false)) return;
    setState(() {
      _playing = arrived.effect;
      _seed = arrived.n;
    });
    _time
      ..duration = effectLength(arrived.effect)
      ..forward(from: 0);
  }

  @override
  void dispose() {
    widget.effects.removeListener(_arrived);
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playing = _playing;
    return Stack(
      children: [
        Positioned.fill(child: widget.child),
        if (playing != null)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  key: const Key('message-effect'),
                  painter: EffectPainter(playing, _time, seed: _seed, length: effectLength(playing)),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Draws [effect] at [time] (0 to 1 of [length]).
class EffectPainter extends CustomPainter {
  EffectPainter(this.effect, this.time, {required this.seed, required this.length}) : super(repaint: time);

  final String effect;
  final Animation<double> time;
  final int seed;
  final Duration length;

  static final _emoji = <String, TextPainter>{};

  /// [emoji] laid out at [size], kept for the next frame.
  static TextPainter emoji(String emoji, double size) => _emoji.putIfAbsent(
    '$emoji$size',
    () => TextPainter(
      text: TextSpan(
        text: emoji,
        style: TextStyle(fontSize: size),
      ),
      textDirection: TextDirection.ltr,
    )..layout(),
  );

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = time.value;
    final s = t * length.inMilliseconds / 1000;
    // The same pieces every frame: each from its own numbers.
    final rng = Random(seed);
    // Everything fades over the last fifth.
    final fade = t < 0.8 ? 1.0 : (1 - t) / 0.2;
    canvas.clipRect(Offset.zero & size);
    switch (effect) {
      case 'confetti':
        _confetti(canvas, size, s, rng, fade);
      case 'fireworks':
        _fireworks(canvas, size, s, rng, fade);
      case 'rainfall':
        _rain(canvas, size, s, rng, fade);
      case 'snowfall':
        _snow(canvas, size, s, rng, fade);
      case 'spaceinvaders':
        _invaders(canvas, size, s, rng, fade);
      case 'hearts':
        _hearts(canvas, size, s, rng, fade);
    }
  }

  static const _confettiColours = [
    Color(0xFFF2545B),
    Color(0xFFFFC145),
    Color(0xFF4CC9F0),
    Color(0xFF7BD389),
    Color(0xFFB388EB),
    Color(0xFFFF8FAB),
  ];

  /// Thrown up from the bottom corners, falling and turning.
  void _confetti(Canvas canvas, Size size, double s, Random rng, double fade) {
    final paint = Paint();
    const gravity = 900.0;
    for (var i = 0; i < 160; i++) {
      final left = i.isEven;
      final angle = (left ? -pi / 2 + 0.15 : -pi / 2 - 0.15) + (left ? 1 : -1) * rng.nextDouble() * 0.6;
      final speed = size.height * (0.9 + rng.nextDouble() * 0.7) + 300;
      final start = Offset(left ? 0 : size.width, size.height);
      final delay = rng.nextDouble() * 0.4;
      final spin = (rng.nextDouble() - 0.5) * 14;
      final w = 6 + rng.nextDouble() * 6;
      final colour = _confettiColours[rng.nextInt(_confettiColours.length)];
      final at = s - delay;
      if (at < 0) continue;
      // Air holds it back: it slows, then drifts down.
      final drag = 1 - exp(-at * 1.6);
      final x = start.dx + cos(angle) * speed * drag / 1.6 + sin(at * 3 + i) * 12;
      final y = start.dy + sin(angle) * speed * drag / 1.6 + 0.5 * gravity * at * at * 0.35;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(at * spin);
      paint.color = colour.withValues(alpha: fade);
      if (i % 3 == 0) {
        canvas.drawCircle(Offset.zero, w / 2.5, paint);
      } else {
        canvas.drawRect(
          Rect.fromCenter(center: Offset.zero, width: w, height: w * 0.45 * (cos(at * spin) + 1.2)),
          paint,
        );
      }
      canvas.restore();
    }
  }

  /// Bursts here and there, their sparks falling and fading.
  void _fireworks(Canvas canvas, Size size, double s, Random rng, double fade) {
    final paint = Paint();
    for (var b = 0; b < 7; b++) {
      final centre = Offset(
        size.width * (0.15 + rng.nextDouble() * 0.7),
        size.height * (0.12 + rng.nextDouble() * 0.45),
      );
      final at = s - b * 0.55 - rng.nextDouble() * 0.3;
      final colour = _confettiColours[rng.nextInt(_confettiColours.length)];
      final sparks = 40 + rng.nextInt(20);
      final reach = 80 + rng.nextDouble() * 70;
      if (at < 0) continue;
      final rise = 0.35;
      if (at < rise) {
        // The rocket going up.
        final from = Offset(centre.dx, size.height);
        final p = Offset.lerp(from, centre, Curves.easeOut.transform(at / rise))!;
        paint
          ..color = colour.withValues(alpha: fade)
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(p, p + const Offset(0, 14), paint);
        continue;
      }
      final burst = at - rise;
      final life = (1 - burst / 1.6).clamp(0.0, 1.0);
      if (life == 0) continue;
      final burstRng = Random(seed * 31 + b);
      for (var k = 0; k < sparks; k++) {
        final a = (k + burstRng.nextDouble() * 0.8) / sparks * 2 * pi;
        final own = reach * (0.45 + burstRng.nextDouble() * 0.55);
        Offset at(double t) {
          final r = own * (1 - exp(-t * 3));
          return centre + Offset(cos(a) * r, sin(a) * r + 40 * t * t);
        }

        final p = at(burst);
        final colour2 = Color.lerp(Colors.white, colour, (burst * 3).clamp(0.0, 1.0))!;
        // A trail behind it, fainter.
        paint
          ..color = colour2.withValues(alpha: life * fade * 0.4)
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(at(max(0, burst - 0.12)), p, paint);
        paint.color = colour2.withValues(alpha: life * fade);
        canvas.drawCircle(p, 2.0, paint);
      }
    }
  }

  void _rain(Canvas canvas, Size size, double s, Random rng, double fade) {
    final paint = Paint()
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 140; i++) {
      final x0 = rng.nextDouble() * (size.width + 100);
      final speed = 700 + rng.nextDouble() * 400;
      final phase = rng.nextDouble();
      final len = 12 + rng.nextDouble() * 14;
      final fall = size.height + len;
      final y = (phase * fall + s * speed) % fall - len;
      final x = x0 - (y + len) * 0.12;
      paint.color = const Color(0xFF7FA7D9).withValues(alpha: 0.65 * fade * min(1, s * 2));
      canvas.drawLine(Offset(x, y), Offset(x - len * 0.12, y + len), paint);
    }
  }

  void _snow(Canvas canvas, Size size, double s, Random rng, double fade) {
    final flake = Paint();
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6;
    for (var i = 0; i < 110; i++) {
      final x0 = rng.nextDouble() * size.width;
      final r = 1.5 + rng.nextDouble() * 3;
      final speed = 30 + r * 18;
      final phase = rng.nextDouble();
      final sway = 10 + rng.nextDouble() * 20;
      final fall = size.height + 2 * r;
      final y = (phase * fall + s * speed) % fall - r;
      final x = x0 + sin(s * 1.2 + i) * sway;
      final alpha = fade * min(1, s * 1.5);
      flake.color = Colors.white.withValues(alpha: 0.9 * alpha);
      // A faint edge, so it shows on light themes too.
      edge.color = const Color(0xFF8AA4C0).withValues(alpha: 0.5 * alpha);
      canvas.drawCircle(Offset(x, y), r, flake);
      canvas.drawCircle(Offset(x, y), r, edge);
    }
  }

  /// Rows marching side to side, a step lower at each edge.
  void _invaders(Canvas canvas, Size size, double s, Random rng, double fade) {
    const cell = 34.0;
    final cols = min(8, max(3, (size.width / cell / 1.6).floor()));
    const rows = 3;
    final block = cols * cell;
    final room = max(0.0, size.width - block - 16);
    // Across and back takes this long.
    const pass = 1.6;
    final legs = s / pass;
    final leg = legs.floor();
    final along = legs - leg;
    final dx = 8 + (leg.isEven ? along : 1 - along) * room;
    final dy = 12 + leg * 22.0 + (along < 0.1 ? along / 0.1 * 22 - 22 : 0).clamp(-22.0, 0);
    final step = (s * 4).floor().isEven;
    final glyph = emoji('👾', step ? 24 : 23);
    canvas.saveLayer(Offset.zero & size, Paint()..color = Colors.white.withValues(alpha: fade));
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        glyph.paint(canvas, Offset(dx + c * cell, dy + r * cell));
      }
    }
    canvas.restore();
  }

  /// Rising from the bottom, swaying.
  void _hearts(Canvas canvas, Size size, double s, Random rng, double fade) {
    for (var i = 0; i < 26; i++) {
      final x0 = size.width * (0.05 + rng.nextDouble() * 0.9);
      final delay = rng.nextDouble() * 1.8;
      final speed = 110 + rng.nextDouble() * 120;
      final px = (22 + rng.nextInt(4) * 6).toDouble();
      final at = s - delay;
      if (at < 0) continue;
      final y = size.height - at * speed;
      if (y < -px) continue;
      final x = x0 + sin(at * 2.2 + i) * 18;
      final glyph = emoji('💝', px);
      final grow = min(1.0, at * 3);
      canvas.saveLayer(null, Paint()..color = Colors.white.withValues(alpha: fade * grow));
      canvas.translate(x, y);
      canvas.scale(0.6 + 0.4 * grow);
      glyph.paint(canvas, Offset(-glyph.width / 2, -glyph.height / 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(EffectPainter old) => old.effect != effect || old.seed != seed || old.time != time;
}
