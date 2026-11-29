import 'dart:async';
import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// The desktop's accent colour, when it has one, kept up to date while
/// Miscord runs. Light or dark comes from Flutter's platform brightness,
/// which already follows the desktop.
///
/// On Linux it's read from the XDG desktop portal (Plasma, GNOME and
/// others), then from GNOME's or Plasma's own settings. On Android 12 and
/// later it's the wallpaper's accent.
class DesktopTheme extends ValueNotifier<Color?> with WidgetsBindingObserver {
  DesktopTheme() : super(null);

  static const _android = MethodChannel('miscord/desktop');
  static const _appearance = 'org.freedesktop.appearance';

  DBusClient? _bus;
  StreamSubscription<DBusSignal>? _changes;

  Future<void> start() async {
    if (Platform.isLinux) {
      await _startLinux();
    } else if (Platform.isAndroid) {
      WidgetsBinding.instance.addObserver(this);
      await _readAndroid();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A new wallpaper changes the accent while we're in the background.
    if (state == AppLifecycleState.resumed) unawaited(_readAndroid());
  }

  Future<void> _readAndroid() async {
    try {
      final argb = await _android.invokeMethod<int>('accentColor');
      value = argb == null ? null : Color(argb);
    } on PlatformException catch (e) {
      debugPrint('desktop accent: $e');
    } on MissingPluginException {
      // Tests and older builds.
    }
  }

  Future<void> _startLinux() async {
    try {
      final bus = _bus = DBusClient.session();
      final portal = DBusRemoteObject(
        bus,
        name: 'org.freedesktop.portal.Desktop',
        path: DBusObjectPath('/org/freedesktop/portal/desktop'),
      );
      _changes =
          DBusRemoteObjectSignalStream(
            object: portal,
            interface: 'org.freedesktop.portal.Settings',
            name: 'SettingChanged',
          ).listen((signal) {
            final [namespace, key, setting] = signal.values;
            if (namespace.asString() == _appearance && key.asString() == 'accent-color') {
              value = portalAccent(setting) ?? value;
            }
          });
      final reply = await portal.callMethod('org.freedesktop.portal.Settings', 'ReadOne', [
        const DBusString(_appearance),
        const DBusString('accent-color'),
      ]);
      value = portalAccent(reply.values.first);
    } catch (e) {
      // No portal, or one without accent colours.
      debugPrint('desktop accent from portal: $e');
    }
    value ??= await _desktopSettingsAccent();
  }

  /// GNOME's named accent, or Plasma's from kdeglobals.
  Future<Color?> _desktopSettingsAccent() async {
    final desktop = '${Platform.environment['XDG_CURRENT_DESKTOP']}'.toLowerCase();
    try {
      if (desktop.contains('gnome')) {
        final result = await Process.run('gsettings', ['get', 'org.gnome.desktop.interface', 'accent-color']);
        return gnomeAccent('${result.stdout}'.trim().replaceAll("'", ''));
      }
      if (desktop.contains('kde') || desktop.contains('plasma')) {
        final config = Platform.environment['XDG_CONFIG_HOME'] ?? '${Platform.environment['HOME']}/.config';
        final file = File('$config/kdeglobals');
        if (await file.exists()) return kdeAccent(await file.readAsString());
      }
    } catch (e) {
      debugPrint('desktop accent from settings: $e');
    }
    return null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_changes?.cancel());
    unawaited(_bus?.close());
    super.dispose();
  }
}

/// The portal's accent: red, green and blue from 0 to 1, possibly wrapped
/// in variants. Values out of range mean the desktop has none.
Color? portalAccent(DBusValue value) {
  while (value is DBusVariant) {
    value = value.value;
  }
  if (value is! DBusStruct || value.children.length != 3) return null;
  final rgb = [for (final c in value.children) c is DBusDouble ? c.value : -1.0];
  if (rgb.any((c) => c < 0 || c > 1)) return null;
  int byte(double c) => (c * 255).round();
  return Color.fromARGB(255, byte(rgb[0]), byte(rgb[1]), byte(rgb[2]));
}

/// GNOME's accent names, in Adwaita's colours.
Color? gnomeAccent(String name) => switch (name) {
  'blue' => const Color(0xFF3584E4),
  'teal' => const Color(0xFF2190A4),
  'green' => const Color(0xFF3A944A),
  'yellow' => const Color(0xFFC88800),
  'orange' => const Color(0xFFED5B00),
  'red' => const Color(0xFFE62D42),
  'pink' => const Color(0xFFD56199),
  'purple' => const Color(0xFF9141AC),
  'slate' => const Color(0xFF6F8396),
  _ => null,
};

/// Plasma's accent from kdeglobals: `[General] AccentColor=r,g,b`, or the
/// selection colour of the colour scheme.
Color? kdeAccent(String kdeglobals) {
  String? section;
  final values = <String, String>{};
  for (final raw in kdeglobals.split('\n')) {
    final line = raw.trim();
    if (line.startsWith('[')) {
      section = line;
    } else if (line.contains('=')) {
      final i = line.indexOf('=');
      values['$section${line.substring(0, i)}'] = line.substring(i + 1);
    }
  }
  final rgb = values['[General]AccentColor'] ?? values['[Colors:Selection]BackgroundNormal'];
  final parts = rgb?.split(',').map((p) => int.tryParse(p.trim())).toList();
  if (parts == null || parts.length < 3 || parts.any((p) => p == null || p < 0 || p > 255)) return null;
  return Color.fromARGB(255, parts[0]!, parts[1]!, parts[2]!);
}
