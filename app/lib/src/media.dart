import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'rust/api/client.dart';
import 'rust/api/types.dart';

/// Fetches image bytes for avatars, server icons and attachments.
///
/// An interface so widgets can be rendered in tests without the Rust core.
abstract class MediaLoader {
  /// An `mxc://` URI scaled to about [size] pixels square.
  Future<Uint8List> thumbnail(String mxc, int size);

  /// A message attachment from its `sourceJson`; [maxSize] asks for a thumbnail.
  Future<Uint8List> attachment(String sourceJson, int? maxSize);

  /// Downloads a whole attachment, decrypted, to [path].
  Future<void> save(String sourceJson, String path);

  /// What the homeserver found at an `http(s)` [url], if anything.
  Future<LinkPreview?> linkPreview(String url);
}

class ClientMediaLoader implements MediaLoader {
  ClientMediaLoader(this.client);

  final MiscordClient client;

  @override
  Future<Uint8List> thumbnail(String mxc, int size) async =>
      Uint8List.fromList(await client.thumbnail(mxc: mxc, size: size));

  @override
  Future<Uint8List> attachment(String sourceJson, int? maxSize) async =>
      Uint8List.fromList(await client.attachment(sourceJson: sourceJson, maxSize: maxSize));

  @override
  Future<void> save(String sourceJson, String path) => client.saveAttachment(sourceJson: sourceJson, path: path);

  @override
  Future<LinkPreview?> linkPreview(String url) => client.linkPreview(url: url);
}

/// Folder for attachments downloaded to play or open in another app. They
/// may be decrypted copies of encrypted files, so it is emptied at startup
/// (see [clearMediaFiles]) rather than kept as a cache.
Future<Directory> _mediaDir() async =>
    Directory('${(await getTemporaryDirectory()).path}${Platform.pathSeparator}miscord-media');

Future<void> _cleared = Future.value();

/// Deletes the files left by the last run's playing and opening.
Future<void> clearMediaFiles() => _cleared = () async {
  try {
    final dir = await _mediaDir();
    if (await dir.exists()) await dir.delete(recursive: true);
  } catch (e) {
    debugPrint('clearing media files: $e');
  }
}();

/// 64-bit FNV-1a, for stable folder names: String.hashCode may change
/// between runs. Dart ints wrap at 64 bits, as FNV wants.
String _fingerprint(String s) {
  var hash = 0xcbf29ce484222325;
  for (final byte in utf8.encode(s)) {
    hash = (hash ^ byte) * 0x100000001b3;
  }
  return hash.toUnsigned(64).toRadixString(16);
}

/// A file name that can't escape its folder.
String safeFilename(String name) {
  final cleaned = name.replaceAll(RegExp(r'[/\\:*?"<>|\x00-\x1f]'), '_').trim();
  return cleaned.isEmpty || cleaned == '.' || cleaned == '..' ? 'attachment' : cleaned;
}

/// Makes a [MediaCache] available below it. Create the cache once and keep
/// it, so scrolling back over the same avatars doesn't go back to Rust.
/// A page route that keeps [context]'s [MediaScope]: pages pushed from
/// HomeScreen sit above it in the navigator, outside its cache.
MaterialPageRoute<T> mediaRoute<T>(BuildContext context, WidgetBuilder builder) {
  final cache = MediaScope.maybeOf(context);
  return MaterialPageRoute<T>(
    builder: (page) => cache == null
        ? builder(page)
        : MediaScope(
            cache: cache,
            child: Builder(builder: builder),
          ),
  );
}

class MediaScope extends InheritedWidget {
  const MediaScope({super.key, required this.cache, required super.child});

  final MediaCache cache;

  static MediaCache? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<MediaScope>()?.cache;

  @override
  bool updateShouldNotify(MediaScope oldWidget) => oldWidget.cache != cache;
}

/// Decoded-image cache keyed by request. Holds [MemoryImage]s, so Flutter's
/// own image cache recognises repeats too. Failed requests are remembered
/// for the session, so a broken avatar isn't retried on every rebuild.
class MediaCache {
  MediaCache(this.loader);

  static const _capacity = 400;

