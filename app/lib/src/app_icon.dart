import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'taskbar_icon.dart';
import 'theme.dart';
import 'errors.dart';
import 'l10n.dart';

/// The icons Miscord can wear in the launcher and app menu.
enum AppIcon {
  standard('default', 'Miscord'),
  bumps('bumps', 'Bumps'),
  ink('ink', 'Ink'),
  poster('poster', 'Poster'),
  silhouette('silhouette', 'Silhouette'),
  snow('snow', 'Snow'),
  spray('spray', 'Spray'),
  wax('wax', 'Wax');

  const AppIcon(this.id, this.label);

  final String id;
  final String label;

  /// Its picture in the settings.
  String get preview => 'assets/app-icons/$id.png';

  /// A bigger picture, 256 pixels, for the Dock and Windows' shortcuts.
  String get large => 'assets/app-icons/large/$id.png';

  /// Its full-size picture beside the executable on Linux (data/icons).
  String get file => this == standard ? 'app-icon.png' : 'app-icon-$id.png';

  static AppIcon byId(String? id) => values.firstWhere((i) => i.id == id, orElse: () => standard);
}

/// Changes the launcher's icon, where the system lets an app.
abstract interface class AppIconSetter {
  Future<AppIcon> current();
  Future<void> set(AppIcon icon);

  /// What happens besides the icon changing, if anything.
  String? get caveat;

  /// This system's, or null where there's no way.
  static AppIconSetter? forPlatform() {
    if (Platform.isLinux) return LinuxAppIcon();
    if (Platform.isAndroid) return AndroidAppIcon();
    if (Platform.isIOS) return IosAppIcon();
    if (Platform.isMacOS || Platform.isWindows) return PictureAppIcon();
    return null;
  }
}

/// Android: one launcher alias per icon, the chosen one enabled
/// (MainActivity.setAppIcon).
class AndroidAppIcon implements AppIconSetter {
  static const _channel = MethodChannel('miscord/desktop');

  @override
  Future<AppIcon> current() async => AppIcon.byId(await _channel.invokeMethod<String>('appIcon'));

  @override
  Future<void> set(AppIcon icon) => _channel.invokeMethod<void>('setAppIcon', icon.id);

  @override
  String get caveat => words.someLaunchersMoveOrRemoveMiscords;
}

/// iOS: the alternate icons in the app (`AppIcon-<id>` in Assets.xcassets).
/// The system says so when it changes.
class IosAppIcon implements AppIconSetter {
  static const _channel = MethodChannel('miscord/appIcon');

  @override
  Future<AppIcon> current() async => AppIcon.byId(await _channel.invokeMethod<String>('current'));

  @override
  Future<void> set(AppIcon icon) => _channel.invokeMethod<void>('set', icon == AppIcon.standard ? null : icon.id);

  @override
  String get caveat => words.iosSaysWhenTheIconChanges;
}

/// macOS and Windows: the picture handed to the runner. macOS shows it in
/// the Dock while Miscord runs; Windows on the window and the Start menu's
/// and desktop's shortcuts. Kept here and given again at each start
/// ([restore]), since the Dock forgets and an update puts the shortcuts back.
class PictureAppIcon implements AppIconSetter {
  PictureAppIcon({MethodChannel? mac, MethodChannel? windows, bool? isMac})
    : _mac = mac ?? const MethodChannel('miscord/appIcon'),
      _windows = windows ?? const MethodChannel('miscord/window'),
      _isMac = isMac ?? Platform.isMacOS;

  final MethodChannel _mac;
  final MethodChannel _windows;
  final bool _isMac;

  static const key = 'appIcon';

  @override
  Future<AppIcon> current() async => AppIcon.byId((await SharedPreferences.getInstance()).getString(key));

  @override
  Future<void> set(AppIcon icon) async {
    await _show(icon);
    final prefs = await SharedPreferences.getInstance();
    if (icon == AppIcon.standard) {
      await prefs.remove(key);
    } else {
      await prefs.setString(key, icon.id);
    }
  }

