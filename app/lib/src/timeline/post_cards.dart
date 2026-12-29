import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../media.dart';
import '../rust/api/types.dart';
import '../site_keys.dart';
import '../theme.dart';
import '../widgets/pressable.dart';
import 'attachments.dart';
import 'message_tile.dart' show formatStamp;
import '../web_player.dart';
import '../l10n.dart';
import '../data_saver.dart';

/// Whether links to Bluesky posts get cards; links to Mastodon, PeerTube
/// and other fediverse posts; and Streamable videos: choices in Settings →
/// Privacy, since the site, or the post's own server, is asked about each one
/// straight from the device.
final blueskyPostsEnabled = ValueNotifier(true);
final fediversePostsEnabled = ValueNotifier(true);
final streamableEnabled = ValueNotifier(true);

/// Whether links to YouTube, Vimeo, TikTok, Spotify and SoundCloud get cards
/// from the site's oEmbed (a picture, the title, who made it). Those sites
/// only allow their own players: play opens them on the site, or plays the
/// site's player in place where there's a web view for it (embedPlayers).
final embedCardsEnabled = ValueNotifier(true);

/// Whether play on those cards plays the site's own player in the message,
/// where this device can (web_player.dart), rather than opening the site.
final embedPlayers = ValueNotifier(true);

/// The sites among those whose cards and players are turned off one by one,
/// while [embedCardsEnabled] leaves the rest on.
final embedSitesOff = ValueNotifier<Set<PostNetwork>>(const {});

/// The sites [embedCardsEnabled] covers, in the order Settings lists them,
/// with their names (theirs, so not translated).
const embedSites = [
  (PostNetwork.youTube, 'YouTube'),
  (PostNetwork.vimeo, 'Vimeo'),
  (PostNetwork.tikTok, 'TikTok'),
  (PostNetwork.twitch, 'Twitch'),
  (PostNetwork.medal, 'Medal'),
  (PostNetwork.spotify, 'Spotify'),
  (PostNetwork.soundCloud, 'SoundCloud'),
  (PostNetwork.bandcamp, 'Bandcamp'),
];

/// Whether links to X (Twitter) posts get cards; and whether FxTwitter, a
/// third party, is asked first, for their pictures, video and counts. X's
/// own oEmbed, asked otherwise (or when FxTwitter can't answer), only has
/// the text and who wrote it.
final xPostsEnabled = ValueNotifier(true);
final xViaFxTwitter = ValueNotifier(true);

/// Whether links to Instagram posts get cards, from Instagram's public
/// embed page; Tumblr posts, from their page; Pinterest, DeviantArt and
/// pixiv, the art sites; and game stores (Steam's, its Workshop).
final instagramPostsEnabled = ValueNotifier(true);
final tumblrPostsEnabled = ValueNotifier(true);
final artCardsEnabled = ValueNotifier(true);
final storeCardsEnabled = ValueNotifier(true);

/// Cards for apps on the app stores.
final appCardsEnabled = ValueNotifier(true);

/// Whether pixiv's pictures are shown through pixiv.re, a third party:
/// pixiv only shows them on its own pages.
final pixivViaProxy = ValueNotifier(true);

/// Whether the videos and GIFs in cards play by themselves, without sound,
/// while they're on screen (a tap gives the sound and controls); otherwise
/// nothing is fetched until play is pressed.
final cardVideosAutoplay = ValueNotifier(true);

/// Whether a card's video or GIF plays by itself, silent, and whether it
/// starts over: a store's trailers wait for play (they're adverts), videos
/// play once, and only GIFs go round. Asked for less motion ([still]),
/// none of them moves until it's pressed.
@visibleForTesting
({bool plays, bool loops}) cardPreview({
  required bool autoplay,
  required bool store,
  required PostMediaKind kind,
  bool still = false,
}) {
  final plays = autoplay && !store && !still;
  return (plays: plays, loops: plays && kind == PostMediaKind.gif);
}

const _blueskyKey = 'bluesky_posts_enabled';
const _fediverseKey = 'fediverse_posts_enabled';
const _streamableKey = 'streamable_enabled';
const _embedKey = 'embed_cards_enabled';
const _xKey = 'x_posts_enabled';
const _fxTwitterKey = 'x_via_fxtwitter';
const _autoplayKey = 'card_videos_autoplay';
const _embedPlayersKey = 'embed_players';
const _embedSitesOffKey = 'embed_sites_off';
const _instagramKey = 'instagram_posts_enabled';
const _tumblrKey = 'tumblr_posts_enabled';
const _artKey = 'art_cards_enabled';
const _storeKey = 'store_cards_enabled';
const _appKey = 'app_cards_enabled';
const _pixivProxyKey = 'pixiv_via_proxy';

Future<void> loadPostCardSettings() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    blueskyPostsEnabled.value = prefs.getBool(_blueskyKey) ?? true;
    fediversePostsEnabled.value = prefs.getBool(_fediverseKey) ?? true;
    streamableEnabled.value = prefs.getBool(_streamableKey) ?? true;
    embedCardsEnabled.value = prefs.getBool(_embedKey) ?? true;
    xPostsEnabled.value = prefs.getBool(_xKey) ?? true;
    xViaFxTwitter.value = prefs.getBool(_fxTwitterKey) ?? true;
    cardVideosAutoplay.value = prefs.getBool(_autoplayKey) ?? true;
    embedPlayers.value = prefs.getBool(_embedPlayersKey) ?? true;
    final off = prefs.getStringList(_embedSitesOffKey) ?? const [];
    embedSitesOff.value = {
      for (final (site, _) in embedSites)
        if (off.contains(site.name)) site,
    };
    instagramPostsEnabled.value = prefs.getBool(_instagramKey) ?? true;
    tumblrPostsEnabled.value = prefs.getBool(_tumblrKey) ?? true;
    artCardsEnabled.value = prefs.getBool(_artKey) ?? true;
    storeCardsEnabled.value = prefs.getBool(_storeKey) ?? true;
    appCardsEnabled.value = prefs.getBool(_appKey) ?? true;
    pixivViaProxy.value = prefs.getBool(_pixivProxyKey) ?? true;
  } catch (e) {
    debugPrint('post cards: $e');
  }
}

Future<void> setBlueskyPostsEnabled(bool on) async {
  blueskyPostsEnabled.value = on;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_blueskyKey, on);
}

Future<void> setFediversePostsEnabled(bool on) async {
  fediversePostsEnabled.value = on;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_fediverseKey, on);
}

Future<void> setStreamableEnabled(bool on) async {
  streamableEnabled.value = on;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_streamableKey, on);
}

Future<void> setEmbedCardsEnabled(bool on) async {
  embedCardsEnabled.value = on;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_embedKey, on);
}

Future<void> setEmbedSite(PostNetwork site, bool on) async {
  final off = {...embedSitesOff.value};
  on ? off.remove(site) : off.add(site);
  embedSitesOff.value = off;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setStringList(_embedSitesOffKey, [for (final s in off) s.name]);
}

Future<void> setEmbedPlayers(bool on) async {
  embedPlayers.value = on;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_embedPlayersKey, on);
}

Future<void> setXPostsEnabled(bool on) async {
  xPostsEnabled.value = on;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_xKey, on);
}

Future<void> setCardVideosAutoplay(bool on) async {
  cardVideosAutoplay.value = on;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_autoplayKey, on);
}

Future<void> setXViaFxTwitter(bool on) async {
  xViaFxTwitter.value = on;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_fxTwitterKey, on);
}

Future<void> _setBool(ValueNotifier<bool> notifier, String key, bool on) async {
  notifier.value = on;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(key, on);
}

