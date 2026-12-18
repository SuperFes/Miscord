import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/media.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/site_keys.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/message_tile.dart';
import 'package:miscord/src/timeline/post_cards.dart';

import 'screenshots/fake_client.dart';

EventEntry _message(String body) => EventEntry(
  id: const ItemId.event(r'$posts'),
  sender: '@me:x',
  timestampMs: BigInt.zero,
  isOwn: true,
  viewOnce: false,
  editable: true,
  canReply: true,
  highlighted: false,
  content: EntryContent.text(body: body, emote: false, notice: false, edited: false, emojiOnly: false),
  reactions: const [],
  sendState: const SendState.sent(),
  readBy: const [],
  playing: const [],
);

void main() {
  test('links to posts are told apart from other links', () {
    for (final url in [
      'https://bsky.app/profile/bsky.app/post/3n2opitysuc2j',
      'https://bsky.app/profile/did:plc:z72i7hdynmk6r22z27h6tvur/post/3n2opitysuc2j',
    ]) {
      expect(postLinkNetwork(url), PostNetwork.bluesky, reason: url);
    }
    for (final url in [
      'https://mastodon.social/@Mastodon/116929144390213579',
      'https://mastodon.social/@someone@example.org/1234',
      'https://example.org/users/a/statuses/99',
      'https://pleroma.example/notice/AbC123',
      'https://gts.example/@me/statuses/01HXYZ',
    ]) {
      expect(postLinkNetwork(url), PostNetwork.fediverse, reason: url);
    }
    for (final url in [
      'https://framatube.org/w/xqB8CSkHKC6BiNP245scrf',
      'https://tube.example/videos/watch/fe7accb1-c856-4589-a065-c1a0f21de334',
    ]) {
      expect(postLinkNetwork(url), PostNetwork.peerTube, reason: url);
    }
    expect(postLinkNetwork('https://streamable.com/moo'), PostNetwork.streamable);
    expect(postLinkNetwork('https://streamable.com/e/abc123'), PostNetwork.streamable);
    for (final url in [
      'https://en.wikipedia.org/w/index.php',
      'https://streamable.com/login/x',
      'https://bsky.app/profile/bsky.app',
      'http://mastodon.social/@Mastodon/1',
      'https://mastodon.social/@Mastodon',
      'https://medium.com/@someone/a-story-1a2b3c',
      'https://example.org/cat.mp4',
    ]) {
      expect(postLinkNetwork(url), isNull, reason: url);
    }
    expect(postLinkNetwork('https://www.reddit.com/r/aww/comments/1abcdef/a_cat/'), PostNetwork.reddit);
    expect(postLinkNetwork('https://redd.it/1abcdef'), PostNetwork.reddit);
    expect(postLinkNetwork('https://www.reddit.com/r/aww/s/AbCdEf1234'), PostNetwork.reddit);
    expect(postLinkNetwork('https://v.redd.it/60z6plfyqyih1'), PostNetwork.reddit);
    expect(postLinkNetwork('https://v.redd.it/60z6plfyqyih1/DASH_720.mp4'), isNull);
    expect(postLinkNetwork('https://imgur.com/AbC1234'), PostNetwork.imgur);
    expect(postLinkNetwork('https://imgur.com/gallery/a-cat-on-a-shelf-XyZ98'), PostNetwork.imgur);
    expect(postLinkNetwork('https://imgur.com/upload'), isNull);
    expect(postLinkNetwork('https://www.reddit.com/r/aww/'), isNull);
    for (final (url, network) in [
      ('https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=42', PostNetwork.youTube),
      ('https://youtu.be/dQw4w9WgXcQ', PostNetwork.youTube),
      ('https://youtube.com/shorts/aqz-KE-bpKQ', PostNetwork.youTube),
      ('https://vimeo.com/76979871', PostNetwork.vimeo),
      ('https://www.tiktok.com/@scout2015/video/6718335390845095173', PostNetwork.tikTok),
      ('https://open.spotify.com/intl-de/track/4cOdK2wGLETKBW3PvgPWqT?si=x', PostNetwork.spotify),
      ('https://soundcloud.com/forss/flickermood', PostNetwork.soundCloud),
    ]) {
      expect(postLinkNetwork(url), network, reason: url);
    }
    for (final url in [
      'https://www.youtube.com/@RickAstleyYT',
      'https://vimeo.com/staff',
      'https://soundcloud.com/discover/sets',
      'https://soundcloud.com/forss',
    ]) {
      expect(postLinkNetwork(url), isNull, reason: url);
    }
    expect(compactCount(49), '49');
    expect(compactCount(1857), '1.9K');
    expect(compactCount(12000), '12K');
    expect(compactCount(2500000), '2.5M');
  });

  testWidgets('a post shows its author, text, quote and counts; a warning hides the text until shown', (tester) async {
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: MediaScope(
            cache: MediaCache(FixtureMedia()),
            child: SingleChildScrollView(
              child: PostCards(
                urls: const [
                  'https://bsky.app/profile/kiki.example/post/3abc',
                  'https://mastodon.example/@sage/1234',
                  'https://mastodon.example/@gone/999',
                ],
                onOpen: opened.add,
                fallback: (url) => Text('preview of $url'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(PostCardView), findsNWidgets(2));
    expect(find.textContaining('@kiki.example'), findsOneWidget);
    expect(find.textContaining('not really a cat person'), findsOneWidget);
    expect(find.textContaining('Dogs are people too'), findsOneWidget);
    expect(find.text('1.9K'), findsOneWidget);
    expect(find.textContaining('Bluesky'), findsOneWidget);

    // The fediverse post's text sits behind its warning.
    expect(find.text('Film spoilers'), findsOneWidget);
    expect(find.textContaining('The spoilers are behind here'), findsNothing);
    await tester.tap(find.text('Show'));
    await tester.pump();
    expect(find.textContaining('The spoilers are behind here'), findsOneWidget);

    // A post that can't be had falls back to the link's preview.
    expect(find.text('preview of https://mastodon.example/@gone/999'), findsOneWidget);

    // The author opens the post.
    await tester.tap(find.textContaining('@kiki.example'));
    expect(opened, ['https://bsky.app/profile/kiki.example/post/3abc']);
  });

  test('a message shows cards for its links to posts instead of previews, each network unless switched off', () {
    final actions = MessageActions(
      onReact: (_, _) {},
      onReply: (_) {},
      onEdit: (_) {},
      onDelete: (_) {},
      onNeedReply: (_) {},
      roomName: (_) => null,
      linkPreviews: true,
    );
    const bsky = 'https://bsky.app/profile/bsky.app/post/3n2opitysuc2j';
    const toot = 'https://mastodon.social/@Mastodon/116929144390213579';
    final event = _message('$bsky and $toot and https://example.org/about');
    var shown = actions.previewsOf(event);
    expect(shown.posts, [bsky, toot]);
    expect(shown.urls, ['https://example.org/about']);

    blueskyPostsEnabled.value = false;
    addTearDown(() => blueskyPostsEnabled.value = true);
    shown = actions.previewsOf(event);
    expect(shown.posts, [toot]);
    expect(shown.urls, [bsky, 'https://example.org/about']);

    fediversePostsEnabled.value = false;
    addTearDown(() => fediversePostsEnabled.value = true);
    shown = actions.previewsOf(event);
    expect(shown.posts, isEmpty);
    expect(shown.urls, [bsky, toot, 'https://example.org/about']);
  });

  test('a bundled preview of a carded link goes, even under another of its addresses', () {
    final actions = MessageActions(
      onReact: (_, _) {},
      onReply: (_) {},
      onEdit: (_) {},
      onDelete: (_) {},
      onNeedReply: (_) {},
      roomName: (_) => null,
      linkPreviews: true,
      bundledPreviews: true,
    );
    // As the Discord bridge sends it: Discord's address for the video.
    const video = LinkPreview(url: 'https://www.youtube.com/watch?v=5PSjMmRoHfY', title: 'Starface');
    const page = LinkPreview(url: 'https://example.org/about', title: 'About');
    final event = EventEntry(
      id: const ItemId.event(r'$bridged'),
      sender: '@discord_1:x',
      timestampMs: BigInt.zero,
      isOwn: false,
      viewOnce: false,
      editable: false,
      canReply: true,
      highlighted: false,
      content: const EntryContent.text(
        body: 'https://youtu.be/5PSjMmRoHfY?si=abc and https://example.org/about',
        emote: false,
        notice: false,
        edited: false,
        emojiOnly: false,
      ),
      reactions: const [],
      sendState: const SendState.sent(),
      readBy: const [],
      playing: const [],
      bundledPreviews: const [video, page],
    );
    var shown = actions.previewsOf(event);
    expect(shown.posts, ['https://youtu.be/5PSjMmRoHfY?si=abc']);
    expect(shown.bundled, [page]);

    // Without the card, the bundled preview is what shows.
    embedCardsEnabled.value = false;
    addTearDown(() => embedCardsEnabled.value = true);
    shown = actions.previewsOf(event);
    expect(shown.posts, isEmpty);
    expect(shown.bundled, [video, page]);
  });

  test('Reddit and Imgur links get cards only with the user\'s own key', () {
    final actions = MessageActions(
      onReact: (_, _) {},
      onReply: (_) {},
      onEdit: (_) {},
      onDelete: (_) {},
      onNeedReply: (_) {},
      roomName: (_) => null,
      linkPreviews: true,
    );
    const reddit = 'https://www.reddit.com/r/aww/comments/1abcdef/a_cat/';
    const imgur = 'https://imgur.com/a/XyZ98';
    final event = _message('$reddit $imgur');
    var shown = actions.previewsOf(event);
    expect(shown.posts, isEmpty);
    expect(shown.urls, [reddit, imgur]);

    redditClientId.value = 'abc';
    imgurClientId.value = 'def';
    addTearDown(() => redditClientId.value = imgurClientId.value = null);
    shown = actions.previewsOf(event);
    expect(shown.posts, [reddit, imgur]);
    expect(shown.urls, isEmpty);
  });

  test('YouTube and the other players\' links get cards unless switched off', () {
    final actions = MessageActions(
      onReact: (_, _) {},
      onReply: (_) {},
      onEdit: (_) {},
      onDelete: (_) {},
      onNeedReply: (_) {},
      roomName: (_) => null,
      linkPreviews: true,
    );
    const youtube = 'https://youtu.be/dQw4w9WgXcQ';
    final event = _message('watch $youtube');
    expect(actions.previewsOf(event).posts, [youtube]);
    embedCardsEnabled.value = false;
    addTearDown(() => embedCardsEnabled.value = true);
    final shown = actions.previewsOf(event);
    expect(shown.posts, isEmpty);
    expect(shown.urls, [youtube]);
  });

  test('one site can be switched off and the others keep their cards', () async {
    SharedPreferences.setMockInitialValues({});
    const youtube = 'https://youtu.be/dQw4w9WgXcQ';
    const spotify = 'https://open.spotify.com/track/4uLU6hMCjMI75M1A2tKUQC';
    addTearDown(() => embedSitesOff.value = const {});
    await setEmbedSite(PostNetwork.youTube, false);
    expect(wantsPostCard(youtube), isFalse);
    expect(wantsPostCard(spotify), isTrue);

    // Kept across runs, and on again when turned back on.
    embedSitesOff.value = const {};
    await loadPostCardSettings();
    expect(embedSitesOff.value, {PostNetwork.youTube});
    await setEmbedSite(PostNetwork.youTube, true);
    expect(wantsPostCard(youtube), isTrue);
    await loadPostCardSettings();
    expect(embedSitesOff.value, isEmpty);
  });

  test('X posts get text cards unless switched off', () {
    for (final url in [
      'https://x.com/jack/status/20',
      'https://twitter.com/NASA/status/1856750476430725455/photo/1?s=20',
      'https://mobile.x.com/i/web/status/123',
    ]) {
      expect(postLinkNetwork(url), PostNetwork.x, reason: url);
    }
    for (final url in ['https://x.com/jack', 'https://x.com/jack/status/abc', 'http://x.com/jack/status/20']) {
      expect(postLinkNetwork(url), isNull, reason: url);
    }
    final actions = MessageActions(
      onReact: (_, _) {},
      onReply: (_) {},
      onEdit: (_) {},
      onDelete: (_) {},
      onNeedReply: (_) {},
      roomName: (_) => null,
      linkPreviews: true,
    );
    const post = 'https://x.com/jack/status/20';
    final event = _message('the first one $post');
    expect(actions.previewsOf(event).posts, [post]);
    xPostsEnabled.value = false;
    addTearDown(() => xPostsEnabled.value = true);
    final shown = actions.previewsOf(event);
    expect(shown.posts, isEmpty);
    expect(shown.urls, [post]);
  });

  test('FxTwitter is asked about X posts unless switched off', () {
    expect(currentSiteKeys().fxTwitter, isTrue);
    xViaFxTwitter.value = false;
    addTearDown(() => xViaFxTwitter.value = true);
    expect(currentSiteKeys().fxTwitter, isFalse);
  });

  test('open-source networks get cards, and the open-source sites that show another\'s posts get that post\'s', () {
    for (final (url, network) in [
      ('https://lemmy.world/post/55147696', PostNetwork.lemmy),
      ('https://lemmy.world/comment/11305203', PostNetwork.lemmy),
      ('https://piefed.example/c/memes@lemmy.world/p/1102522/ha', PostNetwork.lemmy),
      ('https://misskey.io/notes/auaopvdp7gs802a1', PostNetwork.misskey),
      ('https://pixelfed.social/p/Laszlo/1033661198965978088', PostNetwork.fediverse),
      ('https://pixelfed.social/i/web/post/1033661198965978088', PostNetwork.fediverse),
      ('https://xcancel.com/jack/status/20#m', PostNetwork.x),
      ('https://fixupx.com/jack/status/20', PostNetwork.x),
      ('https://yewtu.be/watch?v=dQw4w9WgXcQ&t=5', PostNetwork.youTube),
      ('https://piped.example/watch?v=dQw4w9WgXcQ', PostNetwork.youTube),
      ('https://proxitok.example/@scout2015/video/6718335390845095173', PostNetwork.tikTok),
      ('https://redlib.example/r/aww/comments/1abcdef/a_cat/', PostNetwork.reddit),
      ('https://rxddit.com/r/aww/comments/1abcdef/a_cat/', PostNetwork.reddit),
      ('https://deer.social/profile/bsky.app/post/3n2opitysuc2j', PostNetwork.bluesky),
    ]) {
      expect(postLinkNetwork(url), network, reason: url);
    }
    for (final url in [
      'https://yewtu.be/watch?v=short',
      'https://lemmy.world/post/abc',
      'https://misskey.io/notes/a',
      'https://pixelfed.social/p/@me/1',
    ]) {
      expect(postLinkNetwork(url), isNull, reason: url);
    }
    // Lemmy, Misskey and Pixelfed come under the fediverse's switch.
    expect(wantsPostCard('https://lemmy.world/post/1'), isTrue);
    fediversePostsEnabled.value = false;
    addTearDown(() => fediversePostsEnabled.value = true);
    expect(wantsPostCard('https://lemmy.world/post/1'), isFalse);
    expect(wantsPostCard('https://misskey.io/notes/auaopvdp7gs802a1'), isFalse);
    expect(wantsPostCard('https://yewtu.be/watch?v=dQw4w9WgXcQ'), isTrue);
  });

  testWidgets('a post\'s pictures are swiped through, or gone through with the arrows', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const pictures = [
      PostMedia(kind: PostMediaKind.image, url: 'https://cdn.example/one.jpg', alt: 'The first'),
      PostMedia(kind: PostMediaKind.image, url: 'https://cdn.example/two.jpg', alt: 'The second'),
      PostMedia(kind: PostMediaKind.image, url: 'https://cdn.example/three.jpg'),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(onPressed: () => showPictureGallery(context, pictures, 1), child: const Text('open')),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.text('The second'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous'));
    await tester.pumpAndSettle();
    expect(find.text('1 / 3'), findsOneWidget);
    expect(find.text('The first'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(find.text('3 / 3'), findsOneWidget);

    await tester.fling(find.byType(PageView), const Offset(600, 0), 2000);
    await tester.pumpAndSettle();
    expect(find.text('2 / 3'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(PictureGallery), findsNothing);
  });

  test('Instagram, Steam, art, clip, Bandcamp and Tumblr links get cards, each kind unless switched off', () {
    const links = {
      'https://www.instagram.com/p/BsOGulcndj-/?utm_source=ig_web_copy_link': PostNetwork.instagram,
      'https://instagram.com/reel/DgvENhohMuK/': PostNetwork.instagram,
      'https://www.ddinstagram.com/someone/p/Abc_12/': PostNetwork.instagram,
      'https://store.steampowered.com/app/1145360/Hades/': PostNetwork.steam,
      'https://steamcommunity.com/sharedfiles/filedetails/?id=2503622437': PostNetwork.steam,
      'https://www.pinterest.co.uk/pin/99360735500167749/': PostNetwork.pinterest,
      'https://de.pinterest.com/pin/1/': PostNetwork.pinterest,
      'https://www.deviantart.com/relhom/art/Flourish-1360476946': PostNetwork.deviantArt,
      'https://relhom.deviantart.com/art/Flourish-1360476946': PostNetwork.deviantArt,
      'https://medal.tv/games/valorant/clips/o2sfmH8b27G6h9Fgc/xyz?invite=1': PostNetwork.medal,
      'https://medal.tv/clips/o2sfmH8b27G6h9Fgc': PostNetwork.medal,
      'https://clips.twitch.tv/AwkwardHelplessSalamander-abc': PostNetwork.twitch,
      'https://www.twitch.tv/twitch/clip/AwkwardHelplessSalamander-abc': PostNetwork.twitch,
      'https://www.twitch.tv/videos/123456': PostNetwork.twitch,
      'https://c418.bandcamp.com/album/minecraft-volume-alpha': PostNetwork.bandcamp,
      'https://www.pixiv.net/en/artworks/153120524': PostNetwork.pixiv,
      'https://www.pixiv.net/member_illust.php?mode=medium&illust_id=42': PostNetwork.pixiv,
      'https://www.tumblr.com/staff/832577330595643392/a-title': PostNetwork.tumblr,
      'https://staff.tumblr.com/post/832577330595643392': PostNetwork.tumblr,
    };
    for (final MapEntry(key: url, value: network) in links.entries) {
      expect(postLinkNetwork(url), network, reason: url);
      expect(wantsPostCard(url), isTrue, reason: url);
    }
    for (final url in [
      'https://www.instagram.com/someone/',
      'https://www.pinterest.com/kentbrew/',
      'https://www.deviantart.com/relhom/art/Flourish',
      'https://www.twitch.tv/somechannel',
      'https://clips.twitch.tv/embed',
      'https://bandcamp.com/discover',
      'https://store.steampowered.com/search/?term=hades',
    ]) {
      expect(postLinkNetwork(url), isNull, reason: url);
    }
    final switches = <ValueNotifier<bool>, List<String>>{
      instagramPostsEnabled: ['https://instagram.com/reel/DgvENhohMuK/'],
      storeCardsEnabled: ['https://store.steampowered.com/app/1145360/Hades/'],
      artCardsEnabled: ['https://de.pinterest.com/pin/1/', 'https://www.pixiv.net/en/artworks/1'],
      tumblrPostsEnabled: ['https://staff.tumblr.com/post/832577330595643392'],
      embedCardsEnabled: ['https://clips.twitch.tv/Slug', 'https://medal.tv/clips/o2sfmH8b27G6h9Fgc'],
    };
    for (final MapEntry(key: on, value: urls) in switches.entries) {
      on.value = false;
      for (final url in urls) {
        expect(wantsPostCard(url), isFalse, reason: url);
      }
      on.value = true;
    }
  });

  test('links to games on the other stores get cards unless switched off', () {
    for (final url in [
      'https://store.epicgames.com/en-US/p/cyberpunk-2077',
      'https://www.gog.com/en/game/the_witcher_3_wild_hunt',
      'https://www.xbox.com/en-US/games/store/ark-survival-ascended/9P33VJGVPHVP',
      'https://apps.microsoft.com/detail/9NBLGGH4R32N?hl=en',
      'https://store.playstation.com/en-us/concept/10001080',
      'https://www.nintendo.com/us/store/products/hades-ii-switch/',
      'https://www.nintendo.com/en-gb/Games/Nintendo-Switch-download-software/Hades-1821819.html',
      'https://www.humblebundle.com/store/hollow-knight',
      'https://www.humblebundle.com/games/award-nomination-bundle-2026',
      'https://turkraftgames.itch.io/trench-engr',
      'https://www.gamersgate.com/product/airship-climber/',
    ]) {
      expect(postLinkNetwork(url), PostNetwork.gameStore, reason: url);
      expect(wantsPostCard(url), isTrue, reason: url);
    }
    for (final url in [
      'https://www.humblebundle.com/store/search',
      'https://itch.io/games',
      'https://www.gog.com/en/games',
    ]) {
      expect(postLinkNetwork(url), isNull, reason: url);
    }
    storeCardsEnabled.value = false;
    addTearDown(() => storeCardsEnabled.value = true);
    expect(wantsPostCard('https://www.gog.com/en/game/hades'), isFalse);
  });

  test('links to apps on the app stores get cards unless switched off', () {
    for (final url in [
      'https://apps.apple.com/us/app/whatsapp-messenger/id310633997',
      'https://flathub.org/apps/org.mozilla.firefox',
      'https://flathub.org/en/apps/org.gimp.GIMP',
      'https://snapcraft.io/vlc',
      'https://f-droid.org/en/packages/org.fdroid.fdroid/',
      'https://apt.izzysoft.de/fdroid/index/apk/in.sunilpaulmathew.izzyondroid',
      'https://formulae.brew.sh/formula/wget',
      'https://formulae.brew.sh/cask/firefox',
      'https://aur.archlinux.org/packages/yay',
      'https://open-vsx.org/extension/redhat/java',
      'https://plugins.jetbrains.com/plugin/164-ideavim',
    ]) {
      expect(postLinkNetwork(url), PostNetwork.appStore, reason: url);
      expect(wantsPostCard(url), isTrue, reason: url);
    }
    // The Microsoft Store's apps come with the game stores.
    expect(postLinkNetwork('https://apps.microsoft.com/detail/XP89DCGQ3K6VLD'), PostNetwork.gameStore);
    expect(postLinkNetwork('https://apps.microsoft.com/store/detail/netflix/9WZDNCRFJ3TJ'), PostNetwork.gameStore);
    expect(postLinkNetwork('https://flathub.org/apps'), isNull);
    appCardsEnabled.value = false;
    addTearDown(() => appCardsEnabled.value = true);
    expect(wantsPostCard('https://snapcraft.io/vlc'), isFalse);
  });

  testWidgets('an app shows its price, rating, version and how to install it', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: AppDetails(
            app: AppInfo(
              developer: 'Mozilla',
              verified: true,
              version: '162.0',
              updated: 'Dec 2, 2026',
              price: 'Free',
              ratingTenths: 47,
              ratingCount: 1200,
              installs: BigInt.from(12820561),
              license: 'MPL-2.0',
              categories: const ['Network'],
              platforms: const [],
              install: 'flatpak install flathub org.mozilla.firefox',
              ageRating: '12+',
            ),
          ),
        ),
      ),
    );
    expect(find.text('Free'), findsOneWidget);
    expect(find.textContaining('★ 4.7'), findsOneWidget);
    expect(find.textContaining('1.2K ratings'), findsOneWidget);
    expect(find.text('12.8M installs'), findsOneWidget);
    expect(find.text('12+'), findsOneWidget);
    expect(find.text('Version 162.0 · Dec 2, 2026 · MPL-2.0 · Network'), findsOneWidget);
    await tester.tap(find.byTooltip('Copy'));
    await tester.pump();
    expect(copied, ['flatpak install flathub org.mozilla.firefox']);
    expect(find.byTooltip('Copied'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  test('the stores are told the device\'s country', () {
    expect(currentSiteKeys().country, 'US');
  });

  test('pixiv.re is asked for pixiv\'s pictures unless switched off', () {
    expect(currentSiteKeys().pixivProxy, isTrue);
    pixivViaProxy.value = false;
    addTearDown(() => pixivViaProxy.value = true);
    expect(currentSiteKeys().pixivProxy, isFalse);
  });

  test('a sale counts down to its end', () {
    final now = DateTime(2026, 12, 14, 12);
    expect(saleEnds(now.add(const Duration(minutes: 20)), now), 'ends in 20 min');
    expect(saleEnds(now.add(const Duration(hours: 1, minutes: 5)), now), 'ends in 1 hour');
    expect(saleEnds(now.add(const Duration(hours: 30)), now), 'ends in 30 hours');
    expect(saleEnds(now.add(const Duration(days: 4)), now), 'ends in 4 days');
    expect(saleEnds(DateTime(2027, 1, 7, 16), now), 'ends Jan 7, 2027');
    expect(saleEnds(DateTime(2026, 12, 30), now), 'ends Dec 30');
    expect(saleEnds(now.subtract(const Duration(hours: 1)), now), 'ended');
  });

  testWidgets('a game shows its sale, reviews, where it plays and its genres', (tester) async {
    final now = DateTime(2026, 12, 14, 12);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: GameDetails(
            now: now,
            game: GameInfo(
              price: r'$9.99',
              originalPrice: r'$24.99',
              discountPercent: 60,
              saleEndsMs: BigInt.from(now.add(const Duration(days: 3)).millisecondsSinceEpoch),
              release: 'Sep 17, 2020',
              comingSoon: false,
              earlyAccess: false,
              reviews: 'Overwhelmingly Positive',
              reviewCount: 288958,
              reviewPercent: 97,
              platforms: const ['Windows', 'macOS', 'Linux'],
              deck: 'Verified',
              genres: const ['Action', 'Indie'],
              developers: const ['Supergiant Games'],
              metacritic: 93,
            ),
          ),
        ),
      ),
    );
    expect(find.text('-60%'), findsOneWidget);
    expect(find.text(r'$24.99'), findsOneWidget);
    expect(find.text(r'$9.99'), findsOneWidget);
    expect(find.text('Sale ends in 3 days'), findsOneWidget);
    expect(find.textContaining('Overwhelmingly Positive'), findsOneWidget);
    expect(find.textContaining('97% of 289K reviews'), findsOneWidget);
    expect(find.text('Sep 17, 2020 · Supergiant Games'), findsOneWidget);
    expect(find.text('Steam Deck: Verified'), findsOneWidget);
    expect(find.text('Metacritic 93'), findsOneWidget);
    expect(find.text('Indie'), findsOneWidget);
    expect(find.byTooltip('Windows, macOS, Linux'), findsOneWidget);
  });

  test('store trailers wait for play; videos play once and only GIFs go round', () {
    for (final kind in PostMediaKind.values) {
      expect(cardPreview(autoplay: true, store: true, kind: kind).plays, isFalse, reason: '$kind');
      expect(cardPreview(autoplay: false, store: false, kind: kind).plays, isFalse, reason: '$kind');
    }
    expect(cardPreview(autoplay: true, store: false, kind: PostMediaKind.video), (plays: true, loops: false));
    expect(cardPreview(autoplay: true, store: false, kind: PostMediaKind.gif, still: true), (
      plays: false,
      loops: false,
    ), reason: 'less motion asked for');
    expect(cardPreview(autoplay: true, store: false, kind: PostMediaKind.gif), (plays: true, loops: true));
  });
}
