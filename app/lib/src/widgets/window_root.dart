import 'package:material_ui/material_ui.dart';

/// The outermost [Navigator] in the window [context] is drawn in. The call's
/// own window hangs off the main window's tree, so Flutter's root navigator,
/// where dialogs go by default, would open them in the main window.
NavigatorState windowNavigator(BuildContext context) => _outermostInWindow<NavigatorState>(context)!;

/// The outermost [Overlay] in the window [context] is drawn in, for the same
/// reason as [windowNavigator].
OverlayState windowOverlay(BuildContext context) => _outermostInWindow<OverlayState>(context)!;

T? _outermostInWindow<T extends State>(BuildContext context) {
  T? found = context is StatefulElement && context.state is T ? context.state as T : null;
  context.visitAncestorElements((element) {
    // Each window's tree starts at a View.
    if (element.widget is View) return false;
    if (element is StatefulElement && element.state is T) found = element.state as T;
    return true;
  });
  return found;
}
