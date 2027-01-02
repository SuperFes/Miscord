import 'package:material_ui/material_ui.dart';

/// A picture shown full size, to be zoomed and moved about: pinched or
/// scrolled in, double-tapped in where it's tapped and out again, dragged
/// about once zoomed in. Not zoomed, a drag up or down lets it go
/// ([onDismiss]), and a drag sideways is left to what holds it (the next
/// picture). [onZoomed] hears when it's zoomed in and back to fitting.
class ZoomableImage extends StatefulWidget {
  const ZoomableImage({
    super.key,
    required this.image,
    this.semanticLabel,
    this.controller,
    this.onZoomed,
    this.onTap,
    this.onDismiss,
    this.padding = EdgeInsets.zero,
    this.quarterTurns = 0,
  });

  final ImageProvider image;
  final String? semanticLabel;

  /// Its zoom, if what holds it keeps it (to put it back when it's left).
  final TransformationController? controller;
  final ValueChanged<bool>? onZoomed;

  /// A tap on the picture itself (one beside it isn't taken).
  final VoidCallback? onTap;

  /// Dragged up or down far or fast enough, not zoomed in.
  final VoidCallback? onDismiss;
  final EdgeInsets padding;

  /// Turned this many quarters clockwise.
  final int quarterTurns;

  /// How far it can be zoomed in.
  static const maxScale = 8.0;

  /// How far a double tap zooms in.
  static const doubleTapScale = 2.5;

  @override
  State<ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<ZoomableImage> with SingleTickerProviderStateMixin {
  TransformationController? _own;
  TransformationController get _zoom => widget.controller ?? (_own ??= TransformationController());

  late final _animation = AnimationController(vsync: this, duration: const Duration(milliseconds: 220));
  Animation<Matrix4>? _to;
  Offset _tappedAt = Offset.zero;
  bool _zoomed = false;

  /// How far it's been dragged to be let go, while it is.
  double _pulled = 0;

  @override
  void initState() {
    super.initState();
    _zoom.addListener(_changed);
    _animation.addListener(() {
      if (_to != null) _zoom.value = _to!.value;
    });
  }

  @override
  void didUpdateWidget(ZoomableImage old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      (old.controller ?? _own)?.removeListener(_changed);
      _zoom.addListener(_changed);
      _changed();
    }
  }

  @override
  void dispose() {
    _zoom.removeListener(_changed);
    _own?.dispose();
    _animation.dispose();
    super.dispose();
  }

  void _changed() {
    final zoomed = _zoom.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed == _zoomed) return;
    setState(() => _zoomed = zoomed);
    widget.onZoomed?.call(zoomed);
  }

  void _animateTo(Matrix4 to) {
    _to = Matrix4Tween(begin: _zoom.value, end: to).animate(CurvedAnimation(parent: _animation, curve: Curves.easeOut));
    _animation.forward(from: 0);
  }

  /// Zoomed in, back to fitting; fitting, in on where it was tapped.
  void _doubleTapped() {
    if (_zoomed) {
      _animateTo(Matrix4.identity());
      return;
    }
    const s = ZoomableImage.doubleTapScale;
    final at = _tappedAt;
    _animateTo(
      Matrix4.identity()
        ..translateByDouble(-at.dx * (s - 1), -at.dy * (s - 1), 0, 1)
        ..scaleByDouble(s, s, 1, 1),
    );
  }

  void _pulling(DragUpdateDetails d) => setState(() => _pulled += d.delta.dy);

  void _letGo(DragEndDetails d) {
    final far = _pulled.abs() > 120 || (d.primaryVelocity ?? 0).abs() > 800;
    if (far && widget.onDismiss != null) {
      widget.onDismiss!();
      return;
    }
    setState(() => _pulled = 0);
  }

  @override
  Widget build(BuildContext context) {
    final dismissable = widget.onDismiss != null && !_zoomed;
    final faded = (1 - _pulled.abs() / 400).clamp(0.3, 1.0);
    return GestureDetector(
      // Only not zoomed in: zoomed, a drag moves the picture about.
      onVerticalDragUpdate: dismissable ? _pulling : null,
      onVerticalDragEnd: dismissable ? _letGo : null,
      onVerticalDragCancel: dismissable ? () => setState(() => _pulled = 0) : null,
      child: Transform.translate(
        offset: Offset(0, _pulled),
        child: Opacity(
          opacity: faded,
          child: InteractiveViewer(
            transformationController: _zoom,
            maxScale: ZoomableImage.maxScale,
            // Fitting, a drag is the holder's (the next picture, letting go).
            panEnabled: _zoomed,
            child: Padding(
              padding: widget.padding,
              child: GestureDetector(
                // Only on the picture: a tap beside it goes on to the holder.
                behavior: HitTestBehavior.deferToChild,
                onTap: widget.onTap ?? () {},
                onDoubleTapDown: (d) => _tappedAt = d.localPosition + widget.padding.topLeft,
                onDoubleTap: _doubleTapped,
                child: Center(
                  child: RotatedBox(
                    quarterTurns: widget.quarterTurns,
                    child: Image(image: widget.image, semanticLabel: widget.semanticLabel),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// [zoom] zoomed in or out by [factor] about the middle of [viewport] (a
/// key's + or −), kept within what fits: never smaller than fitting, never
/// past [ZoomableImage.maxScale], never leaving a gap at an edge.
void zoomAbout(TransformationController zoom, double factor, Size viewport) {
  final now = zoom.value.getMaxScaleOnAxis();
  final scale = (now * factor).clamp(1.0, ZoomableImage.maxScale);
  if (scale <= 1.001) {
    zoom.value = Matrix4.identity();
    return;
  }
  final f = scale / now;
  final middle = viewport.center(Offset.zero);
  final moved = Matrix4.identity()
    ..translateByDouble(middle.dx, middle.dy, 0, 1)
    ..scaleByDouble(f, f, 1, 1)
    ..translateByDouble(-middle.dx, -middle.dy, 0, 1);
  final next = moved * zoom.value as Matrix4;
  // No gap at an edge: the picture's left and top stay at or past the
  // viewport's, its right and bottom at or past the far side.
  final x = next.storage[12].clamp(viewport.width * (1 - scale), 0.0);
  final y = next.storage[13].clamp(viewport.height * (1 - scale), 0.0);
  next.storage[12] = x;
  next.storage[13] = y;
  zoom.value = next;
}