Future<void> setInstagramPostsEnabled(bool on) => _setBool(instagramPostsEnabled, _instagramKey, on);

Future<void> setTumblrPostsEnabled(bool on) => _setBool(tumblrPostsEnabled, _tumblrKey, on);

Future<void> setArtCardsEnabled(bool on) => _setBool(artCardsEnabled, _artKey, on);

Future<void> setStoreCardsEnabled(bool on) => _setBool(storeCardsEnabled, _storeKey, on);

Future<void> setAppCardsEnabled(bool on) => _setBool(appCardsEnabled, _appKey, on);

Future<void> setPixivViaProxy(bool on) => _setBool(pixivViaProxy, _pixivProxyKey, on);

final _instagram = RegExp(
  r'^https://((www|m|d)\.)?(instagram|ddinstagram|kkinstagram)\.com/([A-Za-z0-9._]+/)?(p|reel|reels|tv)/[A-Za-z0-9_-]{1,40}/?([?#].*)?$',
  caseSensitive: false,
);
final _steam = RegExp(
  r'^https://(store\.steampowered\.com/app/\d{1,10}(/[^\s]*)?|steamcommunity\.com/(sharedfiles|workshop)/filedetails/?\?([^\s]*&)?id=\d{1,20}([&#][^\s]*)?)$',
  caseSensitive: false,
);
final _pinterest = RegExp(
  r'^https://([a-z]{2,3}\.|www\.)?pinterest\.[a-z]{2,3}(\.[a-z]{2})?/pin/[A-Za-z0-9_-]{1,40}/?([?#].*)?$',
  caseSensitive: false,
);
final _deviantArt = RegExp(
  r'^https://(((www\.)?(fx)?deviantart\.com/[A-Za-z0-9_-]{1,40})|[A-Za-z0-9_-]{1,40}\.deviantart\.com)/art/[A-Za-z0-9_-]*-\d{1,12}/?([?#].*)?$',
  caseSensitive: false,
);
final _medal = RegExp(
  r'^https://(www\.)?medal\.tv/(games/[A-Za-z0-9_-]{1,80}/)?clips?/[A-Za-z0-9_-]{1,40}(/[^\s]*)?$',
  caseSensitive: false,
);
final _twitch = RegExp(
  r'^https://(clips\.twitch\.tv/(?!embed[/?#]|embed$)[A-Za-z0-9_-]{1,100}|((www|m)\.)?twitch\.tv/([A-Za-z0-9_]{1,25}/clip/[A-Za-z0-9_-]{1,100}|videos/\d{1,20}))/?([?#].*)?$',
  caseSensitive: false,
);
final _bandcamp = RegExp(
  r'^https://(?!www\.)[A-Za-z0-9-]{1,63}\.bandcamp\.com/(album|track)/[A-Za-z0-9_-]{1,200}/?([?#].*)?$',
  caseSensitive: false,
);
final _pixiv = RegExp(
  r'^https://(www\.)?(pixiv|phixiv|ppxiv)\.net/(([a-z]{2}/)?artworks/\d{1,12}|member_illust\.php\?([^\s]*&)?illust_id=\d{1,12}[^\s]*)/?([?#].*)?$',
  caseSensitive: false,
);
final _tumblr = RegExp(
  r'^https://((www\.)?tumblr\.com/(blog/view/)?[A-Za-z0-9_-]{1,32}/\d{6,24}|[A-Za-z0-9_-]{1,63}\.tumblr\.com/post/\d{1,24})(/[^\s]*)?$',
  caseSensitive: false,
);

/// The game stores besides Steam: Epic, GOG, Xbox and the Microsoft Store,
/// PlayStation, Nintendo, Humble, itch.io and GamersGate.
final _gameStore = RegExp(
  r'^https://(store\.epicgames\.com/([a-zA-Z-]{2,8}/)?p/[a-z0-9._-]{1,120}'
  r'|(www\.)?gog\.com/([a-z]{2}/)?game/[a-z0-9._-]{1,120}'
  r'|(www\.)?xbox\.com/([a-zA-Z-]{2,8}/)?games/store/[^/\s]+/[A-Za-z0-9]{12}'
  r'|apps\.microsoft\.com/(store/)?detail/([^/\s]+/)?([A-Za-z0-9]{12}|[A-Za-z0-9]{14})'
  r'|store\.playstation\.com/([a-zA-Z-]{2,8}/)?(concept|product)/[A-Za-z0-9._-]{1,60}'
  r'|(www\.)?nintendo\.com/([a-zA-Z-]{2,8}/)?store/products/[A-Za-z0-9._-]{1,120}'
  r'|(www\.)?nintendo\.com/[a-zA-Z-]{2,8}/Games/[^\s]*-\d{1,12}\.html'
  r'|(www\.)?humblebundle\.com/(store/(?!search/?$|promo/?$|api/?$)|games/)[A-Za-z0-9._-]{1,120}'
  r'|(?!www\.)[A-Za-z0-9-]{1,63}\.itch\.io/[A-Za-z0-9._-]{1,120}'
  r'|(www\.)?gamersgate\.com/product/[A-Za-z0-9._-]{1,120}'
  r')/?([?#].*)?$',
);

final _youtube = RegExp(
  r'^https://((www|m|music)\.)?youtube\.com/(watch\?(.*&)?v=|shorts/|live/|embed/)[A-Za-z0-9_-]{11}([?&#/].*)?$|^https://youtu\.be/[A-Za-z0-9_-]{11}([?#].*)?$',
);
final _vimeo = RegExp(
  r'^https://((www|player)\.)?vimeo\.com/(video/|channels/[^/]+/|groups/[^/]+/videos/)?\d{1,20}([?#/].*)?$',
);
final _tiktok = RegExp(r'^https://((www|m)\.)?tiktok\.com/@[^/\s]+/video/\d{1,20}([?#].*)?$');

// The open-source sites that show another's posts, at its addresses on any
// server: Invidious and Piped (YouTube), ProxiTok (TikTok), Redlib (Reddit).
final _youTubeFrontEnd = RegExp(
  r'^https://[a-z0-9.-]+\.[a-z0-9-]+/watch\?(.*&)?v=[A-Za-z0-9_-]{11}([&#].*)?$',
  caseSensitive: false,
);
final _tikTokFrontEnd = RegExp(
  r'^https://[a-z0-9.-]+\.[a-z0-9-]+/@[^/\s]+/video/\d{1,24}/?([?#].*)?$',
  caseSensitive: false,
);
final _redditFrontEnd = RegExp(
  r'^https://[a-z0-9.-]+\.[a-z0-9-]+/r/[A-Za-z0-9_]+/comments/[a-z0-9]{4,12}(/[^\s]*)?$',
  caseSensitive: false,
);

/// Lemmy and PieFed (`/post/1`, `/comment/1`, PieFed's `/c/community/p/1/a-title`).
final _lemmy = RegExp(
  r'^https://[a-z0-9.-]+\.[a-z0-9-]+/((post|comment)/\d{1,24}/?|c/[^/\s]+/p/\d{1,24}(/[^\s]*)?)$',
  caseSensitive: false,
);

