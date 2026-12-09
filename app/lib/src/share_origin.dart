import 'package:material_ui/material_ui.dart';

/// Where the share sheet points from: on an iPad it's a popover, which
/// needs a place on screen (the rest ignore it). What [context] shows, or
/// the middle of the window when it's gone, as after a menu closes.
Rect shareOrigin([BuildContext? context]) {
  final box = context != null && context.mounted ? context.findRenderObject() : null;
  if (box is RenderBox && box.hasSize) return box.localToGlobal(Offset.zero) & box.size;
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final size = view.physicalSize / view.devicePixelRatio;
  return Rect.fromCenter(center: size.center(Offset.zero), width: 1, height: 1);
}
