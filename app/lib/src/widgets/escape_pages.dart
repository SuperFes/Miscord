/// Escape leaving a page (settings, a server's settings, sessions...) as
/// it closes a dialog: Flutter's own only closes what has a barrier.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Escape, as a page sees it.
class LeavePageIntent extends Intent {
  const LeavePageIntent();
}

/// Above the app's navigator: Escape on a page goes back from it, as long
/// as nothing nearer the focus (a menu, a suggestion list) takes it. On a
/// dialog or the first page it's passed on, for them to close or use as
/// they do. A page that asks before it's left (see `LeaveGuard`) still
/// asks.
class EscapeLeavesPages extends StatelessWidget {
  const EscapeLeavesPages({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Shortcuts(
    shortcuts: const {SingleActivator(LogicalKeyboardKey.escape): LeavePageIntent()},
    child: Actions(actions: {LeavePageIntent: _LeavePage()}, child: child),
  );
}

class _LeavePage extends ContextAction<LeavePageIntent> {
  ModalRoute<dynamic>? _page(BuildContext? context) {
    if (context == null) return null;
    final route = ModalRoute.of(context);
    return route is PageRoute && route.isCurrent && !route.isFirst ? route : null;
  }

  @override
  bool isEnabled(LeavePageIntent intent, [BuildContext? context]) => _page(context) != null;

  @override
  Object? invoke(LeavePageIntent intent, [BuildContext? context]) {
    if (_page(context) == null) return null;
    return Navigator.of(context!).maybePop();
  }
}
