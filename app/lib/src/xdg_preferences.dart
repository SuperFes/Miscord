import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

/// Settings on Linux, kept in `$XDG_CONFIG_HOME/app.miscord.miscord/
/// settings.json` where settings belong, instead of the data folder
/// shared_preferences uses. The other systems' stores already use their
/// settings folders.
class XdgPreferences extends SharedPreferencesStorePlatform {
  XdgPreferences({required this.file, this.legacy});

  final File file;

  /// shared_preferences' old file, moved here the first time.
  final File? legacy;

  Map<String, Object>? _cache;

  Future<Map<String, Object>> _read() async {
    if (_cache case final cache?) return cache;
    final old = legacy;
    final source = !await file.exists() && old != null && await old.exists() ? old : file;
    final prefs = <String, Object>{};
    try {
      if (await source.exists()) {
        final json = jsonDecode(await source.readAsString());
        if (json is Map<String, dynamic>) {
          for (final MapEntry(:key, :value) in json.entries) {
            if (value is List) {
              prefs[key] = value.whereType<String>().toList();
            } else if (value != null) {
              prefs[key] = value as Object;
            }
          }
        }
      }
    } on FormatException {
      // A damaged file starts over rather than stopping the app.
    }
    _cache = prefs;
    if (source != file && await _write(prefs)) await source.delete();
    return prefs;
  }

  /// Writes beside the file, then swaps it in, so a crash can't leave half
  /// a file.
  Future<bool> _write(Map<String, Object> prefs) async {
    try {
      await file.parent.create(recursive: true);
      final temp = File('${file.path}.new');
      await temp.writeAsString(const JsonEncoder.withIndent('  ').convert(prefs), flush: true);
      await temp.rename(file.path);
      return true;
    } on FileSystemException {
      return false;
    }
  }

  @override
  Future<bool> clear() => clearWithParameters(ClearParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<bool> clearWithPrefix(String prefix) =>
      clearWithParameters(ClearParameters(filter: PreferencesFilter(prefix: prefix)));

  @override
  Future<bool> clearWithParameters(ClearParameters parameters) async {
    final filter = parameters.filter;
    final prefs = await _read();
    prefs.removeWhere(
      (key, _) => key.startsWith(filter.prefix) && (filter.allowList == null || filter.allowList!.contains(key)),
    );
    return _write(prefs);
  }

  @override
  Future<Map<String, Object>> getAll() =>
      getAllWithParameters(GetAllParameters(filter: PreferencesFilter(prefix: 'flutter.')));

  @override
  Future<Map<String, Object>> getAllWithPrefix(String prefix) =>
      getAllWithParameters(GetAllParameters(filter: PreferencesFilter(prefix: prefix)));

  @override
  Future<Map<String, Object>> getAllWithParameters(GetAllParameters parameters) async {
    final filter = parameters.filter;
    return {
      for (final MapEntry(:key, :value) in (await _read()).entries)
        if (key.startsWith(filter.prefix) && (filter.allowList?.contains(key) ?? true)) key: value,
    };
  }

  @override
  Future<bool> remove(String key) async {
    final prefs = await _read();
    prefs.remove(key);
    return _write(prefs);
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    final prefs = await _read();
    prefs[key] = value;
    return _write(prefs);
  }
}
