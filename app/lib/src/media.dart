import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'dirs.dart';
import 'picture_formats.dart';
import 'rust/api/client.dart';
import 'rust/api/types.dart';
import 'site_keys.dart';
import 'resuming.dart';
import 'timeline/post_cards.dart' show pixivViaProxy, xViaFxTwitter;
import 'data_saver.dart';

/// Fetches image bytes for avatars, server icons and attachments.
///
/// An interface so widgets can be rendered in tests without the Rust core.
abstract class MediaLoader {
  /// An `mxc://` URI scaled to about [size] pixels square; an animated
  /// picture's thumbnail moves too when [animated].
  Future<Uint8List> thumbnail(String mxc, int size, {bool animated = false});

  /// A message attachment from its `sourceJson`; [maxSize] asks for a thumbnail.
  Future<Uint8List> attachment(String sourceJson, int? maxSize);

  /// Downloads a whole attachment, decrypted, to [path], telling
  /// [onProgress] the bytes so far and the total, when the server says.
  Future<void> save(String sourceJson, String path, {void Function(int received, int? total)? onProgress});

  /// Where a player can stream an unencrypted attachment from; null for
  /// encrypted ones.
  Future<StreamSource?> stream(String sourceJson);

  /// What the homeserver found at an `http(s)` [url], if anything.
  Future<LinkPreview?> linkPreview(String url);

  /// The card for a link to code; null for other links.
  Future<CodeCard?> codeCard(String url) async => null;

  /// The card for a link to a Bluesky or fediverse post; null for other links.
  Future<PostCard?> postCard(String url) async => null;
}

class ClientMediaLoader implements MediaLoader {
  ClientMediaLoader(this.client);

  final MiscordClient client;

  // The core hands pictures over drawable, but for HEIC, which the system
  // draws on iOS and Android.
  @override
  Future<Uint8List> thumbnail(String mxc, int size, {bool animated = false}) async => systemDrawable(
    Uint8List.fromList(await client.thumbnail(mxc: mxc, size: size, animated: animated)),
    maxSide: size * 2,
  );

  @override
  Future<Uint8List> attachment(String sourceJson, int? maxSize) async => systemDrawable(
    Uint8List.fromList(await client.attachment(sourceJson: sourceJson, maxSize: maxSize)),
    maxSide: maxSize,
  );

  @override
  Future<void> save(String sourceJson, String path, {void Function(int received, int? total)? onProgress}) async {
    if (onProgress == null) return client.saveAttachment(sourceJson: sourceJson, path: path);
    await for (final p in client.downloadAttachment(sourceJson: sourceJson, path: path)) {
      if (p.done) return;
      onProgress(p.received.toInt(), p.total?.toInt());
    }
  }

  @override
  Future<StreamSource?> stream(String sourceJson) => client.streamAttachment(sourceJson: sourceJson);

  @override
  Future<LinkPreview?> linkPreview(String url) => client.linkPreview(url: url);

  @override
  Future<CodeCard?> codeCard(String url) => client.codeCard(url: url);

  @override
  Future<PostCard?> postCard(String url) => client.postCard(url: url, keys: currentSiteKeys());
}

