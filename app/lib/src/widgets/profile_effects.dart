import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../calm_ticker.dart';

/// One of the built-in effects played across a whole profile card, Miscord's
/// free take on Discord's profile effects.
class ProfileEffect {
  const ProfileEffect(this.id, this.name);

  /// What's saved in `com.miscord.profile_effect`.
  final String id;
  final String name;
}

const profileEffects = [
  ProfileEffect('snowfall', 'Snowfall'),
  ProfileEffect('embers', 'Embers'),
  ProfileEffect('hearts', 'Hearts'),
  ProfileEffect('confetti', 'Confetti'),
  ProfileEffect('starlight', 'Starlight'),
  ProfileEffect('petals', 'Petals'),
  ProfileEffect('fireflies', 'Fireflies'),
];

ProfileEffect? profileEffectById(String? id) => profileEffects.where((e) => e.id == id).firstOrNull;

/// [effect] played over the box it's put in, in [colors]: once when it
/// appears, again whenever the pointer comes onto it (or [play] turns true),
/// fading in and out each time. It stays away for those who've asked for
/// less motion. It never takes a tap.
class ProfileEffectLayer extends StatefulWidget {
  const ProfileEffectLayer({
    super.key,
    required this.effect,
    required this.colors,
    this.play = false,
    this.playOnShow = true,
    this.still = false,
  });

  /// How long one play lasts.
  static const length = Duration(milliseconds: 5200);

  /// An effect id; unknown ones draw nothing.
  final String? effect;
  final List<Color> colors;

  /// Plays once each time this turns true.
  final bool play;

  /// Plays as it appears; otherwise only on [play] or the pointer.
  final bool playOnShow;

  /// Shows a still moment of it between plays, as a sample to pick from.
  final bool still;

  @override
  State<ProfileEffectLayer> createState() => _ProfileEffectLayerState();
}

