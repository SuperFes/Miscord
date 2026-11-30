import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_icon.dart';

/// Puts the app icon picked in the settings on Miscord's window, which is
/// what the taskbar shows. Linux only; the runner sets it
/// (linux/runner/taskbar_icon.cc). The black and white icons are the
/// system tray's.
abstract final class TaskbarIcon {
  static const _window = MethodChannel('miscord/window');

  static Future<void> show(AppIcon icon) async {
    try {
      await _window.invokeMethod<void>('setWindowIcon', icon.file);
    } on MissingPluginException {
      // Tests and other runners have no such method.
    } catch (e) {
      debugPrint('taskbar icon: $e');
    }
  }
}