/// Folder for attachments downloaded to play or open in another app. They
/// may be decrypted copies of encrypted files, so it is emptied at startup
/// (see [clearMediaFiles]) rather than kept as a cache.
Future<Directory> _mediaDir() async => Directory('${(await Dirs.runtime()).path}${Platform.pathSeparator}media');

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
/// A page route that keeps [context]'s [MediaScope], or [cache]: pages
/// pushed from HomeScreen sit above it in the navigator, outside its cache,
/// and HomeScreen's own context is above it too, so it passes [cache].
MaterialPageRoute<T> mediaRoute<T>(BuildContext context, WidgetBuilder builder, {MediaCache? cache}) {
  cache ??= MediaScope.maybeOf(context);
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

/// A download under way: how much of it is done (0–1), or null while the
/// size isn't known.
@immutable
class Download {
  const Download(this.fraction);

  final double? fraction;
}

/// Decoded-image cache keyed by request. Holds [MemoryImage]s, so Flutter's
/// own image cache recognises repeats too. Failed requests are remembered
/// for the session, so a broken avatar isn't retried on every rebuild.
class MediaCache {
  MediaCache(this.loader);

  static const _capacity = 400;

  final MediaLoader loader;
  final _images = <String, Future<ImageProvider?>>{}; // insertion-ordered, so LRU

  /// Those of [_images] that have come in, to draw at once: a widget built
  /// on the future alone shows its placeholder for a frame first.
  final _loaded = <String, ImageProvider>{};

  /// [decodeTo]: the picture is decoded to fit in that many pixels square,
  /// not at whatever size the server sent (a stock thumbnail larger than
  /// asked for, or the original where it makes none).
  Future<ImageProvider?> _get(String key, Future<Uint8List> Function() fetch, {int? decodeTo}) {
    final hit = _images.remove(key);
    if (hit != null) {
      _images[key] = hit;
      return hit;
    }
    final future = fetch()
        .then<ImageProvider?>((bytes) {
          final ImageProvider image = decodeTo == null
              ? MemoryImage(bytes)
              : ResizeImage(MemoryImage(bytes), width: decodeTo, height: decodeTo, policy: ResizeImagePolicy.fit);
          if (_images.containsKey(key)) _loaded[key] = image;
          return image;
        })
        .catchError((Object e) {
          debugPrint('media $key failed: $e');
          return null;
        });
    _images[key] = future;
    if (_images.length > _capacity) {
      final oldest = _images.keys.first;
      _images.remove(oldest);
      _loaded.remove(oldest);
    }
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

  static String _thumbnailKey(String mxc, int size, bool animated) => 't:$size:${animated ? 'a:' : ''}$mxc';

  Future<ImageProvider?> thumbnail(String mxc, int size, {bool animated = false}) =>
      _get(_thumbnailKey(mxc, size, animated), () => loader.thumbnail(mxc, size, animated: animated), decodeTo: size);

  /// The thumbnail if it's already come in, else null.
  ImageProvider? loadedThumbnail(String mxc, int size, {bool animated = false}) =>
      _loaded[_thumbnailKey(mxc, size, animated)];

  /// [decodeTo]: decoded to fit in that many pixels square, for showing in
  /// a message; the viewer leaves it out, for the whole picture.
  Future<ImageProvider?> attachment(String sourceJson, int? maxSize, {int? decodeTo}) => _get(
    'a:$maxSize:${decodeTo ?? ''}:$sourceJson',
    () => loader.attachment(sourceJson, maxSize),
    decodeTo: decodeTo,
  );

  /// The whole picture's bytes, as [attachment] holds them (in a form
  /// Flutter draws): for copying, sharing or editing the one shown.
  Future<Uint8List?> attachmentBytes(String sourceJson) async => switch (await attachment(sourceJson, null)) {
    MemoryImage(:final bytes) => bytes,
    _ => null,
  };

  /// A picture from the web, whole: a GIF from the GIF search. Held in
  /// memory, as the rest are, so a GIF's frames can be counted.
  Future<ImageProvider?> network(String url) => _get('n:$url', () => _download(url));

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

  final _codeCards = <String, Future<CodeCard?>>{};

  /// A link's code card, asked for once per run (the core keeps them a
  /// while longer, and asks the forge again after).
  Future<CodeCard?> codeCard(String url) {
    final hit = _codeCards.remove(url);
    if (hit != null) return _codeCards[url] = hit;
    final future = loader.codeCard(url).catchError((Object e) {
      debugPrint('code card $url failed: $e');
      return null;
    });
    _codeCards[url] = future;
    if (_codeCards.length > _capacity) _codeCards.remove(_codeCards.keys.first);
    return future;
  }

  final _postCards = <String, Future<PostCard?>>{};

  /// A link's post card, asked for once per run, as code cards are.
  Future<PostCard?> postCard(String url) {
    // A link asked about without a key is asked again once there's one, and
    // an X post again once FxTwitter is let in or out.
    final key =
        '${imgurClientId.value != null}${redditClientId.value != null}${xViaFxTwitter.value}${pixivViaProxy.value}|$url';
    final hit = _postCards.remove(key);
    if (hit != null) return _postCards[key] = hit;
    final future = loader.postCard(url).catchError((Object e) {
      debugPrint('post card $url failed: $e');
      return null;
    });
    _postCards[key] = future;
    if (_postCards.length > _capacity) _postCards.remove(_postCards.keys.first);
    return future;
  }

  final _files = <String, Future<String>>{};

  final _downloads = <String, ValueNotifier<Download?>>{};

  /// How [sourceJson]'s download is going: null while none is.
  ValueListenable<Download?> download(String sourceJson) =>
      _downloads.putIfAbsent(sourceJson, () => ValueNotifier(null));

  /// Downloads an attachment to [path], for [download] to report on.
  Future<void> saveTo(String sourceJson, String path) async {
    final state = _downloads.putIfAbsent(sourceJson, () => ValueNotifier(null))..value = const Download(null);
    try {
      await loader.save(
        sourceJson,
        path,
        onProgress: (received, total) => state.value = Download(total == null || total <= 0 ? null : received / total),
      );
    } finally {
      state.value = null;
    }
  }

  /// A local copy of an attachment, named [filename], for playing or opening
  /// in another app. Downloaded once per run; failures aren't remembered.
  Future<String> file(String sourceJson, String filename) {
    return _files[sourceJson] ??=
        () async {
          await _cleared;
          final dir = await _mediaDir();
          final sep = Platform.pathSeparator;
          final path = '${dir.path}$sep${_fingerprint(sourceJson)}$sep${safeFilename(filename)}';
          if (!await File(path).exists()) await saveTo(sourceJson, path);
          return path;
        }().catchError((Object e) {
          _files.remove(sourceJson);
          throw e;
        });
  }
}

/// Whether animated pictures below move: avatars, icons, banners and emoji
/// rest on their first frame until something above plays them, as a
/// message does while the pointer is over it. Reduced motion keeps them
/// still regardless.
class Playing extends InheritedWidget {
  const Playing({super.key, required this.play, required super.child});

  final bool play;

  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<Playing>()?.play ?? false;

  @override
  bool updateShouldNotify(Playing oldWidget) => oldWidget.play != play;
}

/// Plays the animated pictures in [child] while the pointer is over it.
class HoverPlay extends StatefulWidget {
  const HoverPlay({super.key, required this.child});

  final Widget child;

  @override
  State<HoverPlay> createState() => _HoverPlayState();
}

class _HoverPlayState extends State<HoverPlay> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hover = true),
    onExit: (_) => setState(() => _hover = false),
    child: Playing(play: _hover || Playing.of(context), child: widget.child),
  );
}