/// Misskey and its forks.
final _misskey = RegExp(r'^https://[a-z0-9.-]+\.[a-z0-9-]+/notes/[A-Za-z0-9]{8,32}/?$', caseSensitive: false);
final _spotify = RegExp(
  r'^https://open\.spotify\.com/(intl-[a-z-]+/)?(track|album|playlist|episode|show|artist)/[A-Za-z0-9]{10,40}([?#].*)?$',
);
final _soundcloud = RegExp(
  r'^https://((www|m)\.)?soundcloud\.com/(?!(discover|search|you|stream|upload|settings|pages|charts|messages|notifications|people|terms-of-use)/)[A-Za-z0-9_-]+/(sets/)?[A-Za-z0-9_-]+/?([?#].*)?$',
);
final _bluesky = RegExp(r'^https://[a-z0-9.-]+\.[a-z0-9-]+/profile/[A-Za-z0-9._:%-]+/post/[A-Za-z0-9._~-]+/?$');
final _fediverse = RegExp(
  r'^https://[a-z0-9.-]+\.[a-z0-9-]+/(@[^/@\s]+(@[^/\s]+)?/(\d{1,24}|statuses/[A-Za-z0-9._~-]+)|users/[^/\s]+/statuses/\d{1,24}|notice/[A-Za-z0-9._~-]+|p/[^/@\s]+/\d{1,24}|i/web/post/\d{1,24})/?$',
  caseSensitive: false,
);
final _peerTube = RegExp(
  r'^https://[a-z0-9.-]+\.[a-z0-9-]+/(w|videos/watch)/([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|[A-Za-z0-9]{20,24})/?$',
  caseSensitive: false,
);
final _reddit = RegExp(
  r'^https://((www|old|new)\.)?(reddit|rxddit|vxreddit)\.com/(r/[A-Za-z0-9_]+/)?comments/[a-z0-9]{4,12}(/[^\s]*)?$|^https://redd\.it/[a-z0-9]{4,12}/?$'
  // Share links and bare videos, which Reddit redirects to their post.
  r'|^https://(www\.)?reddit\.com/r/[A-Za-z0-9_]+/s/[A-Za-z0-9]{5,16}/?([?#].*)?$|^https://v\.redd\.it/[A-Za-z0-9]{5,16}/?$',
  caseSensitive: false,
);
final _imgur = RegExp(
  r'^https://((www|m)\.)?imgur\.com/((a|gallery)/[A-Za-z0-9-]*[A-Za-z0-9]{5,10}|(?=[A-Za-z0-9]*[A-Z0-9])[A-Za-z0-9]{5,10})/?$',
);
final _x = RegExp(
  r'^https://(((www|mobile)\.)?(x|twitter)\.com|fxtwitter\.com|fixupx\.com|vxtwitter\.com|fixvx\.com|twittpr\.com|xcancel\.com|nitter\.(net|poast\.org|privacydev\.net|space))/([A-Za-z0-9_]{1,15}/status(es)?|i/web/status)/\d{1,20}(/[^?#\s]*)?([?#].*)?$',
  caseSensitive: false,
);

/// Apps on the app stores; see the core's social_posts/apps.rs.
final _appStore = RegExp(
  r'^https://(apps\.apple\.com/([a-z]{2}/)?app/([^/\s]+/)?id\d{1,12}'
  r'|(www\.)?flathub\.org/([a-zA-Z_-]{2,8}/)?apps/(details/)?[A-Za-z0-9._-]+\.[A-Za-z0-9._-]+'
  r'|snapcraft\.io/(install/)?[a-z0-9-]{1,40}(/[a-z0-9-]+)?'
  r'|(www\.)?f-droid\.org/([a-zA-Z_-]{2,8}/)?packages/[A-Za-z0-9._]+\.[A-Za-z0-9._]+'
  r'|apt\.izzysoft\.de/fdroid/index/apk/[A-Za-z0-9._]+\.[A-Za-z0-9._]+'
  r'|formulae\.brew\.sh/(formula|cask)/[A-Za-z0-9._@+-]{1,100}'
  r'|aur\.archlinux\.org/packages/[A-Za-z0-9._@+-]{1,100}'
  r'|open-vsx\.org/extension/[A-Za-z0-9._-]{1,100}/[A-Za-z0-9._-]{1,100}'
  r'|plugins\.jetbrains\.com/([a-zA-Z_-]{2,8}/)?plugin/\d{1,9}(-[A-Za-z0-9._-]*)?'
  r')/?([?#].*)?$',
);
final _streamable = RegExp(r'^https://(www\.)?streamable\.com/((e|o)/)?[A-Za-z0-9]{3,12}/?$');

/// The network [url] links to a post on, when it's one the core makes a
/// card for (it has the last word: an address, or this machine, gets none).
PostNetwork? postLinkNetwork(String url) {
  if (_bluesky.hasMatch(url)) return PostNetwork.bluesky;
  if (_instagram.hasMatch(url)) return PostNetwork.instagram;
  if (_steam.hasMatch(url)) return PostNetwork.steam;
  if (_gameStore.hasMatch(url)) return PostNetwork.gameStore;
  if (_appStore.hasMatch(url)) return PostNetwork.appStore;
  if (_pinterest.hasMatch(url)) return PostNetwork.pinterest;
  if (_deviantArt.hasMatch(url)) return PostNetwork.deviantArt;
  if (_medal.hasMatch(url)) return PostNetwork.medal;
  if (_twitch.hasMatch(url)) return PostNetwork.twitch;
  if (_bandcamp.hasMatch(url)) return PostNetwork.bandcamp;
  if (_pixiv.hasMatch(url)) return PostNetwork.pixiv;
  if (_tumblr.hasMatch(url)) return PostNetwork.tumblr;
  if (_x.hasMatch(url)) return PostNetwork.x;
  if (_youtube.hasMatch(url)) return PostNetwork.youTube;
  if (_vimeo.hasMatch(url)) return PostNetwork.vimeo;
  if (_tiktok.hasMatch(url)) return PostNetwork.tikTok;
  if (_spotify.hasMatch(url)) return PostNetwork.spotify;
  if (_soundcloud.hasMatch(url)) return PostNetwork.soundCloud;
  if (_reddit.hasMatch(url)) return PostNetwork.reddit;
  if (_imgur.hasMatch(url)) return PostNetwork.imgur;
  if (_streamable.hasMatch(url)) return PostNetwork.streamable;
  if (_peerTube.hasMatch(url)) return PostNetwork.peerTube;
  if (_youTubeFrontEnd.hasMatch(url)) return PostNetwork.youTube;
  if (_tikTokFrontEnd.hasMatch(url)) return PostNetwork.tikTok;
  if (_redditFrontEnd.hasMatch(url)) return PostNetwork.reddit;
  if (_lemmy.hasMatch(url)) return PostNetwork.lemmy;
  if (_misskey.hasMatch(url)) return PostNetwork.misskey;
  if (_fediverse.hasMatch(url)) return PostNetwork.fediverse;
  return null;
}

/// Whether [url] is a link to a post whose network's cards are turned on.
bool wantsPostCard(String url) {
  final network = postLinkNetwork(url);
  return switch (network) {
    PostNetwork.bluesky => blueskyPostsEnabled.value,
    PostNetwork.fediverse ||
    PostNetwork.peerTube ||
    PostNetwork.lemmy ||
    PostNetwork.misskey => fediversePostsEnabled.value,
    PostNetwork.streamable => streamableEnabled.value,
    // Only with the user's own key; without one, the ordinary preview.
    PostNetwork.reddit => redditClientId.value != null,
    PostNetwork.imgur => imgurClientId.value != null,
    PostNetwork.youTube ||
    PostNetwork.vimeo ||
    PostNetwork.tikTok ||
    PostNetwork.spotify ||
    PostNetwork.soundCloud ||
    PostNetwork.medal ||
    PostNetwork.twitch ||
    PostNetwork.bandcamp => embedCardsEnabled.value && !embedSitesOff.value.contains(network),
    PostNetwork.x => xPostsEnabled.value,
    PostNetwork.instagram => instagramPostsEnabled.value,
    PostNetwork.tumblr => tumblrPostsEnabled.value,
    PostNetwork.pinterest || PostNetwork.deviantArt || PostNetwork.pixiv => artCardsEnabled.value,
    PostNetwork.steam || PostNetwork.gameStore => storeCardsEnabled.value,
    PostNetwork.appStore => appCardsEnabled.value,
    null => false,
  };
}

