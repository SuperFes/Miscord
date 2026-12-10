/// The AppImage's place in the system's menus: each time it starts, its
/// menu entry in the user's applications folder is written again from the
/// one inside it, pointing at wherever the AppImage is now. So an update
/// (written over the same file) brings its new entry along, and a moved
/// AppImage still opens from the menu. An entry of the user's own, or one
/// made by AppImageLauncher, Gear Lever and the like, is left alone; an
/// icon chosen in Settings is kept (app_icon.dart).
library;

import 'dart:io';

import 'package:flutter/foundation.dart';

import 'app_icon.dart' show LinuxAppIcon;
import 'tray.dart' show Autostart;

class AppImageEntry {
  AppImageEntry({Map<String, String>? environment}) : _env = environment ?? Platform.environment;

  final Map<String, String> _env;

  /// Marks the entries this writes.
  static const marker = 'X-Miscord-AppImage';
  static const desktopId = LinuxAppIcon.desktopId;
  static const iconName = 'app.miscord.miscord';

  String get _dataHome => _env['XDG_DATA_HOME'] ?? '${_env['HOME']}/.local/share';
  File get file => File('$_dataHome/applications/$desktopId');

  /// Writes the entry (and the icon into the user's icon theme) when this
  /// is an AppImage and the entry there is ours or missing.
  Future<void> refresh() async {
    final image = _env['APPIMAGE'];
    final appDir = _env['APPDIR'];
    if (image == null || appDir == null) return;
    try {
      final template = File('$appDir/$desktopId');
      if (!await template.exists()) return;
      final old = await file.exists() ? await file.readAsString() : null;
      if (old != null && !isOurs(old)) return;
      await _icon(appDir);
      final entry = entryFor(await template.readAsString(), image: image, old: old);
      if (entry != old) {
        await file.parent.create(recursive: true);
        await file.writeAsString(entry);
        try {
          await Process.run('update-desktop-database', [file.parent.path]);
        } catch (_) {
          // Not installed: KDE and GNOME watch the folder anyway.
        }
      }
      // Starting at login follows the AppImage too, wherever it went.
      final autostart = Autostart(environment: _env);
      final (:atLogin, :hidden) = await autostart.read();
      if (atLogin) await autostart.write(atLogin: true, hidden: hidden);
    } catch (e) {
      debugPrint('menu entry: $e');
    }
  }

  /// The AppImage's icon as the menu's, in the user's icon theme, where
  /// an entry's `Icon=app.miscord.miscord` finds it.
  Future<void> _icon(String appDir) async {
    final source = File('$appDir/usr/share/icons/hicolor/512x512/apps/$iconName.png');
    if (!await source.exists()) return;
    final target = File('$_dataHome/icons/hicolor/512x512/apps/$iconName.png');
    if (await target.exists() && await target.length() == await source.length()) return;
    await target.parent.create(recursive: true);
    await source.copy(target.path);
  }

  /// Whether an entry is one Miscord wrote: here, or by the icon picker.
  static bool isOurs(String entry) => entry.contains('\n$marker=') || entry.contains('\n${LinuxAppIcon.marker}=');

  /// The AppImage's own entry ([template]) made to start [image]; an icon
  /// chosen in Settings, in the [old] entry, kept.
  static String entryFor(String template, {required String image, String? old}) {
    final oldLines = old?.split('\n') ?? const <String>[];
    // The icon picker's lines, and the icon they set.
    final picked = oldLines.where((l) => l.startsWith('${LinuxAppIcon.marker}=')).firstOrNull;
    final pickedIcon = picked == null ? null : oldLines.where((l) => l.startsWith('Icon=')).firstOrNull;
    final pickedOriginal = oldLines.where((l) => l.startsWith('${LinuxAppIcon.original}=')).firstOrNull;
    final out = <String>[];
    var inEntry = false;
    for (final line in template.trimRight().split('\n')) {
      if (line.startsWith('[')) {
        inEntry = line.trim() == '[Desktop Entry]';
        out.add(line);
        if (inEntry) {
          out.add('$marker=true');
          if (picked != null) {
            out.add(picked);
            // What going back to the standard icon puts back, rather than
            // taking the whole entry away, as for one the picker made.
            out.add(pickedOriginal ?? '${LinuxAppIcon.original}=$iconName');
          }
        }
        continue;
      }
      if (line.startsWith('Exec=')) {
        out.add('Exec=${_exec(line.substring(5), image)}');
      } else if (line.startsWith('TryExec=')) {
        out.add('TryExec=${_quote(image)}');
      } else if (inEntry && line.startsWith('Icon=') && pickedIcon != null) {
        out.add(pickedIcon);
      } else if (inEntry && (line.startsWith('$marker=') || line.startsWith('${LinuxAppIcon.marker}='))) {
        continue;
      } else {
        out.add(line);
      }
    }
    return '${out.join('\n')}\n';
  }

  /// A command line with its program swapped for [image], its arguments
  /// (`%U` and the like) kept.
  static String _exec(String command, String image) {
    final rest = switch (command.trimLeft()) {
      final c when c.startsWith('"') => switch (c.indexOf('"', 1)) {
        -1 => '',
        final end => c.substring(end + 1),
      },
      final c => switch (c.indexOf(' ')) {
        -1 => '',
        final space => c.substring(space),
      },
    };
    return '${_quote(image)}$rest';
  }

  /// Quoted as the desktop entry spec has it.
  static String _quote(String path) {
    final escaped = path.replaceAllMapped(RegExp(r'["`$\\]'), (m) => '\\${m[0]}');
    return '"$escaped"';
  }
}
