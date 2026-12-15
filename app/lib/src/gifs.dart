import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'rust/api/timeline_types.dart' show ExternalGif;
import 'l10n.dart';

/// The app's keys for each GIF search, given to the build
/// (`--dart-define=KLIPY_KEY=…`, `GIPHY_KEY`, `GIFBOX_KEY`). A search without
/// one isn't offered; with none there's no GIF button.
const klipyKey = String.fromEnvironment('KLIPY_KEY');
const giphyKey = String.fromEnvironment('GIPHY_KEY');
const gifboxKey = String.fromEnvironment('GIFBOX_KEY');

/// Where GIFs can be searched, in the order they're preferred.
enum GifProvider {
  klipy('KLIPY'),
  giphy('GIPHY'),
  gifbox('Gifbox');

  const GifProvider(this.label);

  final String label;
}

/// Each provider's key in this build. Tests put their own here.
Map<GifProvider, String> gifKeys = {
  GifProvider.klipy: klipyKey,
  GifProvider.giphy: giphyKey,
  GifProvider.gifbox: gifboxKey,
};

/// The providers this build has a key for.
List<GifProvider> get availableGifProviders => [
  for (final p in GifProvider.values)
    if (gifKeys[p]?.isNotEmpty ?? false) p,
];

/// Whether [url] is one of the providers' media files, as the core only
/// shows those inline: KLIPY's host, and GIPHY's and Gifbox's domains.
bool isGifMedia(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https') return false;
  final host = uri.host;
  return host == 'static.klipy.com' || host.endsWith('.giphy.com') || host.endsWith('.gifbox.me');
}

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

/// A theme to browse, as the provider groups them.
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
  /// The provider's name, as it asks to be credited.
  String get name;

  /// Its credit under the picker, in its own wording.
  String get credit;

  /// Whether it has stickers as well as GIFs.
  bool get stickers;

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

  @override
  String get name => 'KLIPY';

  @override
  String get credit => words.poweredByKlipy;

  @override
  bool get stickers => true;

  Uri _uri(String path, [Map<String, String> query = const {}]) =>
      Uri.https('api.klipy.com', '/api/v1/$key/$path', query.isEmpty ? null : query);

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

/// Asks [uri] for its JSON, as text.
Future<String> _fetch(Uri uri) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final request = await client.getUrl(uri);
    final response = await request.close().timeout(const Duration(seconds: 15));
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode != 200) throw HttpException('${uri.host} answered ${response.statusCode}', uri: uri);
    return body;
  } finally {
    client.close();
  }
}

/// GIPHY's API (developers.giphy.com). As with KLIPY, only the words go with
/// a search: no user ID, no locale, no analytics pings.
class Giphy implements GifSearch {
  Giphy(this.key, {Future<String> Function(Uri uri)? get}) : _get = get ?? _fetch;

  final String key;
  final Future<String> Function(Uri uri) _get;

  static const perPage = 30;

  /// Leaves out what's explicit, as KLIPY's medium filter does.
  static const rating = 'pg-13';

  @override
  String get name => 'GIPHY';

  /// GIPHY's attribution guidelines spell it so.
  @override
  String get credit => words.poweredByGiphy;

  @override
  bool get stickers => true;

  Uri _uri(String path, Map<String, String> query) =>
      Uri.https('api.giphy.com', '/v1/$path', {'api_key': key, ...query});

  Future<GifPage> _page(GifKind kind, String what, Map<String, String> query, int page) async {
    final json = jsonDecode(
      await _get(
        _uri('${kind.path}/$what', {
          ...query,
          'limit': '$perPage',
          'offset': '${(page - 1) * perPage}',
          'rating': rating,
        }),
      ),
    );
    final map = json as Map<String, Object?>;
    final items = map['data'] as List<Object?>? ?? const [];
    final more = switch (map['pagination']) {
      {'total_count': final num total, 'count': final num count, 'offset': final num offset} => offset + count < total,
      _ => false,
    };
    return GifPage([for (final item in items) ?parseGiphyGif(item, sticker: kind == GifKind.stickers)], more: more);
  }

  @override
  Future<GifPage> trending(GifKind kind, {int page = 1}) => _page(kind, 'trending', const {}, page);

  @override
  Future<GifPage> search(GifKind kind, String query, {int page = 1}) =>
      _page(kind, 'search', {'q': query.trim()}, page);