  Future<void> _show(AppIcon icon) async {
    final png = icon == AppIcon.standard ? null : (await rootBundle.load(icon.large)).buffer.asUint8List();
    if (_isMac) {
      await _mac.invokeMethod<void>('setDockIcon', png);
    } else {
      await _windows.invokeMethod<void>('setAppIcon', {'png': png, 'id': icon.id});
    }
  }

  /// The picked icon put back at start; nothing for Miscord's own.
  Future<void> restore() async {
    try {
      final icon = await current();
      if (icon != AppIcon.standard) await _show(icon);
    } catch (e) {
      debugPrint('app icon: $e');
    }
  }

  @override
  String get caveat => _isMac ? words.theDockShowsItWhileMiscordIsOpen : words.pinnedTaskbarButtonsKeepTheirIcon;
}

/// Linux: the menu and launchers take the icon from Miscord's .desktop
/// file, so a copy in the user's own applications folder, with the chosen
/// icon, overrides the installed one. The default removes the copy.
class LinuxAppIcon implements AppIconSetter {
  LinuxAppIcon({Map<String, String>? environment, String? executable})
    : _env = environment ?? Platform.environment,
      _executable = executable ?? Platform.resolvedExecutable;

  final Map<String, String> _env;
  final String _executable;

  static const desktopId = 'app.miscord.miscord.desktop';

  /// Marks the copies we write, so only those are ever removed.
  static const marker = 'X-Miscord-Icon';

  /// The icon a .desktop file of the user's own had before we changed it,
  /// to put back.
  static const original = 'X-Miscord-Original-Icon';

  String get _dataHome => _env['XDG_DATA_HOME'] ?? '${_env['HOME']}/.local/share';
  File get _local => File('$_dataHome/applications/$desktopId');
  Directory get _icons => Directory('$_dataHome/miscord/icons');

  @override
  String? get caveat => null;

  @override
  Future<AppIcon> current() async {
    if (!await _local.exists()) return AppIcon.standard;
    for (final line in await _local.readAsLines()) {
      if (line.startsWith('$marker=')) return AppIcon.byId(line.substring(marker.length + 1).trim());
    }
    return AppIcon.standard;
  }

  @override
  Future<void> set(AppIcon icon) async {
    // The taskbar shows the window's icon, which changes at once.
    unawaited(TaskbarIcon.show(icon));
    final local = await _local.exists() ? await _local.readAsString() : null;
    if (icon == AppIcon.standard) {
      switch (local == null ? null : withoutIcon(local)) {
        case null:
          // Not ours to touch, or nothing there.
          break;
        case '':
          await _local.delete();
        case final theirs:
          await _local.writeAsString(theirs);
      }
      if (await _icons.exists()) await _icons.delete(recursive: true);
      await _refresh();
      return;
    }
    // Copied out of the app: an AppImage's files move every time it runs.
    final source = File('${File(_executable).parent.path}/data/icons/${icon.file}');
    await _icons.create(recursive: true);
    final copy = await source.copy('${_icons.path}/${icon.id}.png');
    await _local.parent.create(recursive: true);
    // A local file of the user's own is kept, only its icon changed.
    final theirs = local != null && !local.contains('\n$marker=');
    await _local.writeAsString(withIcon(local ?? await _installed(), copy.path, icon, theirs: theirs));
    await _refresh();
  }

  /// The installed .desktop file, or one for this executable when there's
  /// none (running from a build).
  Future<String> _installed() async {
    final dirs = (_env['XDG_DATA_DIRS'] ?? '/usr/local/share:/usr/share').split(':');
    for (final dir in dirs.where((d) => d.isNotEmpty)) {
      final file = File('$dir/applications/$desktopId');
      if (await file.exists()) return file.readAsString();
    }
    final exec = _env['APPIMAGE'] ?? _executable;
    return '[Desktop Entry]\n'
        'Type=Application\n'
        'Name=Miscord\n'
        'GenericName=Matrix Client\n'
        'Comment=Chat on Matrix with Discord-style servers\n'
        'Exec="$exec" %U\n'
        'Icon=app.miscord.miscord\n'
        'Terminal=false\n'
        'Categories=Network;InstantMessaging;Chat;\n'
        'StartupWMClass=app.miscord.miscord\n';
  }

