import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import 'clock.dart';
import 'gifs.dart';
import 'rust/api/client.dart';
import 'rust/api/timeline_types.dart';

/// Where favourite GIFs are kept: our account data, so every device of ours
/// has them and nobody else sees them. Only each GIF's links and size, as a
/// message carrying it would.
const favouriteGifsKind = 'com.miscord.favourite_gifs';

/// The most kept; starring one more lets the oldest go.
const maxFavouriteGifs = 100;

/// GIFs and stickers starred in the picker or from a message, as Discord's
/// favourites, newest first.
class FavouriteGifs extends ChangeNotifier {
  FavouriteGifs({required Stream<String> changes, required this.write}) {
    _sub = changes.listen(_read);
  }

  /// Favourites in [client]'s account data.
  factory FavouriteGifs.of(MiscordClient client) => FavouriteGifs(
    changes: client.watchAccountSettings(kind: favouriteGifsKind),
    write: (json) => client.setAccountSettings(kind: favouriteGifsKind, json: json),
  );

  final Future<void> Function(String json) write;
  late final StreamSubscription<String> _sub;
  bool _disposed = false;

  List<ExternalGif> get gifs => _gifs;
  List<ExternalGif> _gifs = const [];

  /// Stickers or GIFs alone.
  List<ExternalGif> of({required bool stickers}) => [
    for (final g in _gifs)
      if (g.sticker == stickers) g,
  ];

  bool contains(ExternalGif gif) => _gifs.any((g) => g.url == gif.url);

  void _read(String json) {
    try {
      final list = (jsonDecode(json) as Map)['gifs'];
      _gifs = [for (final g in list is List ? list : const []) ?_fromJson(g)];
    } catch (e) {
      debugPrint('favourite GIFs unreadable: $e');
      return;
    }
    if (!_disposed) notifyListeners();
  }

  /// Stars [gif], or takes its star off.
  Future<void> toggle(ExternalGif gif) => _put(
    contains(gif)
        ? [
            for (final g in _gifs)
              if (g.url != gif.url) g,
          ]
        : [gif, ..._gifs].take(maxFavouriteGifs).toList(),
  );

  Future<void> _put(List<ExternalGif> gifs) async {
    final before = _gifs;
    _gifs = gifs;
    notifyListeners();
    try {
      await write(
        jsonEncode({
          'gifs': [for (final g in gifs) _toJson(g)],
        }),
      );
    } catch (_) {
      _gifs = before;
      if (!_disposed) notifyListeners();
      rethrow;
    }
  }

  static ExternalGif? _fromJson(Object? json) {
    if (json
        case {'url': final String url, 'link': final String link, 'width': final int width, 'height': final int height}
        when isGifMedia(url)) {
      return ExternalGif(
        url: url,
        link: link,
        width: width,
        height: height,
        title: json['title'] is String ? json['title'] as String : '',
        sticker: json['sticker'] == true,
      );
    }
    return null;
  }

  static Map<String, Object> _toJson(ExternalGif g) => {
    'url': g.url,
    'link': g.link,
    'width': g.width,
    'height': g.height,
    'title': g.title,
    'sticker': g.sticker,
    'added_at': clock().millisecondsSinceEpoch,
  };

  @override
  void dispose() {
    _disposed = true;
    _sub.cancel();
    super.dispose();
  }
}

/// Favourite GIFs, for the composer and messages below.
class FavouriteGifsScope extends InheritedNotifier<FavouriteGifs> {
  const FavouriteGifsScope({super.key, required FavouriteGifs favourites, required super.child})
    : super(notifier: favourites);

  /// Rebuilding the caller as they change; null outside one.
  static FavouriteGifs? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FavouriteGifsScope>()?.notifier;

  /// Without rebuilding the caller.
  static FavouriteGifs? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<FavouriteGifsScope>()?.notifier;
}

/// A favourite as the picker shows it.
FoundGif foundFavourite(ExternalGif gif) => FoundGif(
  slug: 'favourite:${gif.url}',
  title: gif.title,
  preview: gif.url,
  previewWidth: gif.width <= 0 ? 1 : gif.width,
  previewHeight: gif.height <= 0 ? 1 : gif.height,
  gif: gif,
);