/// Cards for a message's links to posts, under it. A link whose post can't
/// be had shows [fallback] instead, its ordinary preview, when given.
class PostCards extends StatelessWidget {
  const PostCards({super.key, required this.urls, required this.onOpen, this.fallback});

  final List<String> urls;
  final ValueChanged<String> onOpen;
  final Widget Function(String url)? fallback;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [for (final url in urls) _CardLoader(key: ValueKey(url), url: url, onOpen: onOpen, fallback: fallback)],
  );
}

class _CardLoader extends StatefulWidget {
  const _CardLoader({super.key, required this.url, required this.onOpen, this.fallback});

  final String url;
  final ValueChanged<String> onOpen;
  final Widget Function(String url)? fallback;

  @override
  State<_CardLoader> createState() => _CardLoaderState();
}

class _CardLoaderState extends State<_CardLoader> {
  Future<PostCard?>? _card;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _card ??= MediaScope.maybeOf(context)?.postCard(widget.url);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<PostCard?>(
    future: _card,
    builder: (context, snap) => switch ((snap.connectionState, snap.data)) {
      (_, final card?) => PostCardView(card: card, onOpen: widget.onOpen),
      (ConnectionState.done, null) => widget.fallback?.call(widget.url) ?? const SizedBox.shrink(),
      // Nothing until it's here, as for link previews.
      _ => const SizedBox.shrink(),
    },
  );
}

/// One post's card, as Discord's embeds of them: who posted it, what they
/// said, its pictures and videos played in place, and how it's doing.
class PostCardView extends StatefulWidget {
  const PostCardView({super.key, required this.card, required this.onOpen});

  final PostCard card;
  final ValueChanged<String> onOpen;

  static const blueskyBlue = Color(0xFF1185FE);
  static const mastodonPurple = Color(0xFF6364FF);
  static const peerTubeOrange = Color(0xFFF1680D);
  static const streamableBlue = Color(0xFF0F90FA);
  static const redditOrange = Color(0xFFFF4500);
  static const imgurGreen = Color(0xFF1BB76E);
  static const youTubeRed = Color(0xFFFF0000);
  static const vimeoBlue = Color(0xFF1AB7EA);
  static const tikTokPink = Color(0xFFFE2C55);
  static const spotifyGreen = Color(0xFF1DB954);
  static const soundCloudOrange = Color(0xFFFF5500);

  /// X's own mark is black or white, which one of the themes would lose.
  static const xGrey = Color(0xFF71767B);
  static const lemmyGreen = Color(0xFF00BC8C);
  static const misskeyGreen = Color(0xFF86B300);
  static const instagramPink = Color(0xFFE1306C);
  static const steamBlue = Color(0xFF66C0F4);
  static const pinterestRed = Color(0xFFE60023);
  static const deviantArtGreen = Color(0xFF05CC47);
  static const medalGold = Color(0xFFFFB800);
  static const twitchPurple = Color(0xFF9146FF);
  static const bandcampTeal = Color(0xFF1DA0C3);
  static const pixivBlue = Color(0xFF0096FA);
  static const tumblrNavy = Color(0xFF5A7FA8);

  /// The stores' own colours, where one of the themes wouldn't lose them.
  static Color storeColor(String site) => switch (site) {
    'Epic Games Store' => const Color(0xFF8A8A8A),
    'GOG' => const Color(0xFF8B3FC6),
    'Xbox' => const Color(0xFF107C10),
    'Microsoft Store' => const Color(0xFF0078D4),
    'PlayStation Store' => const Color(0xFF0070D1),
    'Nintendo eShop' => const Color(0xFFE60012),
    'Humble Store' || 'Humble Bundle' => const Color(0xFFCB272C),
    'itch.io' => const Color(0xFFFA5C5C),
    'GamersGate' => const Color(0xFF1E88E5),
    'App Store' => const Color(0xFF0D96F6),
    'Flathub' => const Color(0xFF4A86CF),
    'Snap Store' => const Color(0xFFE95420),
    'F-Droid' => const Color(0xFF1976D2),
    'IzzyOnDroid' => const Color(0xFF7CB342),
    'Homebrew' => const Color(0xFFFBB040),
    'AUR' => const Color(0xFF1793D1),
    'Open VSX' => const Color(0xFFA60EE5),
    'JetBrains Marketplace' => const Color(0xFFFC801D),
    _ => const Color(0xFF66C0F4),
  };
  static const maxWidth = 520.0;

  @override
  State<PostCardView> createState() => _PostCardViewState();
}

class _PostCardViewState extends State<PostCardView> {
  /// The text behind a content warning has been opened.
  bool _textShown = false;

  /// Sensitive pictures and videos have been asked for.
  bool _mediaShown = false;

  PostCard get card => widget.card;