  /// `desktop` with its icon set to the picture at `path`, marked as ours.
  /// One of the user's own (`theirs`) keeps its icon in [original], to go
  /// back to.
  static String withIcon(String desktop, String path, AppIcon icon, {bool theirs = false}) {
    final out = <String>[];
    var inEntry = false;
    for (final line in desktop.split('\n')) {
      if (line.startsWith('[')) {
        inEntry = line.trim() == '[Desktop Entry]';
        out.add(line);
        if (inEntry) out.add('$marker=${icon.id}');
        continue;
      }
      if (inEntry && line.startsWith('$marker=')) continue;
      if (inEntry && line.startsWith('Icon=')) {
        if (theirs) out.add('$original=${line.substring(5)}');
        out.add('Icon=$path');
        continue;
      }
      out.add(line);
    }
    return out.join('\n');
  }

  /// `desktop` as it was before we gave it an icon: the user's own with
  /// their icon back, '' when we made it, null when it isn't ours.
  static String? withoutIcon(String desktop) {
    if (!desktop.contains('\n$marker=')) return null;
    final lines = desktop.split('\n');
    final before = lines.firstWhere((l) => l.startsWith('$original='), orElse: () => '');
    if (before.isEmpty) return '';
    // The entry's own icon; its actions keep theirs.
    var inEntry = false;
    return lines
        .where((l) => !l.startsWith('$marker=') && !l.startsWith('$original='))
        .map((l) {
          if (l.startsWith('[')) inEntry = l.trim() == '[Desktop Entry]';
          return inEntry && l.startsWith('Icon=') ? 'Icon=${before.substring(original.length + 1)}' : l;
        })
        .join('\n');
  }

  /// Menus notice on their own; this hurries the ones that cache.
  Future<void> _refresh() async {
    try {
      await Process.run('update-desktop-database', [_local.parent.path]);
    } catch (_) {
      // Not installed: KDE and GNOME watch the folder anyway.
    }
  }
}

/// The icons in a row to pick from, the current one ringed.
class AppIconPicker extends StatefulWidget {
  const AppIconPicker({super.key, required this.setter});

  final AppIconSetter setter;

  @override
  State<AppIconPicker> createState() => _AppIconPickerState();
}

class _AppIconPickerState extends State<AppIconPicker> {
  AppIcon? _current;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.setter.current().then((icon) {
      if (mounted) setState(() => _current = icon);
    }, onError: (Object e) => debugPrint('app icon: $e'));
  }

  Future<void> _pick(AppIcon icon) async {
    if (_busy || icon == _current) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await widget.setter.set(icon);
      if (mounted) setState(() => _current = icon);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(words.couldntChangeTheIcon(errorText(e)))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final icon in AppIcon.values)
              Tooltip(
                message: icon.label,
                child: Semantics(
                  button: true,
                  selected: icon == _current,
                  label: '${icon.label} icon',
                  child: InkWell(
                    onTap: () => _pick(icon),
                    customBorder: context.shapes.icon(64),
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: ShapeDecoration(
                        shape: context.shapes
                            .icon(64)
                            .copyWith(
                              side: BorderSide(color: icon == _current ? c.accent : Colors.transparent, width: 2.5),
                            ),
                      ),
                      child: Image.asset(icon.preview, width: 56, height: 56, filterQuality: FilterQuality.medium),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (widget.setter.caveat case final caveat?) ...[
          const SizedBox(height: 8),
          Text(caveat, style: TextStyle(color: c.textMuted, fontSize: 12.5)),
        ],
      ],
    );
  }
}
