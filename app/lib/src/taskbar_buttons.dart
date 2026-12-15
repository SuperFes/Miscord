import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n.dart';

/// Mute, deafen and leave under the taskbar button's preview during a
/// call, as Discord has them (Windows; windows/runner/flutter_window.cpp).
/// Pressed, the runner says which through [AppWindow.onThumbButton]: 0
/// mute, 1 deafen, 2 leave.
abstract final class TaskbarButtons {
  static const _window = MethodChannel('miscord/window');
  static const mute = 0, deafen = 1, leave = 2;

  static (bool, bool, bool)? _shown;

  static Future<void> show({required bool inCall, required bool muted, required bool deafened}) async {
    if (!Platform.isWindows) return;
    final now = (inCall, muted, deafened);
    if (now == _shown) return;
    _shown = now;
    try {
      await _window.invokeMethod<void>('setThumbButtons', switch (inCall) {
        false => null,
        true => [
          await _button(
            muted ? Icons.mic_off_rounded : Icons.mic_rounded,
            muted ? words.unmute2 : words.mute,
            red: muted,
          ),
          await _button(
            deafened ? Icons.headset_off_rounded : Icons.headset_rounded,
            deafened ? words.undeafen : words.deafen,
            red: deafened,
          ),
          await _button(Icons.call_end_rounded, words.leaveTheCall, red: true),
        ],
      });
    } on MissingPluginException {
      // Tests have no runner.
    } on PlatformException catch (e) {
      debugPrint('taskbar buttons: $e');
    }
  }

  /// Drawn for a taskbar at 200%; Windows scales it down.
  static const _size = 32;

  static Future<Map<String, Object>> _button(IconData icon, String tooltip, {bool red = false}) async => {
    'rgba': await iconPixels(icon, _size, red ? const Color(0xFFF23F43) : Colors.white),
    'size': _size,
    'tooltip': tooltip,
  };
}

/// [icon] in [color], RGBA at [size].
Future<Uint8List> iconPixels(IconData icon, int size, Color color) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final text = TextPainter(
    text: TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: TextStyle(
        color: color,
        fontSize: size.toDouble(),
        fontFamily: icon.fontFamily,
        package: icon.fontPackage,
        height: 1,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  text.paint(canvas, Offset((size - text.width) / 2, (size - text.height) / 2));
  text.dispose();
  final image = await recorder.endRecording().toImage(size, size);
  final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  image.dispose();
  return data!.buffer.asUint8List();
}