  @override
  Future<List<GifCategory>> categories(GifKind kind) async {
    // GIPHY only groups GIFs; stickers get trending alone.
    if (kind == GifKind.stickers) return const [];
    final json = jsonDecode(await _get(_uri('gifs/categories', const {})));
    final list = (json as Map<String, Object?>)['data'] as List<Object?>? ?? const [];
    return [
      for (final c in list)
        if (c case {'name': final String name} when name.isNotEmpty)
          GifCategory(
            name: name,
            query: name,
            preview: switch (c) {
              {'gif': {'images': {'fixed_width_small': {'url': final String url}}}} when isGifMedia(url) => url,
              _ => null,
            },
          ),
    ];
  }
}

/// One of GIPHY's renditions: `{url, width, height}`, its WebP when [webp].
(String, int, int)? _rendition(Object? images, String name, {required bool webp}) {
  if (images is! Map<String, Object?>) return null;
  final r = images[name];
  if (r is! Map<String, Object?>) return null;
  // GIPHY sends sizes as strings.
  final w = int.tryParse('${r['width']}');
  final h = int.tryParse('${r['height']}');
  final url = r[webp ? 'webp' : 'url'];
  if (url is! String || !isGifMedia(url) || w == null || h == null || w <= 0 || h <= 0) return null;
  return (url, w, h);
}

/// "Happy Dance GIF by Someone" is a happy dance.
String _giphyTitle(String title) => title.replaceFirst(RegExp(r'\s+(GIF|Sticker)(\s+by\s+.*)?$'), '').trim();

/// One GIPHY result, unless it's something we can't show.
@visibleForTesting
FoundGif? parseGiphyGif(Object? item, {required bool sticker}) {
  if (item is! Map<String, Object?>) return null;
  final id = item['id'];
  if (id is! String) return null;
  final images = item['images'];
  (String, int, int)? either(String name) =>
      _rendition(images, name, webp: true) ?? _rendition(images, name, webp: false);
  final preview = either('fixed_width_small') ?? either('fixed_width');
  final shown = either('fixed_width') ?? either('downsized');
  // A GIF every client can show, under GIPHY's 2 MB downsized size.
  final link =
      _rendition(images, 'downsized', webp: false) ??
      _rendition(images, 'fixed_width', webp: false) ??
      _rendition(images, 'original', webp: false);
  if (preview == null || shown == null || link == null) return null;
  final title = item['title'] is String ? _giphyTitle(item['title'] as String) : '';
  return FoundGif(
    slug: id,
    title: title,
    preview: preview.$1,
    previewWidth: preview.$2,
    previewHeight: preview.$3,
    gif: ExternalGif(url: shown.$1, link: link.$1, width: shown.$2, height: shown.$3, title: title, sticker: sticker),
  );
}

/// Gifbox (gifbox.me), Stoat's GIF search, through its API shaped as Tenor's
/// old one (v2). Only the words go with a search. It has no stickers, and
/// pages follow a cursor, so the ones handed out are remembered.
class Gifbox implements GifSearch {
  Gifbox(this.key, {Future<String> Function(Uri uri)? get}) : _get = get ?? _fetch;

  final String key;
  final Future<String> Function(Uri uri) _get;

  static const perPage = 30;

  /// Tenor's filter for what shows mid-conversation.
  static const contentFilter = 'medium';

  /// Each list's cursor for the page after the one it's keyed by.
  final _cursors = <String, Map<int, String>>{};

  @override
  String get name => 'Gifbox';

  @override
  String get credit => words.poweredByGifbox;

  @override
  bool get stickers => false;

  Uri _uri(String path, Map<String, String> query) =>
      Uri.https('compat.gifbox.me', '/v2/$path', {'key': key, ...query});

  Future<GifPage> _page(String what, Map<String, String> query, int page) async {
    final list = '$what ${query['q'] ?? ''}';
    final cursors = _cursors[list] ??= {};
    if (page == 1) cursors.clear();
    final pos = page == 1 ? null : cursors[page - 1];
    if (page > 1 && pos == null) return const GifPage([], more: false);
    final json = jsonDecode(
      await _get(_uri(what, {...query, 'limit': '$perPage', 'contentfilter': contentFilter, 'pos': ?pos})),
    );
    final map = json as Map<String, Object?>;
    final items = map['results'] as List<Object?>? ?? const [];
    final next = map['next'];
    final more = next is String && next.isNotEmpty && next != '0';
    if (more) cursors[page] = next;
    return GifPage([for (final item in items) ?parseTenorGif(item)], more: more);
  }