class _ProfileEffectLayerState extends State<ProfileEffectLayer> with CalmTickerProviderStateMixin {
  late final _time = AnimationController(vsync: this, duration: ProfileEffectLayer.length);
  bool _shown = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_shown) {
      _shown = true;
      if (widget.playOnShow) _play();
    }
  }

  @override
  void didUpdateWidget(ProfileEffectLayer old) {
    super.didUpdateWidget(old);
    // A new pick shows itself off.
    if (old.effect != widget.effect || (widget.play && !old.play)) _play(again: true);
  }

  void _play({bool again = false}) {
    if (profileEffectById(widget.effect) == null || MediaQuery.maybeDisableAnimationsOf(context) == true) return;
    if (_time.isAnimating && !again) return;
    _time.forward(from: 0);
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final effect = profileEffectById(widget.effect);
    if (effect == null) return const SizedBox.shrink();
    return MouseRegion(
      opaque: false,
      hitTestBehavior: HitTestBehavior.translucent,
      onEnter: (_) => _play(),
      child: IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: ProfileEffectPainter(effect.id, time: _time, colors: widget.colors, still: widget.still),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

/// Draws [effect] at the point [time] has reached in one play (0 to 1).
class ProfileEffectPainter extends CustomPainter {
  ProfileEffectPainter(this.effect, {required this.time, required this.colors, this.still = false})
    : super(repaint: time);

  final String effect;
  final Animation<double> time;
  final List<Color> colors;

  /// Draws a moment part way through while it isn't playing.
  final bool still;

  static final _scatters = <String, List<_Bit>>{};

  /// The same scatter every play, so an effect looks like itself.
  static List<_Bit> _bits(String effect, int count) => _scatters[effect] ??= _scatter(effect, count);

  static List<_Bit> _scatter(String effect, int count) {
    final random = math.Random(effect.codeUnits.fold<int>(7, (h, c) => (h * 31 + c) & 0x7FFFFFFF));
    return [
      for (var i = 0; i < count; i++)
        _Bit(
          x: random.nextDouble(),
          y: random.nextDouble(),
          speed: 0.6 + random.nextDouble() * 0.8,
          size: random.nextDouble(),
          phase: random.nextDouble(),
          color: i % 3,
        ),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    var t = time.value;
    final resting = t <= 0 || t >= 1;
    if ((resting && !still) || colors.isEmpty) return;
    if (resting) t = 0.45;
    // Fades in over the first tenth and out over the last fifth.
    final fade = resting ? 1.0 : math.min(1.0, math.min(t / 0.1, (1 - t) / 0.2));
    final seconds = t * ProfileEffectLayer.length.inMilliseconds / 1000;
    Color colorOf(_Bit b, double alpha) => colors[b.color % colors.length].withValues(alpha: alpha * fade);
    final paint = Paint()..isAntiAlias = true;
    final (w, h) = (size.width, size.height);

    switch (effect) {
      case 'snowfall':
        for (final b in _bits(effect, 46)) {
          final y = ((b.y + seconds * 0.07 * b.speed) % 1.1) - 0.05;
          final x = b.x + math.sin((seconds * 0.8 + b.phase * 6) * b.speed) * 0.025;
          paint.color = Color.lerp(Colors.white, colorOf(b, 1), 0.25)!.withValues(alpha: (0.5 + b.size * 0.4) * fade);
          canvas.drawCircle(Offset(x * w, y * h), 1.2 + b.size * 2.2, paint);
        }
      case 'embers':
        for (final b in _bits(effect, 34)) {
          final rise = (b.y + seconds * 0.12 * b.speed) % 1;
          final y = 1.05 - rise * 1.1;
          final x = b.x + math.sin(seconds * 1.6 * b.speed + b.phase * 6) * 0.02;
          // They glow brighter and dimmer, and burn out near the top.
          final flicker = 0.55 + 0.45 * math.sin(seconds * 9 * b.speed + b.phase * 20);
          final alpha = flicker * (1 - rise * 0.55);
          paint
            ..color = colorOf(b, alpha * 0.7)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
          canvas.drawCircle(Offset(x * w, y * h), 4 + b.size * 3, paint);
          paint
            ..maskFilter = null
            ..color = Color.lerp(colorOf(b, alpha), Colors.white.withValues(alpha: alpha * fade), 0.4)!;
          canvas.drawCircle(Offset(x * w, y * h), 1.6 + b.size * 1.6, paint);
        }
      case 'hearts':
        for (final b in _bits(effect, 16)) {
          final rise = (b.y + seconds * 0.09 * b.speed) % 1;
          final y = 1.08 - rise * 1.15;
          final x = b.x + math.sin(seconds * 1.2 + b.phase * 6) * 0.03;
          final s = 6 + b.size * 7;
          paint.color = colorOf(b, 0.75 * math.sin(rise * math.pi));
          _heart(canvas, Offset(x * w, y * h), s, paint);
        }
      case 'confetti':
        for (final b in _bits(effect, 40)) {
          final y = ((b.y + seconds * 0.16 * b.speed) % 1.15) - 0.08;
          final x = b.x + math.sin(seconds * 2 * b.speed + b.phase * 6) * 0.03;
          final spin = seconds * 5 * b.speed + b.phase * 6;
          canvas
            ..save()
            ..translate(x * w, y * h)
            ..rotate(spin);
          paint.color = colorOf(b, 0.9);
          // Turning over: narrow, then wide.
          final across = (3 + b.size * 3) * math.cos(spin * 1.3).abs().clamp(0.15, 1.0);
          canvas
            ..drawRect(Rect.fromCenter(center: Offset.zero, width: across, height: 7 + b.size * 4), paint)
            ..restore();
        }
      case 'starlight':
        for (final b in _bits(effect, 26)) {
          final twinkle = math.sin(seconds * (1.5 + b.speed * 2) + b.phase * 12);
          if (twinkle <= 0) continue;
          paint.color = Color.lerp(colorOf(b, twinkle), Colors.white.withValues(alpha: twinkle * fade), 0.5)!;
          _star(canvas, Offset(b.x * w, b.y * h), (3 + b.size * 5) * (0.6 + twinkle * 0.4), paint);
        }
      case 'petals':
        for (final b in _bits(effect, 22)) {
          final travel = (b.y + seconds * 0.08 * b.speed) % 1.2;
          final y = travel - 0.1;
          final x = (b.x + travel * 0.35 + math.sin(seconds * 1.4 + b.phase * 6) * 0.03) % 1.1 - 0.05;
          canvas
            ..save()
            ..translate(x * w, y * h)
            ..rotate(seconds * 1.5 * b.speed + b.phase * 6);
          paint.color = colorOf(b, 0.8);
          final s = 5 + b.size * 4;
          canvas
            ..drawOval(Rect.fromCenter(center: Offset.zero, width: s * 1.6, height: s), paint)
            ..restore();
        }
      case 'fireflies':
        for (final b in _bits(effect, 18)) {
          final wander = seconds * 0.35 * b.speed + b.phase * 10;
          final x = b.x + math.sin(wander) * 0.06 + math.sin(wander * 2.3) * 0.02;
          final y = b.y + math.cos(wander * 0.8) * 0.05;
          final glow = (0.6 + 0.4 * math.sin(seconds * 2.2 * b.speed + b.phase * 9)).clamp(0.0, 1.0);
          final at = Offset(x * w, y * h);
          paint
            ..color = colorOf(b, glow * 0.85)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
          canvas.drawCircle(at, 6 + b.size * 3, paint);
          paint
            ..maskFilter = null
            ..color = Colors.white.withValues(alpha: glow * 0.9 * fade);
          canvas.drawCircle(at, 2, paint);
        }
    }
  }

  static void _heart(Canvas canvas, Offset at, double s, Paint paint) {
    final path = Path()
      ..moveTo(at.dx, at.dy + s * 0.35)
      ..cubicTo(at.dx - s * 1.1, at.dy - s * 0.3, at.dx - s * 0.45, at.dy - s * 1.05, at.dx, at.dy - s * 0.45)
      ..cubicTo(at.dx + s * 0.45, at.dy - s * 1.05, at.dx + s * 1.1, at.dy - s * 0.3, at.dx, at.dy + s * 0.35)
      ..close();
    canvas.drawPath(path, paint);
  }

  /// A four-pointed sparkle.
  static void _star(Canvas canvas, Offset at, double r, Paint paint) {
    final waist = r * 0.28;
    final path = Path()
      ..moveTo(at.dx, at.dy - r)
      ..quadraticBezierTo(at.dx + waist * 0.4, at.dy - waist * 0.4, at.dx + r, at.dy)
      ..quadraticBezierTo(at.dx + waist * 0.4, at.dy + waist * 0.4, at.dx, at.dy + r)
      ..quadraticBezierTo(at.dx - waist * 0.4, at.dy + waist * 0.4, at.dx - r, at.dy)
      ..quadraticBezierTo(at.dx - waist * 0.4, at.dy - waist * 0.4, at.dx, at.dy - r)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(ProfileEffectPainter old) =>
      old.effect != effect || old.time != time || old.still != still || !_sameColors(old.colors, colors);

  static bool _sameColors(List<Color> a, List<Color> b) =>
      a.length == b.length && [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((same) => same);
}

/// Where one particle starts and how it moves, each from 0 to 1.
class _Bit {
  const _Bit({
    required this.x,
    required this.y,
    required this.speed,
    required this.size,
    required this.phase,
    required this.color,
  });

  final double x;
  final double y;
  final double speed;
  final double size;
  final double phase;
  final int color;
}