  final MediaLoader loader;
  final _images = <String, Future<ImageProvider?>>{}; // insertion-ordered, so LRU

  Future<ImageProvider?> _get(String key, Future<Uint8List> Function() fetch) {
    final hit = _images.remove(key);
    if (hit != null) {
      _images[key] = hit;
      return hit;
    }
    final future = fetch().then<ImageProvider?>((bytes) => MemoryImage(bytes)).catchError((Object e) {
      debugPrint('media $key failed: $e');
      return null;
    });
    _images[key] = future;
    if (_images.length > _capacity) _images.remove(_images.keys.first);
    return future;
  }

  /// Rounded up to a few sizes so different avatar sizes share downloads.
  static int bucket(double logicalSize, double pixelRatio) {
    final px = logicalSize * pixelRatio;
    for (final b in const [32, 64, 96, 128, 256, 512, 800]) {
      if (px <= b) return b;
    }
    return 800;
  }

  Future<ImageProvider?> thumbnail(String mxc, int size) => _get('t:$size:$mxc', () => loader.thumbnail(mxc, size));

  Future<ImageProvider?> attachment(String sourceJson, int? maxSize) =>
      _get('a:$maxSize:$sourceJson', () => loader.attachment(sourceJson, maxSize));

  final _previews = <String, Future<LinkPreview?>>{}; // insertion-ordered, so LRU

  /// A link's preview, asked for once per run: scrolling back over a link
  /// doesn't ask the homeserver again, and neither does a failure.
  Future<LinkPreview?> linkPreview(String url) {
    final hit = _previews.remove(url);
    if (hit != null) return _previews[url] = hit;
    final future = loader.linkPreview(url).catchError((Object e) {
      debugPrint('preview $url failed: $e');
      return null;
    });
    _previews[url] = future;
    if (_previews.length > _capacity) _previews.remove(_previews.keys.first);
    return future;
  }

  final _files = <String, Future<String>>{};

  /// A local copy of an attachment, named [filename], for playing or opening
  /// in another app. Downloaded once per run; failures aren't remembered.
  Future<String> file(String sourceJson, String filename) {
    return _files[sourceJson] ??=
        () async {
          await _cleared;
          final dir = await _mediaDir();
          final sep = Platform.pathSeparator;
          final path = '${dir.path}$sep${_fingerprint(sourceJson)}$sep${safeFilename(filename)}';
          if (!await File(path).exists()) await loader.save(sourceJson, path);
          return path;
        }().catchError((Object e) {
          _files.remove(sourceJson);
          throw e;
        });
  }
}

/// An `mxc://` image filling its box, or [placeholder] while it loads, when
/// there is no URI, or when it can't be fetched.
class MxcImage extends StatefulWidget {
  const MxcImage({
    super.key,
    required this.mxc,
    required this.size,
    required this.placeholder,
    this.fit = BoxFit.cover,
  });

  final String? mxc;

  /// Logical size used to pick a thumbnail resolution.
  final double size;
  final Widget placeholder;
  final BoxFit fit;

  @override
  State<MxcImage> createState() => _MxcImageState();
}

class _MxcImageState extends State<MxcImage> {
  Future<ImageProvider?>? _image;
  String? _key;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(MxcImage old) {
    super.didUpdateWidget(old);
    if (old.mxc != widget.mxc || old.size != widget.size) _load();
  }

  void _load() {
    final mxc = widget.mxc;
    final cache = MediaScope.maybeOf(context);
    if (mxc == null || cache == null) {
      _image = null;
      _key = null;
      return;
    }
    final size = MediaCache.bucket(widget.size, MediaQuery.devicePixelRatioOf(context));
    final key = '$size:$mxc';
    if (key == _key) return;
    _key = key;
    _image = cache.thumbnail(mxc, size);
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return widget.placeholder;
    return FutureBuilder<ImageProvider?>(
      future: image,
      builder: (context, snap) {
        final provider = snap.data;
        if (provider == null) return widget.placeholder;
        return Image(
          image: provider,
          fit: widget.fit,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => widget.placeholder,
        );
      },
    );
  }
}