  void _open() => widget.onOpen(card.url);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final edge = switch (card.network) {
      PostNetwork.bluesky => PostCardView.blueskyBlue,
      PostNetwork.fediverse => PostCardView.mastodonPurple,
      PostNetwork.peerTube => PostCardView.peerTubeOrange,
      PostNetwork.streamable => PostCardView.streamableBlue,
      PostNetwork.reddit => PostCardView.redditOrange,
      PostNetwork.imgur => PostCardView.imgurGreen,
      PostNetwork.youTube => PostCardView.youTubeRed,
      PostNetwork.vimeo => PostCardView.vimeoBlue,
      PostNetwork.tikTok => PostCardView.tikTokPink,
      PostNetwork.spotify => PostCardView.spotifyGreen,
      PostNetwork.soundCloud => PostCardView.soundCloudOrange,
      PostNetwork.x => PostCardView.xGrey,
      PostNetwork.lemmy => PostCardView.lemmyGreen,
      PostNetwork.misskey => PostCardView.misskeyGreen,
      PostNetwork.instagram => PostCardView.instagramPink,
      PostNetwork.steam => PostCardView.steamBlue,
      PostNetwork.pinterest => PostCardView.pinterestRed,
      PostNetwork.deviantArt => PostCardView.deviantArtGreen,
      PostNetwork.medal => PostCardView.medalGold,
      PostNetwork.twitch => PostCardView.twitchPurple,
      PostNetwork.bandcamp => PostCardView.bandcampTeal,
      PostNetwork.pixiv => PostCardView.pixivBlue,
      PostNetwork.tumblr => PostCardView.tumblrNavy,
      PostNetwork.gameStore || PostNetwork.appStore => PostCardView.storeColor(card.site),
    };
    final title = card.title;
    final warning = card.warning;
    final showText = warning == null || _textShown;
    final footer = [card.site, if (card.createdMs case final ms?) formatStamp(context, ms)].join(' · ');
    return Container(
      constraints: const BoxConstraints(maxWidth: PostCardView.maxWidth),
      margin: const EdgeInsets.only(top: 6),
      decoration: ShapeDecoration(color: c.sidebar, shape: context.shapes.control()),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (card.authorName.isNotEmpty)
                  InkWell(
                    onTap: _open,
                    borderRadius: BorderRadius.circular(4),
                    child: Row(
                      children: [
                        _WebAvatar(url: card.authorAvatar, name: card.authorName),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: card.authorName,
                                  style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                                ),
                                TextSpan(
                                  text: '  ${card.authorHandle}',
                                  style: TextStyle(color: c.textMuted, fontSize: 13),
                                ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (card.app case final app? when title != null)
                  AppHeader(app: app, title: title, onOpen: _open)
                else if (title != null) ...[
                  if (card.authorName.isNotEmpty) const SizedBox(height: 6),
                  InkWell(
                    onTap: _open,
                    borderRadius: BorderRadius.circular(4),
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.link, fontWeight: FontWeight.w600, fontSize: 15),
                    ),
                  ),
                ],
                if (warning != null) ...[
                  const SizedBox(height: 8),
                  _WarningBar(
                    warning: warning,
                    shown: _textShown,
                    onToggle: () => setState(() => _textShown = !_textShown),
                  ),
                ],
                if (showText && card.text.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  // A video's description, under its title, is kept short.
                  if (title != null)
                    Text(
                      card.text,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.textMuted, fontSize: 13.5, height: 1.35),
                    )
                  else
                    SelectableText(card.text, style: TextStyle(color: c.text, fontSize: 14.5, height: 1.35)),
                ],
                if (showText && card.media.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _Sensitive(
                    hidden: card.sensitive && !_mediaShown,
                    onShow: () => setState(() => _mediaShown = true),
                    child: _PostMediaView(card: card, onOpenPost: _open, onOpenLink: widget.onOpen),
                  ),
                ],
                if (showText && card.quote != null) ...[const SizedBox(height: 8), _Quote(quote: card.quote!)],
                if (card.game case final game?) ...[const SizedBox(height: 10), GameDetails(game: game)],
                if (card.app case final app?) ...[const SizedBox(height: 10), AppDetails(app: app)],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (card.views case final n?) _Stat(icon: Icons.visibility_outlined, count: n),
                    if (card.replies case final n?) _Stat(icon: Icons.chat_bubble_outline_rounded, count: n),
                    if (card.reposts case final n?) _Stat(icon: Icons.repeat_rounded, count: n),
                    if (card.likes case final n?)
                      _Stat(
                        icon: switch (card.network) {
                          PostNetwork.bluesky => Icons.favorite_border_rounded,
                          PostNetwork.peerTube => Icons.thumb_up_outlined,
                          PostNetwork.reddit || PostNetwork.lemmy => Icons.arrow_upward_rounded,
                          PostNetwork.misskey => Icons.add_reaction_outlined,
                          PostNetwork.instagram ||
                          PostNetwork.tumblr ||
                          PostNetwork.pixiv => Icons.favorite_border_rounded,
                          _ => Icons.star_border_rounded,
                        },
                        count: n,
                      ),
                    Text(footer, style: TextStyle(color: c.textMuted, fontSize: 12)),
                  ],
                ),
              ],
            ),
          ),
          Positioned(left: 0, top: 0, bottom: 0, width: 4, child: ColoredBox(color: edge)),
        ],
      ),
    );
  }
}

/// "ends in 5 hours", "ends in 3 days", "ends Jan 7": when a sale ends,
/// from [now].
String saleEnds(DateTime end, DateTime now) {
  final left = end.difference(now);
  if (left.isNegative) return 'ended';
  if (left.inMinutes < 60) return 'ends in ${left.inMinutes < 1 ? 1 : left.inMinutes} min';
  if (left.inHours < 48) return words.endsInHours(left.inHours);
  if (left.inDays < 7) return 'ends in ${left.inDays} days';
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final local = end.toLocal();
  return 'ends ${months[local.month - 1]} ${local.day}${local.year != now.year ? ', ${local.year}' : ''}';
}

/// A game's store details on its card: the price, and a sale's discount and
/// end; the reviews; when it came out, who made it, where it plays; and its
/// genres.
class GameDetails extends StatelessWidget {
  const GameDetails({super.key, required this.game, this.now});

  final GameInfo game;

  /// For tests: the time sales are counted down from.
  final DateTime? now;

  /// The systems shown as icons; consoles are named.
  static const _computers = {'Windows', 'macOS', 'Linux'};

  static const saleGreen = Color(0xFF4C6B22);
  static const saleGreenText = Color(0xFFBEEE11);
  static const positiveBlue = Color(0xFF66C0F4);
  static const mixedAmber = Color(0xFFB9A074);
  static const negativeRed = Color(0xFFC35C2C);

  /// Steam's colours for how a game's reviews go, darker where the card is
  /// light.
  Color _reviewColor(int? percent, bool dark) => switch (percent) {
    null || >= 70 => dark ? positiveBlue : const Color(0xFF1A6FA8),
    >= 40 => dark ? mixedAmber : const Color(0xFF8A6D2F),
    _ => negativeRed,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final muted = TextStyle(color: c.textMuted, fontSize: 13);
    final discount = game.discountPercent;
    final price = game.price;
    final ends = game.saleEndsMs;
    final release = game.release;
    final about = [
      ?(release == null ? null : (game.comingSoon ? context.l.coming(release) : release)),
      if (game.developers.isNotEmpty) game.developers.join(', '),
    ].join(' · ');
    return Column(
      key: const ValueKey('game-details'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (price != null || game.comingSoon)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (discount != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: saleGreen, borderRadius: BorderRadius.circular(3)),
                  child: Text(
                    '-$discount%',
                    style: const TextStyle(color: saleGreenText, fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                ),
              if (game.originalPrice case final was?)
                Text(
                  was,
                  style: muted.copyWith(decoration: TextDecoration.lineThrough, decorationColor: c.textMuted),
                ),
              if (price != null)
                Text(
                  price,
                  style: TextStyle(
                    // Steam's sale green, darker where the card is light.
                    color: discount == null
                        ? c.text
                        : Theme.of(context).brightness == Brightness.dark
                        ? saleGreenText
                        : const Color(0xFF3D6B00),
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                )
              else
                Text(
                  context.l.comingSoon,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w600, fontSize: 14),
                ),
              if (discount != null && ends != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.schedule_rounded, size: 14, color: c.warning),
                    const SizedBox(width: 3),
                    Text(
                      context.l.sale(
                        saleEnds(DateTime.fromMillisecondsSinceEpoch(ends.toInt()), now ?? DateTime.now()),
                      ),
                      style: TextStyle(color: c.warning, fontSize: 13, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
            ],
          ),
        if (game.reviews case final reviews?) ...[
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: reviews,
                  style: TextStyle(
                    color: _reviewColor(game.reviewPercent, Theme.of(context).brightness == Brightness.dark),
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                if (game.reviewPercent case final p?)
                  TextSpan(
                    text: switch (game.reviewCount) {
                      final n? => '  $p% of ${compactCount(n)} reviews',
                      null => '  $p% positive',
                    },
                    style: muted,
                  )
                else if (game.reviewCount case final n?)
                  TextSpan(text: '  ${words.nRatingsCompact(n, compactCount(n))}', style: muted),
              ],
            ),
          ),
        ],
        if (about.isNotEmpty || game.platforms.isNotEmpty || game.deck != null) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (about.isNotEmpty) Text(about, style: muted),
              if (game.platforms.any((p) => !_computers.contains(p)))
                Text(game.platforms.where((p) => !_computers.contains(p)).join(' · '), style: muted),
              if (game.platforms.any(_computers.contains))
                Tooltip(
                  message: game.platforms.where(_computers.contains).join(', '),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final p in game.platforms.where(_computers.contains))
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Icon(
                            switch (p) {
                              'Windows' => Icons.window_rounded,
                              'macOS' => Icons.laptop_mac_rounded,
                              'Linux' => Icons.terminal_rounded,
                              _ => Icons.devices_rounded,
                            },
                            size: 15,
                            color: c.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
              if (game.deck case final deck?)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      switch (deck) {
                        'Verified' => Icons.check_circle_rounded,
                        'Playable' => Icons.info_rounded,
                        _ => Icons.block_rounded,
                      },
                      size: 14,
                      color: switch (deck) {
                        'Verified' => const Color(0xFF59BF40),
                        'Playable' => const Color(0xFFD7B700),
                        _ => c.textMuted,
                      },
                    ),
                    const SizedBox(width: 3),
                    Text(context.l.steamDeck(deck), style: muted),
                  ],
                ),
              if (game.metacritic case final score?)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: score >= 75
                        ? const Color(0xFF66CC33)
                        : score >= 50
                        ? const Color(0xFFFFCC33)
                        : const Color(0xFFFF0000),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text(
                    context.l.metacritic(score),
                    style: const TextStyle(color: Colors.black, fontSize: 11.5, fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
        ],
        if (game.genres.isNotEmpty || game.earlyAccess) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final g in [
                if (game.earlyAccess && !game.genres.contains('Early Access')) context.l.earlyAccess,
                ...game.genres,
              ])
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: c.hover, borderRadius: BorderRadius.circular(10)),
                  child: Text(g, style: TextStyle(color: c.textMuted, fontSize: 12)),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// 1234 → "1.2K", as the sites count them.
