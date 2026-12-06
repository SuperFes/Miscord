import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Swipe [child] left to dismiss it. Unlike [Dismissible], a swipe right
/// isn't claimed at all, so it can go to whatever is underneath (on phones,
/// sliding back to the channel list).
class SwipeToDismiss extends StatefulWidget {
  const SwipeToDismiss({super.key, required this.child, required this.background, required this.onDismissed});

  final Widget child;

  /// Shown behind [child] as it moves away.
  final Widget background;
  final VoidCallback onDismissed;

  @override
  State<SwipeToDismiss> createState() => _SwipeToDismissState();
}

class _SwipeToDismissState extends State<SwipeToDismiss> with SingleTickerProviderStateMixin {
  /// How far [SwipeToDismiss.child] has moved left, as a share of its width.
  late final _moved = AnimationController(vsync: this, duration: const Duration(milliseconds: 200));
  double _width = 1;

  @override
  void dispose() {
    _moved.dispose();
    super.dispose();
  }

  void _update(DragUpdateDetails d) => _moved.value -= (d.primaryDelta ?? 0) / _width;

  Future<void> _end(DragEndDetails d) async {
    final velocity = d.primaryVelocity ?? 0;
    if (velocity < -700 || _moved.value > 0.4) {
      await _moved.animateTo(1, curve: Curves.easeOut);
      if (mounted) widget.onDismissed();
    } else {
      _moved.animateBack(0, curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _width = constraints.maxWidth;
        return RawGestureDetector(
          gestures: {
            _LeftwardDrag: GestureRecognizerFactoryWithHandlers<_LeftwardDrag>(
              _LeftwardDrag.new,
              (r) => r
                // The device's touch slop, as the panes around use, or
                // they take the swipe first.
                ..gestureSettings = MediaQuery.maybeGestureSettingsOf(context)
                ..onUpdate = _update
                ..onEnd = _end,
            ),
          },
          child: AnimatedBuilder(
            animation: _moved,
            builder: (context, child) => Stack(
              children: [
                if (_moved.value > 0) Positioned.fill(child: widget.background),
                Transform.translate(offset: Offset(-_moved.value * _width, 0), child: child),
              ],
            ),
            child: widget.child,
          ),
        );
      },
    );
  }
}

/// A horizontal drag that only wins the gesture arena moving left.
class _LeftwardDrag extends HorizontalDragGestureRecognizer {
  @override
  bool hasSufficientGlobalDistanceToAccept(PointerDeviceKind pointerDeviceKind, double? deviceTouchSlop) =>
      globalDistanceMoved < -computeHitSlop(pointerDeviceKind, gestureSettings);
}
