import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Keeps the taskbar's icon readable: the black one on light desktops, the
/// white one on dark, switching as the desktop does. Linux only; the
/// runner sets it (linux/runner/taskbar_icon.cc).
class TaskbarIcon with WidgetsBindingObserver {
  static const _window = MethodChannel('miscord/window');

  void start() {
    if (!Platform.isLinux) return;
    WidgetsBinding.instance.addObserver(this);
    _apply();
  }

  @override
  void didChangePlatformBrightness() => _apply();

  void _apply() {
    final dark = PlatformDispatcher.instance.platformBrightness == Brightness.dark;
    unawaited(
      _window.invokeMethod<void>('setTaskbarIcon', dark ? 'dark' : 'light').catchError((Object e) {
        // Tests and other runners have no such method.
        if (e is! MissingPluginException) debugPrint('taskbar icon: $e');
      }),
    );
  }
}
