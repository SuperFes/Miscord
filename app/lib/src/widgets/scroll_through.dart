/// Scrolling that goes through something floating over a list to the list:
/// a message's hover bar sits in the overlay, above the timeline, and the
/// wheel over it would otherwise do nothing (an overlay is hit first, and
/// the list under it never hears of it).
library;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

class ScrollThrough extends StatelessWidget {
  const ScrollThrough({super.key, required this.list, required this.child});

  /// The list to scroll, looked up when the wheel turns: the floating
  /// thing's owner's, as `Scrollable.maybeOf` from inside the list.
  final ScrollableState? Function() list;
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    onPointerSignal: (event) {
      if (event is! PointerScrollEvent) return;
      final state = list();
      if (state == null) return;
      // Claimed as the list would claim it, so nothing else scrolls too.
      GestureBinding.instance.pointerSignalResolver.register(event, (_) => scroll(state, event.scrollDelta));
    },
    // A trackpad's two fingers: the content follows them.
    onPointerPanZoomUpdate: (event) {
      final state = list();
      if (state != null) scroll(state, -event.localPanDelta);
    },
    child: child,
  );

  /// [delta] (a wheel's, in screen terms) applied to [state] as its own
  /// wheel would: along its axis, turned round for a reversed list.
  static void scroll(ScrollableState state, Offset delta) {
    final along = axisDirectionToAxis(state.axisDirection) == Axis.horizontal ? delta.dx : delta.dy;
    final amount = axisDirectionIsReversed(state.axisDirection) ? -along : along;
    if (amount != 0) state.position.pointerScroll(amount);
  }
}
