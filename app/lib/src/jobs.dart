import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'l10n.dart';

/// The app's own message bar, above every screen: for work that finishes
/// after the screen that started it was left.
final appMessenger = GlobalKey<ScaffoldMessengerState>();

/// The app's navigator, for a dialog from outside any screen.
final appNavigator = GlobalKey<NavigatorState>();

/// Says [text] in [appMessenger]'s bar, if there's one.
void tellApp(String text, {SnackBarAction? action}) =>
    appMessenger.currentState?.showSnackBar(SnackBar(content: Text(text), action: action, persist: false));

/// Work started from a screen that carries on when the screen's left:
/// whether it's running, what it came to, or what went wrong, for the
/// screen to show again on coming back. [P] is how far it's got, [R] what
/// it brings.
class Job<P, R> extends ChangeNotifier {
  bool get running => _running;
  bool _running = false;

  /// How far it's got, while it runs.
  P? get progress => _progress;
  P? _progress;

  /// What it came to, until [clear]ed.
  R? get result => _result;
  R? _result;

  Object? get error => _error;
  Object? _error;

  Timer? _ticker;

  /// Runs [work], with [progress] as it goes (shown again every [tick]
  /// while it runs); its result, or null when it failed or one was
  /// already running.
  Future<R?> run(Future<R> Function() work, {P? progress, Duration tick = const Duration(milliseconds: 300)}) async {
    if (_running) return null;
    _running = true;
    _progress = progress;
    _result = null;
    _error = null;
    notifyListeners();
    _ticker = progress == null ? null : Timer.periodic(tick, (_) => notifyListeners());
    try {
      return _result = await work();
    } catch (e) {
      _error = e;
      return null;
    } finally {
      _ticker?.cancel();
      _ticker = null;
      _running = false;
      _progress = null;
      notifyListeners();
    }
  }

  /// Shows how far it's got again, for progress kept outside [P].
  void changed() => notifyListeners();

  /// Forgets what it came to.
  void clear() {
    if (_running) return;
    _result = null;
    _error = null;
    notifyListeners();
  }
}

/// Keeps a screen whose work stops when it's left from being left by
/// accident: Back asks first, with [title] and [body], and only once it's
/// said to stop does [onStop] run and the screen go.
class LeaveGuard extends StatelessWidget {
  const LeaveGuard({
    super.key,
    required this.running,
    required this.title,
    required this.body,
    required this.onStop,
    required this.child,
  });

  final bool running;
  final String title;
  final String body;
  final VoidCallback onStop;
  final Widget child;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !running,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop) return;
      final stop =
          await showDialog<bool>(
            context: context,
            builder: (dialog) => AlertDialog(
              title: Text(title),
              content: SizedBox(width: 400, child: Text(body)),
              actions: [
                TextButton(
                  key: const ValueKey('leave-keep-going'),
                  onPressed: () => Navigator.pop(dialog, false),
                  child: Text(context.l.keepGoing),
                ),
                FilledButton(
                  key: const ValueKey('leave-stop'),
                  onPressed: () => Navigator.pop(dialog, true),
                  child: Text(context.l.stop),
                ),
              ],
            ),
          ) ??
          false;
      if (!stop || !context.mounted) return;
      onStop();
      Navigator.of(context).pop();
    },
    child: child,
  );
}