/// An `mxc://` image filling its box, or [placeholder] while it loads, when
/// there is no URI, or when it can't be fetched. An animated one moves
/// only while [Playing].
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

  /// The picture when it was in the cache already, to draw on the first frame.
  ImageProvider? _loaded;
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
      _loaded = null;
      _key = null;
      return;
    }
    final size = MediaCache.bucket(widget.size, MediaQuery.devicePixelRatioOf(context));
    // Data saver: avatars and icons still, not their animations.
    final animated = !DataSaverScope.saving(context);
    final key = '$size:$animated:$mxc';
    if (key == _key) return;
    _key = key;
    _image = cache.thumbnail(mxc, size, animated: animated);
    _loaded = cache.loadedThumbnail(mxc, size, animated: animated);
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return widget.placeholder;
    return FutureBuilder<ImageProvider?>(
      future: image,
      initialData: _loaded,
      builder: (context, snap) {
        final provider = snap.data;
        if (provider == null) return widget.placeholder;
        // A paused image shows its first frame and stops there.
        return TickerMode(
          enabled: Playing.of(context),
          child: Image(
            image: provider,
            fit: widget.fit,
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => widget.placeholder,
          ),
        );
      },
    );
  }
}

/// The most a picture from the web may be.
const _downloadLimit = 20 * 1000 * 1000;

Future<Uint8List> _download(String url) async {
  final sink = MemoryDownload();
  await downloadResuming(Uri.parse(url), sink, limit: _downloadLimit);
  return sink.takeBytes();
}
