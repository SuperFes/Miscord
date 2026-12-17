import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// The shape a picture is shown in, which its crop keeps to.
@immutable
class PictureFrame {
  const PictureFrame({this.aspect, this.round = false, this.maxSide = 2048, required this.label});

  /// Width over height; null for any.
  final double? aspect;

  /// Shown in a circle (avatars): cropped square, with the circle drawn
  /// over it while editing.
  final bool round;

  /// The longest side it's saved at.
  final int maxSide;

  /// What it's for, as the editor's title says.
  final String label;

  static const avatar = PictureFrame(aspect: 1, round: true, maxSide: 1024, label: 'avatar');
  static const profileBanner = PictureFrame(aspect: 5 / 2, maxSide: 2048, label: 'banner');
  static const icon = PictureFrame(aspect: 1, maxSide: 1024, label: 'icon');
  static const serverBanner = PictureFrame(aspect: 16 / 9, maxSide: 2048, label: 'banner');
  static final splash = PictureFrame(aspect: 16 / 9, maxSide: 2560, label: 'invite picture');
  static const emoji = PictureFrame(aspect: 1, maxSide: 512, label: 'emoji');
  static const sticker = PictureFrame(maxSide: 1024, label: 'sticker');
  static const message = PictureFrame(maxSide: 4096, label: 'picture');
  static const background = PictureFrame(maxSide: 2560, label: 'background');
}

/// How a picture's colours are changed; all zero leaves it as it was.
@immutable
class Tone {
  const Tone({
    this.brightness = 0,
    this.contrast = 0,
    this.saturation = 0,
    this.blur = 0,
    this.vignette = 0,
    this.tint = 0,
    this.dim = 0,
  });

  /// -1 (darker) to 1 (lighter).
  final double brightness;

  /// -1 (flatter) to 1 (punchier).
  final double contrast;

  /// -1 (grey) to 1 (vivid).
  final double saturation;

  /// 0 to 1: up to a blur a tenth of the picture's shorter side.
  final double blur;

  /// 0 to 1: how dark the corners go.
  final double vignette;

  /// 0 to 1: how much of the theme's accent colour is laid over it.
  final double tint;

  /// 0 to 1: how far it's faded toward the theme's background, so text
  /// on it reads; dark in dark mode, light in light mode.
  final double dim;

  static const none = Tone();

  bool get isNone => this == none;

  Tone copyWith({
    double? brightness,
    double? contrast,
    double? saturation,
    double? blur,
    double? vignette,
    double? tint,
    double? dim,
  }) => Tone(
    brightness: brightness ?? this.brightness,
    contrast: contrast ?? this.contrast,
    saturation: saturation ?? this.saturation,
    blur: blur ?? this.blur,
    vignette: vignette ?? this.vignette,
    tint: tint ?? this.tint,
    dim: dim ?? this.dim,
  );

  Map<String, double> toJson() => {
    if (brightness != 0) 'brightness': brightness,
    if (contrast != 0) 'contrast': contrast,
    if (saturation != 0) 'saturation': saturation,
    if (blur != 0) 'blur': blur,
    if (vignette != 0) 'vignette': vignette,
    if (tint != 0) 'tint': tint,
    if (dim != 0) 'dim': dim,
  };

  /// From [toJson], each value kept to its range; what isn't a number is
  /// left at zero.
  factory Tone.fromJson(Object? json) {
    if (json is! Map) return none;
    double at(String key, double low) {
      final v = json[key];
      return v is num && v.isFinite ? v.toDouble().clamp(low, 1) : 0;
    }

    return Tone(
      brightness: at('brightness', -1),
      contrast: at('contrast', -1),
      saturation: at('saturation', -1),
      blur: at('blur', 0),
      vignette: at('vignette', 0),
      tint: at('tint', 0),
      dim: at('dim', 0),
    );
  }

