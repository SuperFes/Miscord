import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:xdg_directories/xdg_directories.dart' as xdg;

/// The name Miscord's folders go by, as the desktop knows the app.
const appId = 'app.miscord.miscord';

/// Where Miscord keeps things, by each system's conventions.
///
/// | | Linux (XDG) | Android | Windows | macOS |
/// |---|---|---|---|---|
/// | data | `$XDG_DATA_HOME/app.miscord.miscord` | app files | `%APPDATA%` | Application Support |
/// | config | `$XDG_CONFIG_HOME/app.miscord.miscord` | app files | `%APPDATA%` | Application Support |
/// | cache | `$XDG_CACHE_HOME/app.miscord.miscord` | app cache | `%LOCALAPPDATA%` | Caches |
abstract final class Dirs {
  /// Accounts, encryption keys, message stores and search indexes: what
  /// can't be fetched again.
  static Future<Directory> data() => getApplicationSupportDirectory();

  /// Settings and themes, which people may want to copy or edit.
  static Future<Directory> config() async {
    if (Platform.isLinux) return Directory('${xdg.configHome.path}/$appId');
    return getApplicationSupportDirectory();
  }

  /// What can be fetched or worked out again: downloaded media, the
  /// message and media caches.
  static Future<Directory> cache() => getApplicationCacheDirectory();

  /// Theme files someone added.
  static Future<Directory> themes() async => Directory('${(await config()).path}${Platform.pathSeparator}themes');
}