String compactCount(int n) {
  String short(double v, String unit) {
    final text = v >= 100 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
    return '${text.endsWith('.0') ? text.substring(0, text.length - 2) : text}$unit';
  }

  if (n >= 1000000) return short(n / 1000000, 'M');
  if (n >= 1000) return short(n / 1000, 'K');
  return '$n';
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.count});

  final IconData icon;
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: c.textMuted),
        const SizedBox(width: 4),
        Text(compactCount(count), style: TextStyle(color: c.textMuted, fontSize: 12)),
      ],
    );
  }
}

/// A profile picture from the web, or the name's first letter.
/// An app's card's top: its icon, name and who makes it.
class AppHeader extends StatelessWidget {
  const AppHeader({super.key, required this.app, required this.title, required this.onOpen});

  final AppInfo app;
  final String title;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(6),
      child: Row(
        children: [
          _WebAvatar(url: app.icon, name: title, size: 44, radius: 10),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.link, fontWeight: FontWeight.w600, fontSize: 15),
                ),
                if (app.developer case final developer?)
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          developer,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.textMuted, fontSize: 13),
                        ),
                      ),
                      if (app.verified) ...[
                        const SizedBox(width: 4),
                        Tooltip(
                          message: context.l.verifiedByTheStore,
                          child: Icon(Icons.verified_rounded, size: 14, color: c.accent),
                        ),
                      ],
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// An app's store details on its card: the price, rating and installs; its
/// version and when it came out, licence, where it runs and what it is; and
/// how to install it from a terminal, to copy.
class AppDetails extends StatefulWidget {
  const AppDetails({super.key, required this.app});

  final AppInfo app;

  @override
  State<AppDetails> createState() => _AppDetailsState();
}

class _AppDetailsState extends State<AppDetails> {
  bool _copied = false;

  Future<void> _copy(String command) async {
    await Clipboard.setData(ClipboardData(text: command));
    if (!mounted) return;
    setState(() => _copied = true);
    await Future<void>.delayed(const Duration(seconds: 2));
    if (mounted) setState(() => _copied = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final app = widget.app;
    final muted = TextStyle(color: c.textMuted, fontSize: 13);
    final rating = app.ratingTenths;
    final installs = app.installs?.toInt();
    final about = [
      if (app.version case final v?) 'Version $v',
      ?app.updated,
      ?app.license,
      ...app.platforms,
      ...app.categories,
    ].join(' · ');
    return Column(
      key: const ValueKey('app-details'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (app.price case final price?)
              Text(
                price,
                style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 14),
              ),
            if (rating != null)
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '★ ${(rating / 10).toStringAsFixed(1)}',
                      style: TextStyle(color: c.warning, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    if (app.ratingCount case final n?)
                      TextSpan(text: '  ${words.nRatingsCompact(n, compactCount(n))}', style: muted),
                  ],
                ),
              ),
            if (installs != null) Text('${compactCount(installs)} installs', style: muted),
            if (app.votes case final n?) Text(words.nVotesCompact(n, compactCount(n)), style: muted),
            if (app.ageRating case final age?)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  border: Border.all(color: c.textMuted),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Text(age, style: muted.copyWith(fontSize: 11.5)),
              ),
          ],
        ),
        if (about.isNotEmpty) ...[const SizedBox(height: 6), Text(about, style: muted)],
        if (app.install case final command?) ...[
          const SizedBox(height: 8),
          Container(
            key: const ValueKey('app-install'),
            padding: const EdgeInsets.only(left: 10),
            decoration: ShapeDecoration(color: c.chat, shape: context.shapes.control()),
            child: Row(
              children: [
                Expanded(
                  child: SelectableText(
                    command,
                    maxLines: 1,
                    style: TextStyle(color: c.text, fontFamily: 'monospace', fontSize: 12.5),
                  ),
                ),
                IconButton(
                  tooltip: _copied ? context.l.copied : context.l.copy,
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  onPressed: () => _copy(command),
                  icon: Icon(_copied ? Icons.check_rounded : Icons.content_copy_rounded, color: c.textMuted),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _WebAvatar extends StatefulWidget {
  const _WebAvatar({required this.url, required this.name, this.size = 24, this.radius});

  final String? url;
  final String name;
  final double size;

  /// A rounded square this round, as apps' icons are; round otherwise.
  final double? radius;

  @override
  State<_WebAvatar> createState() => _WebAvatarState();
}

class _WebAvatarState extends State<_WebAvatar> {
  Future<ImageProvider?>? _image;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final url = widget.url;
    if (url != null) _image ??= MediaScope.maybeOf(context)?.network(url);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final letter = Container(
      color: c.border,
      alignment: Alignment.center,
      child: Text(
        widget.name.isEmpty ? '?' : widget.name.characters.first.toUpperCase(),
        style: TextStyle(color: c.text, fontSize: widget.size / 2, fontWeight: FontWeight.w600),
      ),
    );
    final clip = switch (widget.radius) {
      final r? => (Widget child) => ClipRRect(borderRadius: BorderRadius.circular(r), child: child),
      null => (Widget child) => ClipOval(child: child),
    };
    return clip(
      SizedBox.square(
        dimension: widget.size,
        child: FutureBuilder<ImageProvider?>(
          future: _image,
          builder: (context, snap) => switch (snap.data) {
            final image? => Image(image: image, fit: BoxFit.cover, errorBuilder: (_, _, _) => letter),
            null => letter,
          },
        ),
      ),
    );
  }
}

class _WarningBar extends StatelessWidget {
  const _WarningBar({required this.warning, required this.shown, required this.onToggle});

  final String warning;
  final bool shown;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
      decoration: ShapeDecoration(color: c.chat, shape: context.shapes.control()),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, size: 16, color: c.textMuted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              warning,
              style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
            ),
          ),
          TextButton(onPressed: onToggle, child: Text(shown ? context.l.hideLabel : context.l.showLabel)),
        ],
      ),
    );
  }
}

/// Pictures and videos marked sensitive, covered until asked for: nothing
/// under the cover is fetched or played before that.
class _Sensitive extends StatelessWidget {
  const _Sensitive({required this.hidden, required this.onShow, required this.child});