  /// The colour matrix for brightness, contrast and saturation; null when
  /// they're all zero.
  List<double>? get matrix {
    if (brightness == 0 && contrast == 0 && saturation == 0) return null;
    // Saturation about Rec. 709's luma.
    final s = 1 + saturation;
    const lr = 0.2126, lg = 0.7152, lb = 0.0722;
    final sat = <double>[
      lr * (1 - s) + s, lg * (1 - s), lb * (1 - s), //
      lr * (1 - s), lg * (1 - s) + s, lb * (1 - s),
      lr * (1 - s), lg * (1 - s), lb * (1 - s) + s,
    ];
    // Contrast about mid grey, then brightness as an offset.
    final c = contrast >= 0 ? 1 + contrast * 1.5 : 1 + contrast * 0.8;
    final offset = 128 * (1 - c) + brightness * 96;
    return [
      sat[0] * c, sat[1] * c, sat[2] * c, 0, offset, //
      sat[3] * c, sat[4] * c, sat[5] * c, 0, offset,
      sat[6] * c, sat[7] * c, sat[8] * c, 0, offset,
      0, 0, 0, 1, 0,
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is Tone &&
      other.brightness == brightness &&
      other.contrast == contrast &&
      other.saturation == saturation &&
      other.blur == blur &&
      other.vignette == vignette &&
      other.tint == tint &&
      other.dim == dim;

  @override
  int get hashCode => Object.hash(brightness, contrast, saturation, blur, vignette, tint, dim);
}

/// A line drawn on a picture: points, colour and width, all in the turned
/// picture's own terms (0 to 1 across each side; width as a share of the
/// shorter side), so it stays put as the crop changes.
@immutable
class Stroke {
  const Stroke({required this.points, required this.color, required this.width});

  final List<Offset> points;
  final Color color;
  final double width;
}

/// A part of the picture hidden: blurred past reading, or blacked out. In
/// the turned picture's terms, as [Stroke]s are.
@immutable
class Hidden {
  const Hidden(this.rect, {this.black = false});

  final Rect rect;
  final bool black;
}

/// Everything done to a picture, applied in order: turned, flipped,
/// cropped, toned, drawn on and parts hidden. The original's untouched.
@immutable
class PictureEdit {
  const PictureEdit({
    this.quarterTurns = 0,
    this.flipped = false,
    this.crop = const Rect.fromLTWH(0, 0, 1, 1),
    this.tone = Tone.none,
    this.strokes = const [],
    this.hidden = const [],
  });

  /// Clockwise, 0 to 3.
  final int quarterTurns;

  /// Mirrored left to right, after turning.
  final bool flipped;

  /// What's kept, in the turned picture's terms (0 to 1 each way).
  final Rect crop;
  final Tone tone;
  final List<Stroke> strokes;
  final List<Hidden> hidden;

  bool get isNone =>
      quarterTurns == 0 &&
      !flipped &&
      crop == const Rect.fromLTWH(0, 0, 1, 1) &&
      tone.isNone &&
      strokes.isEmpty &&
      hidden.isEmpty;

  PictureEdit copyWith({
    int? quarterTurns,
    bool? flipped,
    Rect? crop,
    Tone? tone,
    List<Stroke>? strokes,
    List<Hidden>? hidden,
  }) => PictureEdit(
    quarterTurns: quarterTurns ?? this.quarterTurns,
    flipped: flipped ?? this.flipped,
    crop: crop ?? this.crop,
    tone: tone ?? this.tone,
    strokes: strokes ?? this.strokes,
    hidden: hidden ?? this.hidden,
  );

  /// The picture's size once turned.
  static Size turned(Size original, int quarterTurns) =>
      quarterTurns.isOdd ? Size(original.height, original.width) : original;

  /// The largest crop of [aspect] (the turned picture being [size]),
  /// centred; the whole picture for any aspect.
  static Rect fitted(Size size, double? aspect) {
    if (aspect == null) return const Rect.fromLTWH(0, 0, 1, 1);
    final picture = size.width / size.height;
    if (picture > aspect) {
      final w = aspect / picture;
      return Rect.fromLTWH((1 - w) / 2, 0, w, 1);
    }
    final h = picture / aspect;
    return Rect.fromLTWH(0, (1 - h) / 2, 1, h);
  }

  /// Turned a quarter more [by] (clockwise when positive), the crop and
  /// what's drawn or hidden turning with it.
  PictureEdit turn(int by) {
    var edit = this;
    for (var i = 0; i < by % 4; i++) {
      edit = edit._turnClockwise();
    }
    return edit;
  }

  PictureEdit _turnClockwise() {
    // A point (x, y) of the turned picture goes to (1 - y, x).
    Offset point(Offset p) => Offset(1 - p.dy, p.dx);
    Rect rect(Rect r) => Rect.fromPoints(point(r.topLeft), point(r.bottomRight));
    return PictureEdit(
      // Mirrored last, so a mirrored picture turning right is its
      // original turning left.
      quarterTurns: (quarterTurns + (flipped ? 3 : 1)) % 4,
      flipped: flipped,
      crop: rect(crop),
      tone: tone,
      strokes: [for (final s in strokes) Stroke(points: s.points.map(point).toList(), color: s.color, width: s.width)],
      hidden: [for (final h in hidden) Hidden(rect(h.rect), black: h.black)],
    );
  }

  /// Mirrored left to right, as is everything on it.
  PictureEdit flip() {
    Offset point(Offset p) => Offset(1 - p.dx, p.dy);
    Rect rect(Rect r) => Rect.fromPoints(point(r.topLeft), point(r.bottomRight));
    return PictureEdit(
      quarterTurns: quarterTurns,
      flipped: !flipped,
      crop: rect(crop),
      tone: tone,
      strokes: [for (final s in strokes) Stroke(points: s.points.map(point).toList(), color: s.color, width: s.width)],
      hidden: [for (final h in hidden) Hidden(rect(h.rect), black: h.black)],
    );
  }

  /// The size it's saved at: the crop's own pixels, no bigger than
  /// [maxSide] on its longer side.
  Size outputSize(Size original, int maxSide) {
    final t = turned(original, quarterTurns);
    var w = crop.width * t.width, h = crop.height * t.height;
    final longer = math.max(w, h);
    if (longer > maxSide) {
      w = w * maxSide / longer;
      h = h * maxSide / longer;
    }
    return Size(math.max(1, w.roundToDouble()), math.max(1, h.roundToDouble()));
  }
}

/// Toning as a channel background's shown: dimmed toward the theme's
/// background at least enough for text on it to read, its own dim on top.
Tone readableBackground(Tone tone) => tone.copyWith(dim: 0.7 + tone.dim * 0.3);

/// The colours toning takes from the theme: the accent a tint is, and the
/// background a dim fades toward.
@immutable
class ToneColors {
  const ToneColors({required this.accent, required this.background});

  final Color accent;
  final Color background;
}

/// How dark a vignette is going out from the middle: (how far, how dark).
/// Eased in and out (smoothstep) rather than a straight ramp, which, starting
/// all at once, shows as a ring where it starts.
final _vignette = [
  for (var i = 0; i <= 12; i++)
    (
      0.3 + 0.7 * i / 12,
      () {
        final t = i / 12;
        return t * t * (3 - 2 * t);
      }(),
    ),
];

/// Draws [image] as [edit] makes it, filling [out]. The editor's view and
/// what's saved are both drawn by this, so they're the same; so are
/// channel backgrounds, toned as they're shown.
void paintEdited(Canvas canvas, ui.Image image, PictureEdit edit, Size out, {ToneColors? colors}) {
  final original = Size(image.width.toDouble(), image.height.toDouble());
  final turned = PictureEdit.turned(original, edit.quarterTurns);
  final crop = edit.crop;
  // From the turned picture's own pixels to the output.
  final scaleX = out.width / (crop.width * turned.width);
  final scaleY = out.height / (crop.height * turned.height);

  canvas.save();
  canvas.clipRect(Offset.zero & out);
  canvas.scale(scaleX, scaleY);
  canvas.translate(-crop.left * turned.width, -crop.top * turned.height);

  void drawPicture(Paint paint) {
    canvas.save();
    // Mirrored after turning: about the turned picture's middle.
    if (edit.flipped) {
      canvas.translate(turned.width, 0);
      canvas.scale(-1, 1);
    }
    canvas.translate(turned.width / 2, turned.height / 2);
    canvas.rotate(edit.quarterTurns * math.pi / 2);
    canvas.translate(-original.width / 2, -original.height / 2);
    canvas.drawImage(image, Offset.zero, paint);
    canvas.restore();
  }

  final tone = edit.tone;
  final paint = Paint()..filterQuality = FilterQuality.high;
  if (tone.matrix case final matrix?) paint.colorFilter = ColorFilter.matrix(matrix);
  if (tone.blur > 0) {
    final sigma = tone.blur * math.min(turned.width, turned.height) / 30;
    paint.imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.clamp);
  }
  drawPicture(paint);

  // Parts hidden: blurred past reading (from the picture as toned), or
  // blacked out.
  final shorter = math.min(turned.width, turned.height);
  for (final h in edit.hidden) {
    final rect = Rect.fromLTRB(
      h.rect.left * turned.width,
      h.rect.top * turned.height,
      h.rect.right * turned.width,
      h.rect.bottom * turned.height,
    );
    if (h.black) {
      canvas.drawRect(rect, Paint()..color = Colors.black);
      continue;
    }
    canvas.save();
    canvas.clipRect(rect);
    final sigma = math.max(12.0, shorter / 25);
    final hide = Paint()
      ..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: TileMode.clamp)
      ..colorFilter = paint.colorFilter;
    drawPicture(hide);
    canvas.restore();
  }

