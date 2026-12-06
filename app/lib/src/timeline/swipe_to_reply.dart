import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// A message swiped left with a finger replies to it, as on Discord's phone
/// app: it follows the finger, a reply arrow comes in behind it and fills
/// once it's far enough (with a tick), and letting go there replies. Swipes
/// right are left to whatever's around it (the phone's panes).
class SwipeToReply extends StatefulWidget {
  const SwipeToReply({super.key, required this.onReply, required this.child});

  final VoidCallback onReply;
  final Widget child;

  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply> with SingleTickerProviderStateMixin {
  /// How far it goes before letting go replies.
  static const trigger = 56.0;

  /// How far it goes at most, dragged on past [trigger] at half the pace.
  static const furthest = 88.0;

  /// How far left it's been dragged.
  late final _offset = AnimationController(vsync: this, upperBound: furthest);
  double _dragged = 0;
  bool _armed = false;

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  void _update(DragUpdateDetails d) {
    _dragged = (_dragged - (d.primaryDelta ?? 0)).clamp(0, double.infinity);
    _offset.value = _dragged <= trigger ? _dragged : trigger + (_dragged - trigger) / 2;
    final armed = _offset.value >= trigger;
    if (armed != _armed) {
      setState(() => _armed = armed);
      if (armed) HapticFeedback.lightImpact();
    }
  }

  void _end() {
    if (_armed) widget.onReply();
    _dragged = 0;
    setState(() => _armed = false);
    _offset.animateTo(0, duration: const Duration(milliseconds: 180), curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // The device's touch slop, as GestureDetector uses: without it this
    // waits for Flutter's default (18), and the panes around, on Android's
    // smaller one, take the swipe first.
    final settings = MediaQuery.maybeGestureSettingsOf(context);
    return RawGestureDetector(
      gestures: {
        _LeftwardDrag: GestureRecognizerFactoryWithHandlers<_LeftwardDrag>(
          () => _LeftwardDrag(supportedDevices: const {PointerDeviceKind.touch}),
          (r) => r
            ..gestureSettings = settings
            ..onStart = ((_) => _offset.stop())
            ..onUpdate = _update
            ..onEnd = ((_) => _end())
            ..onCancel = _end,
        ),
      },
      child: AnimatedBuilder(
        animation: _offset,
        child: widget.child,
        builder: (context, child) {
          final dx = _offset.value;
          if (dx == 0) return child!;
          final reach = (dx / trigger).clamp(0.0, 1.0);
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Transform.translate(offset: Offset(-dx, 0), child: child),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: dx,
                child: Center(
                  child: Opacity(
                    opacity: reach,
                    child: AnimatedScale(
                      scale: _armed ? 1.1 : 0.7 + 0.2 * reach,
                      duration: const Duration(milliseconds: 120),
                      child: Container(
                        key: const ValueKey('swipe-reply'),
                        padding: const EdgeInsets.all(6),
                        decoration: ShapeDecoration(color: _armed ? c.accent : c.panel, shape: const CircleBorder()),
                        child: Icon(Icons.reply_rounded, size: 18, color: _armed ? Colors.white : c.textMuted),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A horizontal drag that only takes swipes left: one going right is turned
/// down as soon as it's clearly that, so the panes around get it.
class _LeftwardDrag extends HorizontalDragGestureRecognizer {
  _LeftwardDrag({super.supportedDevices});

  @override
  bool hasSufficientGlobalDistanceToAccept(PointerDeviceKind pointerDeviceKind, double? deviceTouchSlop) {
    final slop = computeHitSlop(pointerDeviceKind, gestureSettings);
    if (globalDistanceMoved > slop) {
      resolve(GestureDisposition.rejected);
      return false;
    }
    return globalDistanceMoved < -slop;
  }
}
