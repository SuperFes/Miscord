// Miscord on Sailfish OS, drawn by the runner in app/sailfish.
//
// Dart there believes it's on Linux, but none of the Linux desktop pieces
// behind our plugins are: no GTK, no desktop keyring, no libmpv, no portals.
// Each that matters gets a stand-in here, backed by the runner over the
// miscord/sailfish channel where it needs the phone.
import 'dart:async' show unawaited;
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter_secure_storage_platform_interface/flutter_secure_storage_platform_interface.dart';
import 'package:mime/mime.dart' show lookupMimeType;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import 'incoming.dart' show IncomingHub, IncomingShare;
import 'jobs.dart' show appNavigator;
import 'rust/api/types.dart';
import 'sailfish_files.dart';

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
  FileSelectorPlatform.instance = SailfishFiles(navigator: () => appNavigator.currentState);
  SharePlatform.instance = SailfishShare();
  unawaited(loadSailfishFonts());
  sailfishChannel.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'notification':
        _tapped(call.arguments);
      case 'wake':
        for (final wake in [...sailfishWakers]) {
          wake();
        }
      case 'share':
        if (call.arguments case final Map<Object?, Object?> map) {
          final share = IncomingShare.fromMap(map);
          if (!share.isEmpty) IncomingHub.instance.deliver(share);
        }
    }
    return null;
  });
  // The runner holds taps until it's told someone's listening: one that
  // started the app came before this.
  unawaited(sailfishChannel.invokeMethod<void>('listen'));
}

/// Called when the runner has woken the phone to check for messages (a
/// Nemo keepalive wake-up, every so often while Miscord is out of sight):
/// each signed-in session's sync asks the server afresh.
final sailfishWakers = <void Function()>{};

/// Whether closing Miscord leaves it running, and how often the phone
/// wakes to check: [every] null quits on closing, as the "only while open"
/// choice asks.
Future<void> sailfishBackground(Duration? every) async {
  try {
    await sailfishChannel.invokeMethod<void>('background', {'every': every?.inSeconds ?? 0});
  } catch (e) {
    debugPrint('sailfish background: $e');
  }
}

/// The runner's D-Bus name, which a tapped notification calls.
final String _busName = Platform.environment['MISCORD_DBUS_NAME'] ?? '';

/// Lipstick's hints for a notification's [actions] (its keys, `default` the
/// tap on the notification itself): each one also calls the runner over
/// D-Bus, which brings Miscord forward, or starts it when it's closed, and
/// hands the action to [onSailfishNotification]. Written as lipstick reads
/// them: service, path, interface, method, then each argument a QVariant in
/// QDataStream's form, base64.
Map<String, String> sailfishRemoteActions(List<String> actions, String payload) => {
  if (_busName.isNotEmpty)
    for (final action in actions)
      'x-nemo-remote-action-$action':
          '$_busName / app.miscord.Notifications open ${qVariantString(action)} ${qVariantString(payload)}',
};

/// A QString in a QVariant as QDataStream writes it, base64: the type (10),
/// not null, then the length in bytes and the text in UTF-16, big-endian.
String qVariantString(String text) {
  final bytes = BytesBuilder()
    ..add([0, 0, 0, 10, 0])
    ..add(_uint32(text.length * 2));
  for (final unit in text.codeUnits) {
    bytes.add([unit >> 8, unit & 0xff]);
  }
  return base64.encode(bytes.takeBytes());
}

List<int> _uint32(int n) => [n >> 24 & 0xff, n >> 16 & 0xff, n >> 8 & 0xff, n & 0xff];

/// Called with a tapped notification's action (null for the tap itself) and
/// payload. Taps that came before anyone listened wait for the first.
set onSailfishNotification(void Function(String? action, String payload)? handler) {
  _onNotification = handler;
  if (handler == null) return;
  for (final (action, payload) in _waiting) {
    handler(action, payload);
  }
  _waiting.clear();
}

void Function(String? action, String payload)? _onNotification;
final _waiting = <(String?, String)>[];

