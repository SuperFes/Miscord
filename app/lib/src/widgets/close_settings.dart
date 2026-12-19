import 'package:material_ui/material_ui.dart';

import '../l10n.dart';

/// The Settings screen's route while it's open, so a page opened from it
/// can close them all at once.
ModalRoute<Object?>? _settingsRoute;

/// Settings is open at [route].
void settingsOpenedAt(ModalRoute<Object?>? route) => _settingsRoute = route;

/// Settings at [route] is closing.
void settingsClosedAt(ModalRoute<Object?>? route) {
  if (_settingsRoute == route) _settingsRoute = null;
}

/// An X that closes Settings and every page opened from it, for a page's
/// app bar. Nothing on Settings' own page, whose back arrow does that, or
/// on a page not opened from Settings.
class CloseSettingsButton extends StatelessWidget {
  const CloseSettingsButton({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = _settingsRoute;
    final here = ModalRoute.of(context);
    if (settings == null || here == null || here == settings || !settings.isActive) return const SizedBox.shrink();
    if (settings.navigator != here.navigator) return const SizedBox.shrink();
    return IconButton(
      key: const ValueKey('close-settings'),
      tooltip: context.l.closeSettings,
      icon: const Icon(Icons.close_rounded),
      onPressed: () {
        final navigator = Navigator.of(context);
        navigator.popUntil((route) => route == settings);
        navigator.pop();
      },
    );
  }
}