  final bool hidden;
  final VoidCallback onShow;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!hidden) return child;
    final c = context.colors;
    return Container(
      height: 140,
      constraints: const BoxConstraints(maxWidth: 480),
      alignment: Alignment.center,
      decoration: ShapeDecoration(color: c.chat, shape: context.shapes.surface(8)),
      child: FilledButton.tonalIcon(
        onPressed: onShow,
        icon: const Icon(Icons.visibility_outlined, size: 18),
        label: Text(context.l.sensitiveMediaShow),
      ),
    );
  }
}

/// A post's pictures in a grid, and its videos and sounds as players.
class _PostMediaView extends StatelessWidget {
  const _PostMediaView({required this.card, required this.onOpenPost, required this.onOpenLink});

  final PostCard card;
  final VoidCallback onOpenPost;

  /// A link a site's own player would follow.
  final ValueChanged<String> onOpenLink;

  static const _maxTiles = 4;

  @override
  Widget build(BuildContext context) {
    final images = [
      for (final m in card.media)
        if (m.kind == PostMediaKind.image) m,
    ];
    final players = [
      for (final m in card.media)
        if (m.kind != PostMediaKind.image) m,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (images.length == 1)
          _Picture(
            media: images.single,
            size: fitSize(images.single.width, images.single.height, const Size(480, 360)),
            onTap: () => showPictureGallery(context, images, 0),
          )
        else if (images.isNotEmpty)
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth.clamp(0.0, 400.0);
              final tile = (width - 4) / 2;
              final shown = images.take(_maxTiles).toList();
              final more = images.length - shown.length;
              return Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (var i = 0; i < shown.length; i++)
                    _Picture(
                      media: shown[i],
                      size: Size.square(tile),
                      // The last tile says how many more there are, swiped through from it.
                      more: i == shown.length - 1 && more > 0 ? more : 0,
                      onTap: () => showPictureGallery(context, images, i),
                    ),
                ],
              );
            },
          ),
        for (final m in players)
          switch (m.kind) {
            PostMediaKind.embed => _EmbedPoster(
              key: ValueKey(m.url),
              media: m,
              site: card.site,
              onOpen: onOpenPost,
              onOpenLink: onOpenLink,
            ),
            PostMediaKind.audio => AudioAttachment(
              key: ValueKey(m.url),
              filename: m.alt ?? context.l.audio,
              link: m.url,
              onOpenLink: onOpenPost,
            ),
            _ => VideoAttachment(
              key: ValueKey(m.url),
              filename: m.alt ?? (m.kind == PostMediaKind.gif ? 'GIF' : context.l.video),
              link: m.url,
              posterUrl: m.preview,
              duration: switch (m.durationSecs) {
                final s? => Duration(seconds: s),
                null => null,
              },
              width: m.width,
              height: m.height,
              onOpenLink: onOpenPost,
              mutedPreview: cardPreview(
                autoplay: cardVideosAutoplay.value && !DataSaverScope.saving(context),
                store: card.game != null || card.app != null,
                kind: m.kind,
                still: MediaQuery.maybeDisableAnimationsOf(context) ?? false,
              ).plays,
              loopPreview: cardPreview(
                autoplay: cardVideosAutoplay.value && !DataSaverScope.saving(context),
                store: card.game != null || card.app != null,
                kind: m.kind,
                still: MediaQuery.maybeDisableAnimationsOf(context) ?? false,
              ).loops,
            ),
          },
      ],
    );
  }
}

class _Picture extends StatefulWidget {
  const _Picture({required this.media, required this.size, required this.onTap, this.more = 0});

  final PostMedia media;
  final Size size;
  final int more;
  final VoidCallback onTap;

  @override
  State<_Picture> createState() => _PictureState();
}

