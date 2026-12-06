import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:xdg_directories/xdg_directories.dart' as xdg;

import 'rust/api/client.dart' as rust;
import 'xdg_preferences.dart';

/// The name Miscord's folders go by, as the desktop knows the app.
const appId = 'app.miscord.miscord';

/// Where Miscord keeps things, by each system's conventions.
///
/// | | Linux (XDG) | Android | Windows | macOS |
/// |---|---|---|---|---|
/// | data | `$XDG_DATA_HOME/app.miscord.miscord` | app files | `%APPDATA%` | Application Support |
/// | config | `$XDG_CONFIG_HOME/app.miscord.miscord` | app files | `%APPDATA%` | Application Support |
/// | cache | `$XDG_CACHE_HOME/app.miscord.miscord` | app cache | `%LOCALAPPDATA%` | Caches |
/// | runtime | `$XDG_RUNTIME_DIR/app.miscord.miscord` | app cache | `%TEMP%` | per-user temp |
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

  /// Files for this run only, like decrypted attachments opened in another
  /// app: the user's own runtime folder on Linux (memory-backed and
  /// private), the per-user temporary folder elsewhere.
  static Future<Directory> runtime() async {
    if (Platform.isLinux) {
      try {
        return Directory('${xdg.runtimeDir!.path}/$appId');
      } catch (_) {
        // No XDG_RUNTIME_DIR: fall back to the cache, which is still ours.
        return Directory('${(await cache()).path}/run');
      }
    }
    return getTemporaryDirectory();
  }

  /// Theme files someone added.
  static Future<Directory> themes() async => Directory('${(await config()).path}${Platform.pathSeparator}themes');
}

/// Points settings and the core's caches at their folders. Call once at
/// startup, after the Rust library loads and before anything is read.
Future<void> useDirs() async {
  if (Platform.isLinux) {
    SharedPreferencesStorePlatform.instance = XdgPreferences(
      file: File('${(await Dirs.config()).path}/settings.json'),
      legacy: File('${(await Dirs.data()).path}/shared_preferences.json'),
    );
  }
  // Each account's caches go in a folder named as its data folder (the
  // first's is `matrix`, as before).
  rust.setCacheDir(dir: (await Dirs.cache()).path);
  // Desktops keep the log where their logs go; phones in the app's folder.
  if (Platform.isAndroid || Platform.isIOS) {
    rust.setLogDir(dir: '${(await Dirs.data()).path}${Platform.pathSeparator}logs');
  }
}
