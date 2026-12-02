import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'rust/api/timeline_types.dart' show ExternalGif;

/// The app's KLIPY key, given to the build (`--dart-define=KLIPY_KEY=…`).
/// Without one there's no GIF search.
const klipyKey = String.fromEnvironment('KLIPY_KEY');

/// GIFs or stickers.
enum GifKind {
  gifs('gifs'),
  stickers('stickers');

  const GifKind(this.path);

  /// Its part of KLIPY's API paths.
  final String path;
}

/// A GIF or sticker found, with what to show while picking and what to send.
@immutable
class FoundGif {
  const FoundGif({
    required this.slug,
    required this.title,
    required this.preview,
    required this.previewWidth,
    required this.previewHeight,
    required this.gif,
  });

  final String slug;
  final String title;

  /// A small file for the picker's grid.
  final String preview;
  final int previewWidth;
  final int previewHeight;

  /// What's sent.
  final ExternalGif gif;
}

/// One page of results.
@immutable
class GifPage {
  const GifPage(this.items, {required this.more});

  final List<FoundGif> items;
  final bool more;
}

/// A theme to browse, as KLIPY groups them.
@immutable
class GifCategory {
  const GifCategory({required this.name, required this.query, this.preview});

  final String name;

  /// What to search for to see it.
  final String query;
  final String? preview;
}

/// Where GIFs are searched.
abstract interface class GifSearch {
  Future<GifPage> trending(GifKind kind, {int page = 1});

  Future<GifPage> search(GifKind kind, String query, {int page = 1});

  Future<List<GifCategory>> categories(GifKind kind);
}

/// KLIPY's API (docs.klipy.com). Nothing that identifies us goes with a
/// search: no user ID, no locale; only the words searched for and, as any
/// request does, the device's address.
class Klipy implements GifSearch {
  Klipy(this.key, {Future<String> Function(Uri uri)? get}) : _get = get ?? _fetch;

  final String key;
  final Future<String> Function(Uri uri) _get;

  static const perPage = 30;

  /// Leaves out what's explicit: these show up mid-conversation.
  static const contentFilter = 'medium';

  Uri _uri(String path, [Map<String, String> query = const {}]) =>
      Uri.https('api.klipy.com', '/api/v1/$key/$path', query.isEmpty ? null : query);

  static Future<String> _fetch(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(uri);
      final response = await request.close().timeout(const Duration(seconds: 15));
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) throw HttpException('KLIPY answered ${response.statusCode}', uri: uri);
      return body;
    } finally {
      client.close();
    }
  }

  Future<GifPage> _page(GifKind kind, String what, Map<String, String> query, int page) async {
    final json = jsonDecode(
      await _get(
        _uri('${kind.path}/$what', {
          ...query,
          'page': '$page',
          'per_page': '$perPage',
          'content_filter': contentFilter,
        }),
      ),
    );
    final data = (json as Map<String, Object?>)['data'] as Map<String, Object?>? ?? const {};
    final items = data['data'] as List<Object?>? ?? const [];
    return GifPage([
      for (final item in items) ?parseFoundGif(item, sticker: kind == GifKind.stickers),
    ], more: data['has_next'] == true);
  }

  @override
  Future<GifPage> trending(GifKind kind, {int page = 1}) => _page(kind, 'trending', const {}, page);

  @override
  Future<GifPage> search(GifKind kind, String query, {int page = 1}) =>
      _page(kind, 'search', {'q': query.trim()}, page);

  @override
  Future<List<GifCategory>> categories(GifKind kind) async {
    final json = jsonDecode(await _get(_uri('${kind.path}/categories')));
    final data = (json as Map<String, Object?>)['data'];
    final list = data is Map<String, Object?> ? data['categories'] as List<Object?>? ?? const [] : const [];
    return [
      for (final c in list)
        if (c case {'category': final String name, 'query': final String query})
          GifCategory(
            name: name,
            query: query,
            preview: switch (c['preview_url']) {
              final String url when url.startsWith('https://') => url,
              _ => null,
            },
          ),
    ];
  }
}

/// A file of one size and format: `{url, width, height}`.
(String, int, int)? _file(Object? sizes, String size, List<String> formats) {
  if (sizes is! Map<String, Object?>) return null;
  final files = sizes[size];
  if (files is! Map<String, Object?>) return null;
  // Formats of one size share dimensions, though not all of them say so.
  int? dimension(String key) {
    for (final f in files.values) {
      if (f is Map<String, Object?> && f[key] is num) return (f[key] as num).toInt();
    }
    return null;
  }

  for (final format in formats) {
    if (files[format] case {'url': final String url} when url.startsWith('https://')) {
      final w = dimension('width');
      final h = dimension('height');
      if (w != null && h != null && w > 0 && h > 0) return (url, w, h);
    }
  }
  return null;
}

/// One search result, unless it's an ad or something we can't show.
@visibleForTesting
FoundGif? parseFoundGif(Object? item, {required bool sticker}) {
  if (item is! Map<String, Object?>) return null;
  if (item['type'] == 'ad') return null;
  final slug = item['slug'];
  if (slug is! String) return null;
  final file = item['file'];
  // WebP moves like a GIF at a fraction of the size, and keeps a sticker's
  // transparency; the GIF is for clients that show the link.
  final preview = _file(file, 'sm', ['webp', 'gif']) ?? _file(file, 'md', ['webp', 'gif']);
  final shown = _file(file, 'md', ['webp', 'gif']) ?? _file(file, 'hd', ['webp', 'gif']);
  final link = _file(file, 'md', ['gif']) ?? _file(file, 'hd', ['gif']) ?? _file(file, 'sm', ['gif']);
  if (preview == null || shown == null || link == null) return null;
  final title = item['title'] is String ? (item['title'] as String).trim() : '';
  return FoundGif(
    slug: slug,
    title: title,
    preview: preview.$1,
    previewWidth: preview.$2,
    previewHeight: preview.$3,
    gif: ExternalGif(url: shown.$1, link: link.$1, width: shown.$2, height: shown.$3, title: title, sticker: sticker),
  );
}

/// Whether GIF search is on, a choice in Settings → Privacy, since what's
/// searched for goes to KLIPY, and GIFs others send load from it.
final gifsEnabled = ValueNotifier(true);

const _gifsKey = 'gifs_enabled';

Future<void> loadGifSettings() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    gifsEnabled.value = prefs.getBool(_gifsKey) ?? true;
  } catch (e) {
    debugPrint('gifs: $e');
  }
}

Future<void> setGifsEnabled(bool on) async {
  gifsEnabled.value = on;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_gifsKey, on);
}

/// The search the composer offers, when there is one: a key in this build
/// and GIFs turned on. Tests put their own here.
GifSearch? Function() gifSearch = () => klipyKey.isEmpty || !gifsEnabled.value ? null : _klipy;

final GifSearch _klipy = Klipy(klipyKey);
