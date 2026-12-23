// Flutter's windowing is experimental and marked internal; Miscord uses it
// for this one window, on Linux, where the engine already has what it needs.
// ignore_for_file: invalid_use_of_internal_member, implementation_imports

import 'dart:io';

import 'package:flutter/src/foundation/_features.dart' as features;
import 'package:flutter/src/widgets/_window.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'errors.dart';

/// The call in a window of its own, beside Miscord's, as Discord's pop-out
/// window: opened from the call's controls, and closing it brings the call
/// back into Miscord.
class CallWindow extends ChangeNotifier {
  CallWindow._();

  static final instance = CallWindow._();

  /// Turns Flutter's windowing on where Miscord can use it, before the
  /// binding starts: Linux on Wayland. Under X11 (tried on Xvfb) the second
  /// window's GL context wouldn't start and it stayed black, and on Windows
  /// it starts with the app, where a fault would keep Miscord from opening;
  /// both wait to be tried on real machines, with [triedHere] set.
  static void enable() {
    if (!wanted(Platform.operatingSystem, Platform.environment)) return;
    features.isWindowingEnabled = true;
    instance.supported = true;
  }

  /// Turns windowing on, for testers, where it isn't yet: Windows, X11.
  static const triedHere = 'MISCORD_MORE_WINDOWS';

  /// Whether [enable] turns windowing on for [os] with [env].
  static bool wanted(String os, Map<String, String> env) {
    final asked = env[triedHere] == '1';
    // Sailfish's runner is our own, without the GTK shell windowing calls into.
    if (env['MISCORD_SAILFISH'] == '1') return false;
    return switch (os) {
      'linux' => ((env['WAYLAND_DISPLAY'] ?? '').isNotEmpty && env['GDK_BACKEND'] != 'x11') || asked,
      'windows' => asked,
      _ => false,
    };
  }

  /// Whether calls can pop out here. Tests turn it on.
  bool supported = false;

  /// Opens no real window, for tests: [isOpen] alone changes.
  @visibleForTesting
  bool fake = false;

  WindowController? _controller;
  bool _open = false;

  /// What went wrong opening it last time, if anything.
  String? error;

  /// The window's size, as it was last left.
  Size _size = const Size(960, 600);

  static const _sizeKey = 'call_window_size';

  bool get isOpen => _open;

  /// The native window, while there's a real one.
  WindowController? get controller => _controller;

  /// Whether the window has the keyboard, so Miscord's own shortcuts leave
  /// its keys alone.
  bool get focused {
    try {
      return _controller?.isActivated ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Looks up the size it was last left at; at startup, once it's enabled.
  Future<void> loadSize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final [w, h] = (prefs.getString(_sizeKey) ?? '').split(',').map(double.tryParse).toList();
      if (w != null && h != null && w >= 320 && h >= 240) _size = Size(w, h);
    } catch (_) {
      // Its first size, then.
    }
  }

  /// Pops the call out, or brings its window forward if it's out already.
  void popOut(String title) {
    if (_open) {
      _controller?.activate();
      return;
    }
    error = null;
    if (!fake) {
      try {
        _controller = WindowController(
          size: _size,
          constraints: const BoxConstraints(minWidth: 320, minHeight: 240),
          title: title,
          delegate: _Delegate(this),
        );
      } catch (e) {
        error = errorText(e);
        debugPrint('call window: $e');
        notifyListeners();
        return;
      }
    }
    _open = true;
    notifyListeners();
  }

  /// Closes the window, and the call is back in Miscord.
  void bringBack() {
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      try {
        if (!controller.isDestroyed) {
          _keepSize(controller.contentSize);
          controller.destroy();
        }
      } catch (e) {
        debugPrint('call window: $e');
      }
    }
    if (!_open) return;
    _open = false;
    notifyListeners();
  }

  /// Gone some other way (the app quitting): nothing left to close.
  void _destroyed() {
    _controller = null;
    if (!_open) return;
    _open = false;
    notifyListeners();
  }

  void _keepSize(Size size) {
    if (size.width < 320 || size.height < 240) return;
    _size = size;
    SharedPreferences.getInstance().then(
      (prefs) => prefs.setString(_sizeKey, '${size.width.round()},${size.height.round()}'),
      onError: (Object _) => false,
    );
  }

  void setTitle(String title) {
    try {
      if (_controller case final c? when !c.isDestroyed && c.title != title) c.setTitle(title);
    } catch (_) {
      // A title is a nicety.
    }
  }
}

class _Delegate with WindowControllerDelegate {
  _Delegate(this.owner);

  final CallWindow owner;

  @override
  void onWindowCloseRequested(WindowController controller) => owner.bringBack();

  @override
  void onWindowDestroyed() => owner._destroyed();
}

/// Puts the call's window beside [child], while it's open: [builder] is what
/// it shows. Ancestors' scopes (profiles, media) reach into it, so the call's
/// tiles work there as they do in the channel.
class CallWindowAnchor extends StatelessWidget {
  const CallWindowAnchor({super.key, required this.builder, required this.child});

  final WidgetBuilder builder;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final window = CallWindow.instance;
    return ListenableBuilder(
      listenable: window,
      builder: (context, child) => ViewAnchor(
        view: switch (window.controller) {
          final controller? when window.isOpen => Window(
            controller: controller,
            child: Builder(builder: builder),
          ),
          _ => null,
        },
        child: child!,
      ),
      child: child,
    );
  }
}