class _PictureState extends State<_Picture> {
  Future<ImageProvider?>? _image;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _image ??= MediaScope.maybeOf(context)?.network(widget.media.preview ?? widget.media.url);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final more = widget.more;
    final what = widget.media.kind == PostMediaKind.video ? context.l.video : context.l.picture3;
    return Pressable(
      onTap: widget.onTap,
      shape: context.shapes.surface(8),
      label: [
        switch (widget.media.alt?.trim()) {
          final alt? when alt.isNotEmpty => '$what: $alt',
          _ => what,
        },
        if (more > 0) 'and $more more',
      ].join(', '),
      child: ExcludeSemantics(
        child: Tooltip(
          message: widget.media.alt ?? '',
          waitDuration: const Duration(milliseconds: 800),
          child: GestureDetector(
            onTap: widget.onTap,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: ShapeClip(
                shape: context.shapes.surface(8),
                child: SizedBox.fromSize(
                  size: widget.size,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: c.chat),
                      FutureBuilder<ImageProvider?>(
                        future: _image,
                        builder: (context, snap) => switch (snap.data) {
                          final image? => Image(image: image, fit: BoxFit.cover, gaplessPlayback: true),
                          null => const SizedBox.shrink(),
                        },
                      ),
                      if (more > 0)
                        ColoredBox(
                          color: Colors.black54,
                          child: Center(
                            child: Text(
                              '+$more',
                              style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Quote extends StatelessWidget {
  const _Quote({required this.quote});

  final QuotedPost quote;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: ShapeDecoration(
        color: c.chat,
        shape: context.shapes.control().copyWith(side: BorderSide(color: c.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: quote.authorName,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w600, fontSize: 13),
                ),
                TextSpan(
                  text: '  ${quote.authorHandle}',
                  style: TextStyle(color: c.textMuted, fontSize: 12),
                ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (quote.text.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              quote.text,
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c.text, fontSize: 13.5),
            ),
          ],
        ],
      ),
    );
  }
}

/// A picture of a video or song that only plays in its site's own player,
/// with a play button that plays that in place where this device has a web
/// view for it (and embedPlayers is on), or opens the site.
class _EmbedPoster extends StatefulWidget {
  const _EmbedPoster({
    super.key,
    required this.media,
    required this.site,
    required this.onOpen,
    required this.onOpenLink,
  });

  final PostMedia media;
  final String site;
  final VoidCallback onOpen;
  final ValueChanged<String> onOpenLink;

  @override
  State<_EmbedPoster> createState() => _EmbedPosterState();
}

class _EmbedPosterState extends State<_EmbedPoster> {
  Future<ImageProvider?>? _image;

  /// Playing the site's player in place, and whether that can be had here.
  bool _playing = false;
  bool _inPlace = false;

  @override
  void initState() {
    super.initState();
    if (playerUrl(widget.media.url) != null) {
      const WebPages().available().then((on) {
        if (mounted && on) setState(() => _inPlace = true);
      });
    }
  }

  bool get _playsHere => _inPlace && embedPlayers.value;

  void _play() {
    if (_playsHere) {
      setState(() => _playing = true);
    } else {
      // Why the site opens instead, for the log.
      final why = playerUrl(widget.media.url) == null
          ? 'no player for this link (${Uri.tryParse(widget.media.url)?.host})'
          : !_inPlace
          ? 'no web view here'
          : 'turned off in Settings';
      debugPrint('web player: ${widget.site} opens on the site: $why');
      widget.onOpen();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final preview = widget.media.preview;
    if (preview != null) _image ??= MediaScope.maybeOf(context)?.network(preview);
  }

  final _control = WebPlayerControl();

  @override
  void dispose() {
    _control.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) => _build(context, box.maxWidth));

  Widget _build(BuildContext context, double room) {
    final c = context.colors;
    final media = widget.media;
    final size = fitWidth(fitSize(media.width, media.height, const Size(480, 320)), room);
    final player = _playing ? playerUrl(media.url) : null;
    if (player != null) {
      final playing = fitWidth(playerSize(media.url, size), room);
      final buttonStyle = TextButton.styleFrom(
        foregroundColor: c.textMuted,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      );
      return SizedBox(
        width: playing.width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ShapeClip(
              shape: context.shapes.surface(8),
              child: ColoredBox(
                color: c.chat,
                child: WebPlayer(
                  key: const ValueKey('embed-player'),
                  player: player,
                  size: playing,
                  onOpenLink: widget.onOpenLink,
                  control: _control,
                ),
              ),
            ),
            // Ours, under it: the site's own may hide its full screen in a
            // small player, or not have one a phone's web view can give.
            ListenableBuilder(
              listenable: _control,
              builder: (context, _) => Wrap(
                alignment: WrapAlignment.spaceBetween,
                children: [
                  TextButton.icon(
                    key: const ValueKey('embed-fullscreen'),
                    style: buttonStyle,
                    onPressed: _control.ready ? _control.fullscreen : null,
                    icon: const Icon(Icons.fullscreen_rounded, size: 20),
                    label: Text(context.l.fullScreen),
                  ),
                  TextButton.icon(
                    style: buttonStyle,
                    onPressed: widget.onOpen,
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: Text(context.l.openOn(widget.site)),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    final here = _playsHere;
    return Pressable(
      onTap: _play,
      shape: context.shapes.surface(8),
      child: Tooltip(
        message: here ? context.l.play : context.l.playOn(widget.site),
        waitDuration: const Duration(milliseconds: 800),
        child: GestureDetector(
          // The press is the Pressable's, to the keyboard and screen readers.
          excludeFromSemantics: true,
          onTap: _play,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: ShapeClip(
              shape: context.shapes.surface(8),
              child: SizedBox.fromSize(
                size: size,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Twitch's players come without a picture: its colours.
                    if (media.preview == null && widget.site == 'Twitch')
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF9146FF), Color(0xFF3A1C70)],
                          ),
                        ),
                      )
                    else
                      ColoredBox(color: c.chat),
                    FutureBuilder<ImageProvider?>(
                      future: _image,
                      builder: (context, snap) => switch (snap.data) {
                        final image? => Image(image: image, fit: BoxFit.cover, gaplessPlayback: true),
                        null => const SizedBox.shrink(),
                      },
                    ),
                    Center(
                      child: Container(
                        width: 56,
                        height: 56,
                        decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                        child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 34),
                      ),
                    ),
                    Positioned(
                      top: 6,
                      right: 6,
                      // Played here, the corner still opens the site.
                      child: Pressable(
                        key: const ValueKey('embed-open-site'),
                        onTap: widget.onOpen,
                        shape: const CircleBorder(),
                        child: Tooltip(
                          message: context.l.openOn(widget.site),
                          child: const DecoratedBox(
                            decoration: BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                            child: Padding(
                              padding: EdgeInsets.all(6),
                              child: Icon(Icons.open_in_new_rounded, color: Colors.white, size: 16),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (media.durationSecs case final secs?)
                      Positioned(
                        left: 8,
                        bottom: 8,
                        child: DecoratedBox(
                          decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(4)),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            child: Text(
                              formatDuration(Duration(seconds: secs)),
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A post's pictures full size, swiped through (or with the arrows, on
/// screen or the keyboard), from the [start]th.
void showPictureGallery(BuildContext context, List<PostMedia> pictures, int start) {
  final cache = MediaScope.maybeOf(context);
  showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (_) => PictureGallery(pictures: pictures, start: start, cache: cache),
  );
}

class PictureGallery extends StatefulWidget {
  const PictureGallery({super.key, required this.pictures, required this.start, this.cache});

  final List<PostMedia> pictures;
  final int start;
  final MediaCache? cache;

  @override
  State<PictureGallery> createState() => _PictureGalleryState();
}

class _PictureGalleryState extends State<PictureGallery> {
  late final _pages = PageController(initialPage: widget.start);
  late int _index = widget.start;
  final _images = <int, Future<ImageProvider?>>{};
  final _zoom = <int, TransformationController>{};

  /// The picture shown is zoomed in, so a drag moves it, not to the next.
  bool _zoomed = false;

  int get _count => widget.pictures.length;

  Future<ImageProvider?> _image(int i) =>
      _images[i] ??= widget.cache?.network(widget.pictures[i].url) ?? Future.value(null);

  TransformationController _zoomOf(int i) => _zoom[i] ??= TransformationController()
    ..addListener(() {
      final zoomed = _zoom[i]!.value.getMaxScaleOnAxis() > 1.01;
      if (i == _index && zoomed != _zoomed) setState(() => _zoomed = zoomed);
    });

  void _go(int by) {
    final to = (_index + by).clamp(0, _count - 1);
    if (to != _index) _pages.animateToPage(to, duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
  }

  void _turned(int i) {
    // The one left goes back to fitting the screen.
    _zoom[_index]?.value = Matrix4.identity();
    setState(() {
      _index = i;
      _zoomed = false;
    });
  }

  @override
  void dispose() {
    _pages.dispose();
    for (final z in _zoom.values) {
      z.dispose();
    }
    super.dispose();
  }

  Widget _arrow(IconData icon, String tooltip, VoidCallback? onPressed) => IconButton.filled(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: Colors.black54,
      foregroundColor: Colors.white,
      disabledBackgroundColor: Colors.transparent,
      disabledForegroundColor: Colors.transparent,
    ),
    icon: Icon(icon, size: 28),
  );

  @override
  Widget build(BuildContext context) {
    final alt = widget.pictures[_index].alt;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _go(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => _go(1),
      },
      child: Focus(
        autofocus: true,
        child: Stack(
          children: [
            PageView.builder(
              controller: _pages,
              itemCount: _count,
              physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
              onPageChanged: _turned,
              itemBuilder: (context, i) {
                // The ones either side are on their way.
                if (i + 1 < _count) _image(i + 1);
                if (i > 0) _image(i - 1);
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.pop(context),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 56, 24, 56),
                    child: FutureBuilder<ImageProvider?>(
                      future: _image(i),
                      builder: (context, snap) => switch (snap) {
                        AsyncSnapshot(connectionState: ConnectionState.waiting) => const Center(
                          child: CircularProgressIndicator(),
                        ),
                        AsyncSnapshot(data: final image?) => InteractiveViewer(
                          transformationController: _zoomOf(i),
                          maxScale: 8,
                          child: Center(
                            // A tap on the picture itself doesn't close it.
                            child: GestureDetector(
                              onTap: () {},
                              child: Image(image: image, semanticLabel: widget.pictures[i].alt),
                            ),
                          ),
                        ),
                        _ => Center(
                          child: Text(context.l.couldntLoadThePicture, style: TextStyle(color: Colors.white70)),
                        ),
                      },
                    ),
                  ),
                );
              },
            ),
            Positioned(
              top: 8,
              left: 16,
              right: 8,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _count > 1 ? '${_index + 1} / $_count' : '',
                      style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    tooltip: context.l.close,
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ],
              ),
            ),
            if (_count > 1) ...[
              Positioned(
                left: 8,
                top: 0,
                bottom: 0,
                child: Center(child: _arrow(Icons.chevron_left_rounded, 'Previous', _index > 0 ? () => _go(-1) : null)),
              ),
              Positioned(
                right: 8,
                top: 0,
                bottom: 0,
                child: Center(
                  child: _arrow(Icons.chevron_right_rounded, 'Next', _index < _count - 1 ? () => _go(1) : null),
                ),
              ),
            ],
            if (alt != null)
              Positioned(
                left: 24,
                right: 24,
                bottom: 12,
                child: Text(
                  alt,
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 13.5),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