  @override
  Future<GifPage> trending(GifKind kind, {int page = 1}) => _page('featured', const {}, page);

  @override
  Future<GifPage> search(GifKind kind, String query, {int page = 1}) => _page('search', {'q': query.trim()}, page);

  @override
  Future<List<GifCategory>> categories(GifKind kind) async {
    final json = jsonDecode(await _get(_uri('categories', const {'type': 'featured'})));
    final list = (json as Map<String, Object?>)['tags'] as List<Object?>? ?? const [];
    return [
      for (final c in list)
        if (c case {'searchterm': final String query} when query.isNotEmpty)
          GifCategory(
            name: switch (c['name']) {
              final String name when name.isNotEmpty => name.replaceFirst('#', ''),
              _ => query,
            },
            query: query,
            preview: switch (c['image']) {
              final String url when isGifMedia(url) => url,
              _ => null,
            },
          ),
    ];
  }
}

/// One of a Tenor-shaped result's formats: `{url, width, height}`.
(String, int, int)? _format(Object? formats, List<String> names) {
  if (formats is! Map<String, Object?>) return null;
  for (final name in names) {
    if (formats[name] case {'url': final String url, 'dims': [final num w, final num h, ...]}
        when isGifMedia(url) && w > 0 && h > 0) {
      return (url, w.toInt(), h.toInt());
    }
  }
  return null;
}

/// One result in Tenor's v2 shape, unless it's something we can't show.
@visibleForTesting
FoundGif? parseTenorGif(Object? item) {
  if (item is! Map<String, Object?>) return null;
  final id = item['id'];
  if (id is! String) return null;
  final formats = item['media_formats'];
  final preview = _format(formats, ['tinywebp', 'tinygif', 'nanowebp', 'nanogif', 'webp', 'gif']);
  final shown = _format(formats, ['webp', 'mediumgif', 'gif', 'tinywebp', 'tinygif']);
  final link = _format(formats, ['mediumgif', 'gif', 'tinygif']);
  if (preview == null || shown == null || link == null) return null;
  final title = switch ((item['title'], item['content_description'])) {
    (final String t, _) when t.trim().isNotEmpty => t.trim(),
    (_, final String d) => d.trim(),
    _ => '',
  };
  return FoundGif(
    slug: id,
    title: title,
    preview: preview.$1,
    previewWidth: preview.$2,
    previewHeight: preview.$3,
    gif: ExternalGif(url: shown.$1, link: link.$1, width: shown.$2, height: shown.$3, title: title, sticker: false),
  );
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
    if (files[format] case {'url': final String url} when isGifMedia(url)) {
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
/// searched for goes to the provider, and GIFs others send load from theirs.
final gifsEnabled = ValueNotifier(true);

/// The provider picked in Settings → Privacy, if one was; see [gifProvider].
final chosenGifProvider = ValueNotifier<GifProvider?>(null);

const _gifsKey = 'gifs_enabled';
const _providerKey = 'gif_provider';

Future<void> loadGifSettings() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    gifsEnabled.value = prefs.getBool(_gifsKey) ?? true;
    final name = prefs.getString(_providerKey);
    chosenGifProvider.value = GifProvider.values.where((p) => p.name == name).firstOrNull;
  } catch (e) {
    debugPrint('gifs: $e');
  }
}

Future<void> setGifsEnabled(bool on) async {
  gifsEnabled.value = on;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_gifsKey, on);
}

Future<void> setGifProvider(GifProvider provider) async {
  chosenGifProvider.value = provider;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_providerKey, provider.name);
}

/// Where GIFs are searched: the one picked, while this build has its key, or
/// else the first it has.
GifProvider? get gifProvider {
  final available = availableGifProviders;
  final chosen = chosenGifProvider.value;
  return chosen != null && available.contains(chosen) ? chosen : available.firstOrNull;
}

final _searches = <(GifProvider, String), GifSearch>{};

/// The search the composer offers, when there is one: a key in this build
/// and GIFs turned on. Tests put their own here.
GifSearch? Function() gifSearch = () {
  final provider = gifProvider;
  if (provider == null || !gifsEnabled.value) return null;
  final key = gifKeys[provider]!;
  return _searches[(provider, key)] ??= switch (provider) {
    GifProvider.klipy => Klipy(key),
    GifProvider.giphy => Giphy(key),
    GifProvider.gifbox => Gifbox(key),
  };
};
