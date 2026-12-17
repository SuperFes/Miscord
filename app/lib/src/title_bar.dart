import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Windows' title bar in the theme's colours, as Discord's is Discord's:
/// light or dark as Miscord is, not as Windows is; on Windows 11, its
/// caption the rail's colour, its words the theme's text and the window's
/// border the theme's hairline. It stays Windows' own title bar, so snap
/// layouts still show on the maximise button. The runner does it
/// (windows/runner/flutter_window.cpp).
abstract final class TitleBar {
  static const _window = MethodChannel('miscord/window');

  static Map<String, Object>? _sent;

  /// Follows [context]'s theme; called as the app builds, sent only when
  /// it's changed.
  static void follow(BuildContext context) {
    if (!Platform.isWindows) return;
    final paint = colours(Theme.of(context).brightness, context.colors);
    if (_sent case final sent? when mapEquals(sent, paint)) return;
    _sent = paint;
    unawaited(_send(paint));
  }

  /// What the runner's told: whether the caption's dark, and its colours
  /// as Windows' COLORREF (0x00BBGGRR).
  static Map<String, Object> colours(Brightness brightness, MiscordColors c) => {
    'dark': brightness == Brightness.dark,
    'caption': colorRef(c.rail),
    // Windows' are opaque: see-through ones as they'd look over the rail.
    'text': colorRef(Color.alphaBlend(c.text, c.rail)),
    'border': colorRef(Color.alphaBlend(c.border, c.rail)),
  };

  /// [color] as Windows wants it, opaque: red in the low byte.
  static int colorRef(Color color) {
    int byte(double v) => (v * 255).round() & 0xff;
    return byte(color.r) | byte(color.g) << 8 | byte(color.b) << 16;
  }

  static Future<void> _send(Map<String, Object> paint) async {
    try {
      await _window.invokeMethod<void>('setTitleBar', paint);
    } on MissingPluginException {
      // Tests and older runners.
    } catch (e) {
      debugPrint('title bar: $e');
    }
  }
}
