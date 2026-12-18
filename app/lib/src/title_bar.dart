import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'dirs.dart';
import 'theme.dart';

/// Windows' title bar in the theme's colours (and Plasma's, below), as Discord's is Discord's:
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
    if (Platform.isLinux && _kde) {
      final scheme = kdeColorScheme(context.colors);
      if (scheme == _scheme) return;
      _scheme = scheme;
      // One at a time: the theme can change twice as the app starts (its
      // first frame, then the saved theme), and two at once each cleared
      // away the other's file, leaving KWin a scheme that isn't there.
      _kdeSending = _kdeSending.then((_) => _sendKde(scheme));
      return;
    }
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

  /// Plasma's KWin draws the title bar, in the colour scheme a window asks
  /// for: one written from the theme, as KDE's own .colors files are.
  static final bool _kde = () {
    final desktop = '${Platform.environment['XDG_CURRENT_DESKTOP']}'.toLowerCase();
    return desktop.contains('kde') || desktop.contains('plasma');
  }();

  static String? _scheme;
  static Future<void> _kdeSending = Future.value();

  /// A KDE colour scheme with the title bar as Windows' is: the rail's
  /// colour, the theme's words on it, muted while the window's not active,
  /// the frame its hairline. The newer [Colors:Header] and the older [WM]
  /// both say so, for whichever KWin reads.
  static String kdeColorScheme(MiscordColors c) {
    String rgb(Color color) {
      final o = Color.alphaBlend(color, c.rail);
      int byte(double v) => (v * 255).round() & 0xff;
      return '${byte(o.r)},${byte(o.g)},${byte(o.b)}';
    }

    final rail = rgb(c.rail), text = rgb(c.text), muted = rgb(c.textMuted), border = rgb(c.border);
    final accent = rgb(c.accent);
    return """[General]
ColorScheme=Miscord
Name=Miscord

[WM]
activeBackground=$rail
activeForeground=$text
activeBlend=$text
inactiveBackground=$rail
inactiveForeground=$muted
inactiveBlend=$muted
frame=$border
inactiveFrame=$border

[Colors:Header]
BackgroundNormal=$rail
BackgroundAlternate=$rail
ForegroundNormal=$text
ForegroundInactive=$muted
DecorationFocus=$accent
DecorationHover=$accent

[Colors:Header][Inactive]
BackgroundNormal=$rail
BackgroundAlternate=$rail
ForegroundNormal=$muted
ForegroundInactive=$muted

[Colors:Window]
BackgroundNormal=$rail
BackgroundAlternate=$rail
ForegroundNormal=$text
ForegroundInactive=$muted
DecorationFocus=$accent
DecorationHover=$accent
""";
  }

  /// Written under a name of its own each time, as KWin keeps a scheme it's
  /// read; the ones before are cleared away.
  static Future<void> _sendKde(String scheme) async {
    // A newer one's on its way.
    if (scheme != _scheme) return;
    try {
      final dir = Directory('${(await Dirs.data()).path}/title-bar');
      await dir.create(recursive: true);
      final file = File('${dir.path}/Miscord-${_fnv(scheme).toRadixString(16)}.colors');
      if (!await file.exists()) await file.writeAsString(scheme, flush: true);
      await for (final old in dir.list()) {
        if (old is File && old.path != file.path && old.path.endsWith('.colors')) await old.delete();
      }
      await _window.invokeMethod<void>('setTitleBar', {'kdeColorScheme': file.path});
    } on MissingPluginException {
      // Tests and older runners.
    } catch (e) {
      debugPrint('title bar: $e');
    }
  }

  /// FNV-1a, 32 bits: the same name for the same scheme on every run.
  static int _fnv(String s) {
    var h = 0x811c9dc5;
    for (final unit in s.codeUnits) {
      h = ((h ^ unit) * 0x01000193) & 0xffffffff;
    }
    return h;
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