  for (final s in edit.strokes) {
    if (s.points.isEmpty) continue;
    final pen = Paint()
      ..color = s.color
      ..strokeWidth = s.width * shorter
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final points = [for (final p in s.points) Offset(p.dx * turned.width, p.dy * turned.height)];
    if (points.length == 1) {
      canvas.drawCircle(points.single, pen.strokeWidth / 2, pen..style = PaintingStyle.fill);
      continue;
    }
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, pen);
  }
  canvas.restore();

  // Over the whole output: tint, vignette, then dim.
  final whole = Offset.zero & out;
  if (tone.tint > 0 && colors != null) {
    canvas.drawRect(
      whole,
      Paint()
        ..color = colors.accent.withValues(alpha: tone.tint * 0.6)
        ..blendMode = BlendMode.color,
    );
  }
  if (tone.vignette > 0) {
    canvas.drawRect(
      whole,
      Paint()
        ..shader = ui.Gradient.radial(
          whole.center,
          whole.shortestSide / 2 + whole.longestSide / 4,
          [for (final (_, dark) in _vignette) Colors.black.withValues(alpha: tone.vignette * 0.85 * dark)],
          [for (final (at, _) in _vignette) at],
        ),
    );
  }
  if (tone.dim > 0) {
    final toward = colors?.background ?? Colors.black;
    canvas.drawRect(whole, Paint()..color = toward.withValues(alpha: tone.dim * 0.9));
  }
}

/// [image] as [edit] makes it, at the size it's saved for [frame].
Future<ui.Image> renderEdited(ui.Image image, PictureEdit edit, PictureFrame frame, {ToneColors? colors}) async {
  final size = edit.outputSize(Size(image.width.toDouble(), image.height.toDouble()), frame.maxSide);
  final recorder = ui.PictureRecorder();
  paintEdited(Canvas(recorder), image, edit, size, colors: colors);
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(size.width.toInt(), size.height.toInt());
  } finally {
    picture.dispose();
  }
}