void _tapped(Object? args) {
  if (args is! Map) return;
  final action = args['action'] is String && args['action'] != 'default' ? args['action'] as String : null;
  final payload = args['payload'] is String ? args['payload'] as String : '';
  final handler = _onNotification;
  if (handler == null) {
    _waiting.add((action, payload));
  } else {
    handler(action, payload);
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

/// What's on Sailfish's clipboard to attach, as the runner reads it: copied
/// files' paths, or a copied image it saved as a PNG.
Future<({List<String> files, String? image})> sailfishClipboard() async {
  final got = await sailfishChannel.invokeMapMethod<String, Object?>('clipboardFiles') ?? const {};
  return (files: [for (final f in got['files'] as List? ?? const []) f as String], image: got['image'] as String?);
}

/// Miscord's tile in Sailfish's switcher, which the runner draws
/// (app/sailfish/runner/cover.h): a big count, a title and a few lines.
abstract final class SailfishCover {
  static const _channel = MethodChannel('miscord/cover', JSONMethodCodec());
  static String? _shown;

  static Future<void> show({required int count, required String title, List<String> lines = const []}) async {
    if (!isSailfish) return;
    final shown = jsonEncode([count, title, lines]);
    if (shown == _shown) return;
    _shown = shown;
    try {
      await _channel.invokeMethod<void>('Cover.set', {'title': title, 'lines': lines, 'count': count});
    } catch (e) {
      debugPrint('cover: $e');
    }
  }
}

/// Who and where want us, for the tile: DMs with unreads (as the badge
/// counts them, muted ones left out), then servers with mentions, then
/// rooms outside servers with mentions; [max] at most.
List<String> coverLines(ServerList list, {int max = 4}) => [
  for (final dm in list.directMessages)
    if (dm.notify != NotifyLevel.mute && (dm.unread.notifications > BigInt.zero || dm.unread.highlights > BigInt.zero))
      ?dm.name,
  for (final s in list.servers)
    if (s.unread.highlights > BigInt.zero) ?s.name,
  for (final r in list.orphans)
    if (r.unread.highlights > BigInt.zero) ?r.name,
].take(max).toList();

/// Sharing through Sailfish's own share menu, which the runner opens with
/// Sailfish.Share's ShareAction: files by their paths, or text.
class SailfishShare extends SharePlatform {
  SailfishShare({Future<Directory> Function()? temporary, this.channel = sailfishChannel})
    : _temporary = temporary ?? getTemporaryDirectory;

  final Future<Directory> Function() _temporary;
  final MethodChannel channel;

  @override
  Future<ShareResult> share(ShareParams params) async {
    final shared = await shareRequest(params);
    if (shared == null) return const ShareResult('', ShareResultStatus.unavailable);
    final opened = await channel.invokeMethod<bool>('share', shared) ?? false;
    // Sailfish doesn't say what was picked, only that its menu opened.
    return ShareResult('', opened ? ShareResultStatus.success : ShareResultStatus.unavailable);
  }

  /// What the runner's given for [params]: files as paths, a file made for
  /// each one given as bytes or to be shared under another name; otherwise
  /// the text, or the link. Null with nothing to share.
  @visibleForTesting
  Future<Map<String, Object?>?> shareRequest(ShareParams params) async {
    final files = params.files ?? const [];
    if (files.isNotEmpty) {
      final paths = <String>[];
      final types = <String?>[];
      for (final (i, file) in files.indexed) {
        final name = params.fileNameOverrides?.elementAtOrNull(i) ?? file.name;
        paths.add(await _onDisk(file, name));
        types.add(file.mimeType ?? lookupMimeType(paths.last));
      }
      return {'files': paths, 'mimeType': _commonType(types), 'title': ?params.title ?? params.subject};
    }
    final text = params.text ?? params.uri?.toString();
    if (text == null || text.isEmpty) return null;
    return {
      'text': text,
      'name': params.subject ?? params.title ?? 'Miscord',
      'mimeType': params.uri != null && params.text == null ? 'text/x-url' : 'text/plain',
      'title': ?params.title ?? params.subject,
    };
  }

  /// [file]'s path, or a copy named [name] (or written out, for bytes) in a
  /// folder of its own under the temporary folder.
  Future<String> _onDisk(XFile file, String name) async {
    final path = file.path;
    final safe = name.isEmpty ? 'file' : name.replaceAll('/', '_');
    if (path.isNotEmpty && File(path).existsSync() && path.split('/').last == safe) return path;
    final root = Directory('${(await _temporary()).path}/shared');
    // Shares older than a day are long done.
    if (root.existsSync()) {
      final dayAgo = DateTime.now().subtract(const Duration(days: 1));
      for (final old in root.listSync()) {
        if (old.statSync().modified.isBefore(dayAgo)) old.deleteSync(recursive: true);
      }
    }
    final dir = Directory('${root.path}/${DateTime.now().microsecondsSinceEpoch}')..createSync(recursive: true);
    final out = '${dir.path}/$safe';
    if (path.isNotEmpty && File(path).existsSync()) {
      await File(path).copy(out);
    } else {
      await File(out).writeAsBytes(await file.readAsBytes());
    }
    return out;
  }

  /// One type for them all, as Sailfish's menu offers by: the same type, or
  /// the same kind (image/*), or anything.
  static String _commonType(List<String?> types) {
    if (types.isEmpty || types.any((t) => t == null || t.isEmpty)) return 'application/octet-stream';
    if (types.toSet().length == 1) return types.first!;
    final kinds = {for (final t in types) t!.split('/').first};
    return kinds.length == 1 ? '${kinds.first}/*' : 'application/octet-stream';
  }
}

/// The phone's fonts behind the generic names Miscord asks for, as
/// [ChatFont] and code use. Our engine is built without fontconfig, which
/// is what turns "monospace" into a real font on Linux, so those names
/// found nothing and drew boxes: they're given the fonts Sailfish's own
/// fontconfig would have picked.
const sailfishGenericFonts = {
  'monospace': [
    'dejavu/DejaVuSansMono',
    'dejavu/DejaVuSansMono-Bold',
    'dejavu/DejaVuSansMono-Oblique',
    'dejavu/DejaVuSansMono-BoldOblique',
  ],
  'serif': [
    'dejavu/DejaVuSerif',
    'dejavu/DejaVuSerif-Bold',
    'dejavu/DejaVuSerif-Italic',
    'dejavu/DejaVuSerif-BoldItalic',
  ],
  // Sailfish's own typeface, as its apps are set in.
  'sans-serif': ['sail-sans-pro/SailSansPro-Light', 'sail-sans-pro/SailSansPro-ExtraLight'],
};

Future<void> loadSailfishFonts({String root = '/usr/share/fonts', FontLoader Function(String family)? loader}) async {
  for (final MapEntry(key: family, value: files) in sailfishGenericFonts.entries) {
    final load = (loader ?? FontLoader.new)(family);
    var any = false;
    for (final file in files) {
      final font = File('$root/$file.ttf');
      if (!font.existsSync()) continue;
      load.addFont(font.readAsBytes().then(ByteData.sublistView));
      any = true;
    }
    if (any) {
      try {
        await load.load();
      } catch (e) {
        debugPrint('fonts: $family: $e');
      }
    }
  }
}
