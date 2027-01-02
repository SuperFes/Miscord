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
            maxScale: 8,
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
                  child: Image(image: widget.image, semanticLabel: widget.semanticLabel),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
