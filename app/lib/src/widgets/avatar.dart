import 'package:material_ui/material_ui.dart';

import '../media.dart';
import '../theme.dart';
import 'server_rail.dart' show initials;

/// Name colours tuned to read on both the dark and light chat surfaces.
const _userPalette = [
  Color(0xFFE8915B),
  Color(0xFFE0C04C),
  Color(0xFF6DCB7E),
  Color(0xFF4EC2C4),
  Color(0xFF5FA8F0),
  Color(0xFF9B87F5),
  Color(0xFFE07BC6),
  Color(0xFFEF6F6F),
];

/// A stable colour per user, so people are recognisable at a glance until
/// role colours take over.
Color userColor(String userId) {
  var hash = 0;
  for (final unit in userId.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return _userPalette[hash % _userPalette.length];
}

final _hexColor = RegExp(r'^#[0-9a-fA-F]{6}$');

/// Parses a role's `#rrggbb` colour.
Color? parseHexColor(String? hex) {
  if (hex == null || !_hexColor.hasMatch(hex)) return null;
  return Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));
}

/// The name to show for a user: display name, else the localpart of their ID.
String displayName(String userId, String? name) {
  if (name != null && name.trim().isNotEmpty) return name;
  final colon = userId.indexOf(':');
  return colon > 1 ? userId.substring(1, colon) : userId;
}

/// A round user avatar: their picture, or initials on their colour.
class Avatar extends StatelessWidget {
  const Avatar({
    super.key,
    required this.userId,
    required this.name,
    this.mxc,
    this.size = 40,
    this.presence,
    this.presenceHollow = false,
    this.presencePaused = false,
    this.shape,
  });

  final String userId;
  final String name;
  final String? mxc;
  final double size;

  /// Draws a status dot in this colour at the bottom right, cut out of the
  /// picture so whatever is behind shows around it.
  final Color? presence;

  /// The dot is a ring, Discord's sign for offline.
  final bool presenceHollow;

  /// The dot carries a pause sign: our own notifications are paused.
  final bool presencePaused;

  /// Overrides the person-picture shape, as server icons do.
  final ShapeBorder? shape;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      alignment: Alignment.center,
      color: userColor(userId),
      child: Text(
        initials(name).characters.take(2).toString(),
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.38),
      ),
    );
    final image = MxcImage(mxc: mxc, size: size, placeholder: fallback);
    final presence = this.presence;
    final shape = this.shape ?? context.shapes.avatar(size);
    if (presence == null) {
      return SizedBox.square(
        dimension: size,
        child: ShapeClip(shape: shape, child: image),
      );
    }
    final (:centre, :dot, :inner) = presenceDot(size);
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ClipPath(
            clipper: _CutOut(shape, centre, dot / 2),
            child: SizedBox.square(dimension: size, child: image),
          ),
          PresenceDot(size: size, color: presence, hollow: presenceHollow, paused: presencePaused),
        ],
      ),
    );
  }
}

/// Where an avatar of [size] has its status dot: the bite's centre and
/// width, and the dot's own width inside it.
({Offset centre, double dot, double inner}) presenceDot(double size) {
  // About Discord's: big enough to tell at a glance on a member list's
  // avatars, with a thin gap around it.
  final dot = size * 0.42;
  final gap = dot * 0.14;
  return (centre: Offset(size - dot / 2 + dot * 0.12, size - dot / 2 + dot * 0.12), dot: dot, inner: dot - gap * 2);
}

/// The status dot of an avatar of [size], placed in a stack the avatar's
/// size; [hollow] for offline.
class PresenceDot extends StatelessWidget {
  const PresenceDot({super.key, required this.size, required this.color, this.hollow = false, this.paused = false});

  final double size;
  final Color color;
  final bool hollow;

  /// Two bars cut into it: notifications paused.
  final bool paused;

  @override
  Widget build(BuildContext context) {
    final (:centre, dot: _, :inner) = presenceDot(size);
    return Positioned(
      left: centre.dx - inner / 2,
      top: centre.dy - inner / 2,
      child: Container(
        width: inner,
        height: inner,
        decoration: BoxDecoration(
          color: hollow ? null : color,
          shape: BoxShape.circle,
          border: hollow ? Border.all(color: color, width: inner * 0.28) : null,
        ),
        child: paused ? CustomPaint(painter: _PauseBars(context.colors.panel)) : null,
      ),
    );
  }
}

/// A pause sign's two bars, in the colour around the dot, so they read as
/// cut out of it.
class _PauseBars extends CustomPainter {
  const _PauseBars(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final paint = Paint()..color = color;
    final bar = Size(w * 0.16, w * 0.46);
    for (final x in [w * 0.32, w * 0.52]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Offset(x, (w - bar.height) / 2) & bar, Radius.circular(bar.width / 2)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_PauseBars old) => old.color != color;
}

/// Everything but the status dot's bite, for an avatar decoration to be
/// painted around: it reaches past the avatar, so the area kept does too.
class PresenceBite extends CustomClipper<Path> {
  const PresenceBite(this.size);

  final double size;

  @override
  Path getClip(Size _) {
    final (:centre, :dot, inner: _) = presenceDot(size);
    return Path.combine(
      PathOperation.difference,
      Path()..addRect((Offset.zero & Size.square(size)).inflate(size)),
      Path()..addOval(Rect.fromCircle(center: centre, radius: dot / 2)),
    );
  }

  @override
  bool shouldReclip(PresenceBite old) => old.size != size;
}

/// The picture's shape with a round bite taken out for the status dot.
class _CutOut extends CustomClipper<Path> {
  const _CutOut(this.shape, this.centre, this.radius);

  final ShapeBorder shape;
  final Offset centre;
  final double radius;

  @override
  Path getClip(Size size) => Path.combine(
    PathOperation.difference,
    shape.getOuterPath(Offset.zero & size),
    Path()..addOval(Rect.fromCircle(center: centre, radius: radius)),
  );

  @override
  bool shouldReclip(_CutOut old) => old.shape != shape || old.centre != centre || old.radius != radius;
}
