import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'session_store.dart' show keychainOnThisDevice;
import 'rust/api/types.dart' show SiteKeys;
import 'timeline/post_cards.dart' show pixivViaProxy, xViaFxTwitter;

/// Keys people bring for the sites that ask every app for one: with one,
/// links to that site's posts show as cards; without, they get the ordinary
/// preview. Kept in the platform keychain, as the session is.
final imgurClientId = ValueNotifier<String?>(null);
final redditClientId = ValueNotifier<String?>(null);

const _storage = FlutterSecureStorage(iOptions: keychainOnThisDevice);
const _imgurKey = 'imgur_client_id';
const _redditKey = 'reddit_client_id';

Future<void> loadSiteKeys() async {
  try {
    imgurClientId.value = _clean(await _storage.read(key: _imgurKey));
    redditClientId.value = _clean(await _storage.read(key: _redditKey));
  } catch (e) {
    debugPrint('site keys: $e');
  }
}

Future<void> setImgurClientId(String? id) => _set(imgurClientId, _imgurKey, id);

Future<void> setRedditClientId(String? id) => _set(redditClientId, _redditKey, id);

Future<void> _set(ValueNotifier<String?> notifier, String key, String? value) async {
  final clean = _clean(value);
  notifier.value = clean;
  if (clean == null) {
    await _storage.delete(key: key);
  } else {
    await _storage.write(key: key, value: clean);
  }
}

/// A pasted key, without the spaces and quotes that come along with it.
String? _clean(String? key) {
  final clean = key?.trim().replaceAll(RegExp('^["\'`]+|["\'`]+\$'), '').trim();
  return clean == null || clean.isEmpty ? null : clean;
}

/// The keys as they stand, and who may be asked about X posts, for the core.
SiteKeys currentSiteKeys() => SiteKeys(
  imgurClientId: imgurClientId.value,
  redditClientId: redditClientId.value,
  fxTwitter: xViaFxTwitter.value,
  pixivProxy: pixivViaProxy.value,
  // For the stores that price a game by country: the one the device is set to.
  country: PlatformDispatcher.instance.locale.countryCode,
);
