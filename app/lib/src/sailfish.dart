// Miscord on Sailfish OS, drawn by the runner in app/sailfish.
//
// Dart there believes it's on Linux, but none of the Linux desktop pieces
// behind our plugins are: no GTK, no desktop keyring, no libmpv, no portals.
// Each that matters gets a stand-in here, backed by the runner over the
// miscord/sailfish channel where it needs the phone.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:package_info_plus_platform_interface/package_info_data.dart';
import 'package:package_info_plus_platform_interface/package_info_platform_interface.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

/// Whether Miscord is running under the Sailfish runner, which says so in
/// the environment it starts the engine with.
final bool isSailfish = Platform.isLinux && Platform.environment['MISCORD_SAILFISH'] == '1';

const sailfishChannel = MethodChannel('miscord/sailfish', JSONMethodCodec());

/// Where the camera's notch ends, in the screen's pixels, as the runner read
/// it from Sailfish's settings; 0 without one.
final double sailfishCutoutBottom = double.tryParse(Platform.environment['MISCORD_CUTOUT_BOTTOM'] ?? '') ?? 0;

/// [data] with the notch as top padding, which SafeArea and app bars keep
/// clear: Flutter's embedder API can't say padding, only insets.
MediaQueryData withSailfishCutout(MediaQueryData data, {double? cutoutBottom}) {
  final bottom = cutoutBottom ?? (isSailfish ? sailfishCutoutBottom : 0);
  if (bottom <= 0) return data;
  final top = bottom / data.devicePixelRatio;
  if (data.padding.top >= top) return data;
  return data.copyWith(
    padding: data.padding.copyWith(top: top),
    viewPadding: data.viewPadding.copyWith(top: top),
  );
}

/// Puts the stand-ins in place; call before anything uses those plugins.
void setUpSailfish() {
  if (!isSailfish) return;
  FlutterSecureStoragePlatform.instance = SailfishSecrets();
  UrlLauncherPlatform.instance = SailfishUrlLauncher();
  PackageInfoPlatform.instance = SailfishPackageInfo();
}

/// The app's name and version from version.json in its bundle, which the
/// runner names; package_info's Linux code looks beside the executable.
class SailfishPackageInfo extends PackageInfoPlatform {
  SailfishPackageInfo({String? bundleDir}) : _dir = bundleDir ?? Platform.environment['MISCORD_BUNDLE_DIR'] ?? '';

  final String _dir;

  @override
  Future<PackageInfoData> getAll({String? baseUrl}) async {
    Map<String, dynamic> json = {};
    try {
      json = jsonDecode(await File('$_dir/flutter_assets/version.json').readAsString()) as Map<String, dynamic>;
    } catch (_) {}
    String field(String key) => json[key] is String ? json[key] as String : '';
    return PackageInfoData(
      appName: field('app_name'),
      packageName: field('package_name'),
      version: field('version'),
      buildNumber: field('build_number'),
      buildSignature: '',
    );
  }
}

/// Sign-in secrets in a file only this user can read, in the app's own data
/// folder (which Sailjail keeps to Miscord once it's sandboxed). Sailfish
/// Secrets would be the keyring; this is what many Sailfish apps do until then.
class SailfishSecrets extends FlutterSecureStoragePlatform {
  SailfishSecrets({Future<File> Function()? file}) : _file = file ?? _defaultFile;

  final Future<File> Function() _file;
  Map<String, String>? _cache;

  static Future<File> _defaultFile() async => File('${(await getApplicationSupportDirectory()).path}/secrets.json');

  Future<Map<String, String>> _load() async {
    final cached = _cache;
    if (cached != null) return cached;
    final file = await _file();
    var values = <String, String>{};
    if (await file.exists()) {
      try {
        values = (jsonDecode(await file.readAsString()) as Map).cast<String, String>();
      } on FormatException {
        values = {};
      }
    }
    return _cache = values;
  }

  Future<void> _save(Map<String, String> values) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.new');
    // Made private before anything is written to it.
    await temp.writeAsString('');
    await Process.run('chmod', ['600', temp.path]);
    await temp.writeAsString(jsonEncode(values), flush: true);
    await temp.rename(file.path);
  }

  @override
  Future<void> write({required String key, required String value, required Map<String, String> options}) async {
    final values = await _load();
    values[key] = value;
    await _save(values);
  }

  @override
  Future<String?> read({required String key, required Map<String, String> options}) async => (await _load())[key];

  @override
  Future<bool> containsKey({required String key, required Map<String, String> options}) async =>
      (await _load()).containsKey(key);

  @override
  Future<void> delete({required String key, required Map<String, String> options}) async {
    final values = await _load();
    if (values.remove(key) != null) await _save(values);
  }

  @override
  Future<Map<String, String>> readAll({required Map<String, String> options}) async => Map.of(await _load());

  @override
  Future<void> deleteAll({required Map<String, String> options}) async {
    final values = await _load();
    values.clear();
    await _save(values);
  }
}

/// Links open through the phone (Qt's QDesktopServices, which hands them to
/// Sailfish's browser or whichever app handles them).
class SailfishUrlLauncher extends UrlLauncherPlatform {
  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> canLaunch(String url) async => true;

  @override
  Future<bool> launch(
    String url, {
    required bool useSafariVC,
    required bool useWebView,
    required bool enableJavaScript,
    required bool enableDomStorage,
    required bool universalLinksOnly,
    required Map<String, String> headers,
    String? webOnlyWindowName,
  }) async => await sailfishChannel.invokeMethod<bool>('openUrl', url) ?? false;
}
