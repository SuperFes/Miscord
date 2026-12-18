import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/favourite_gifs.dart';
import 'package:miscord/src/gifs.dart';
import 'package:miscord/src/rust/api/timeline.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/message_tile.dart' show ExternalGifView;
import 'package:miscord/src/widgets/gif_picker.dart';

import 'screenshots/fake_client.dart';

/// One KLIPY result, shaped as its docs show.
Map<String, Object?> _item(String slug, {int w = 498, int h = 280, String type = 'gif'}) {
  Map<String, Object?> size(String name, int width, int height) => {
    'gif': {'url': 'https://static.klipy.com/ii/$slug/$name.gif', 'width': width, 'height': height, 'size': 1},
    'webp': {'url': 'https://static.klipy.com/ii/$slug/$name.webp', 'size': 1},
    'mp4': {'url': 'https://static.klipy.com/ii/$slug/$name.mp4', 'width': width, 'height': height, 'size': 1},
  };
  return {
    'id': 1,
    'slug': slug,
    'title': 'Title of $slug',
    'type': type,
    'file': {'hd': size('hd', w, h), 'md': size('md', w ~/ 2, h ~/ 2), 'sm': size('sm', w ~/ 4, h ~/ 4)},
  };
}

class _Search implements GifSearch {
  _Search({this.stickers = true});

  final asked = <String>[];

  @override
  String get name => 'KLIPY';

  @override
  String get credit => 'Powered by KLIPY';

  @override
  final bool stickers;

  GifPage _page(String prefix, int page) => GifPage([
    for (var i = 0; i < 4; i++)
      parseFoundGif(_item('$prefix-$page-$i', h: 200 + i * 60), sticker: prefix.startsWith('stickers'))!,
  ], more: page < 2);

  @override
  Future<List<GifCategory>> categories(GifKind kind) async {
    asked.add('categories ${kind.name}');
    return const [GifCategory(name: 'high five', query: 'high five')];
  }

  @override
  Future<GifPage> search(GifKind kind, String query, {int page = 1}) async {
    asked.add('search ${kind.name} "$query" $page');
    return _page('${kind.name}-$query', page);
  }

  @override
  Future<GifPage> trending(GifKind kind, {int page = 1}) async {
    asked.add('trending ${kind.name} $page');
    return _page('${kind.name}-trending', page);
  }
}

class _Timeline extends FakeTimeline {
  _Timeline(super.entries);

  final sent = <ExternalGif>[];

  @override
  Future<void> sendGif({required ExternalGif gif}) async => sent.add(gif);
}

class _Client extends FakeClient {
  _Client(this.timeline);

  final _Timeline timeline;

  @override
  Future<RoomTimeline> openTimeline({required String roomId, required TimelineKind kind, String? thread}) async =>
      timeline;
}

const _hello = ExternalGif(
  url: 'https://static.klipy.com/ii/hello/md.webp',
  link: 'https://static.klipy.com/ii/hello/md.gif',
  width: 400,
  height: 200,
  title: 'Hello there',
  sticker: false,
);

EventEntry _gifMessage() => EventEntry(
  id: const ItemId.event(r'$gif'),
  sender: '@kai:example.org',
  senderName: 'Kai',
  timestampMs: BigInt.from(DateTime.now().millisecondsSinceEpoch),
  isOwn: false,
  viewOnce: false,
  editable: false,
  canReply: true,
  highlighted: false,
  content: const EntryContent.gif(_hello),
  reactions: const [],
  sendState: const SendState.sent(),
  readBy: const [],
  playing: const [],
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  group('KLIPY', () {
    test('a result gives a small preview, a WebP to show and a GIF link, and ads are left out', () {
      final found = parseFoundGif(_item('wave'), sticker: false)!;
      expect(found.preview, 'https://static.klipy.com/ii/wave/sm.webp');
      expect((found.previewWidth, found.previewHeight), (124, 70));
      expect(found.gif.url, 'https://static.klipy.com/ii/wave/md.webp');
      expect(found.gif.link, 'https://static.klipy.com/ii/wave/md.gif');
      expect((found.gif.width, found.gif.height, found.gif.title), (249, 140, 'Title of wave'));
      expect(parseFoundGif(_item('ad', type: 'ad'), sticker: false), isNull);
      expect(parseFoundGif({'slug': 'broken', 'file': <String, Object?>{}}, sticker: false), isNull);
    });

    test('searches send only the words, nothing about who asked', () async {
      final asked = <Uri>[];
      final klipy = Klipy(
        'KEY',
        get: (uri) async {
          asked.add(uri);
          return jsonEncode({
            'result': true,
            'data': {
              'data': [_item('a'), _item('b', type: 'ad')],
              'current_page': 1,
              'has_next': true,
            },
          });
        },
      );
      final page = await klipy.search(GifKind.stickers, ' cat ', page: 2);
      expect(page.items.map((i) => i.slug), ['a']);
      expect(page.items.single.gif.sticker, isTrue);
      expect(page.more, isTrue);
      final uri = asked.single;
      expect(uri.toString(), startsWith('https://api.klipy.com/api/v1/KEY/stickers/search?'));
      expect(uri.queryParameters, {
        'q': 'cat',
        'page': '2',
        'per_page': '${Klipy.perPage}',
        'content_filter': Klipy.contentFilter,
      });
    });
  });

  group('GIPHY', () {
    Map<String, Object?> rendition(String id, String name, int w, int h) => {
      'url': 'https://media2.giphy.com/media/$id/$name.gif?cid=x&ct=g',
      'webp': 'https://media2.giphy.com/media/$id/$name.webp?cid=x&ct=g',
      'width': '$w',
      'height': '$h',
    };
    Map<String, Object?> item(String id) => {
      'type': 'gif',
      'id': id,
      'slug': 'happy-$id',
      'title': 'Happy Dance GIF by Someone',
      'images': {
        'fixed_width_small': rendition(id, '100w', 100, 56),
        'fixed_width': rendition(id, '200w', 200, 112),
        'downsized': rendition(id, 'giphy-downsized', 480, 270),
        'original': rendition(id, 'giphy', 480, 270),
      },
    };

    test('a result gives a small WebP, a WebP to show and a downsized GIF link, titled plainly', () {
      final found = parseGiphyGif(item('abc'), sticker: false)!;
      expect(found.slug, 'abc');
      expect(found.preview, 'https://media2.giphy.com/media/abc/100w.webp?cid=x&ct=g');
      expect((found.previewWidth, found.previewHeight), (100, 56));
      expect(found.gif.url, 'https://media2.giphy.com/media/abc/200w.webp?cid=x&ct=g');
      expect(found.gif.link, 'https://media2.giphy.com/media/abc/giphy-downsized.gif?cid=x&ct=g');
      expect((found.gif.width, found.gif.height, found.gif.title), (200, 112, 'Happy Dance'));
      final elsewhere = item('x')
        ..['images'] = {
          'fixed_width': {'url': 'https://evil.example/x.gif', 'width': '1', 'height': '1'},
        };
      expect(parseGiphyGif(elsewhere, sticker: false), isNull, reason: 'only GIPHY\'s own files');
    });

    test('pages are offsets, and only the words and a rating go with a search', () async {
      final asked = <Uri>[];
      final giphy = Giphy(
        'KEY',
        get: (uri) async {
          asked.add(uri);
          return jsonEncode({
            'data': [item('a'), item('b')],
            'pagination': {'total_count': 100, 'count': 30, 'offset': 30},
          });
        },
      );
      final page = await giphy.search(GifKind.stickers, ' cat ', page: 2);
      expect(page.items.map((i) => i.slug), ['a', 'b']);
      expect(page.items.first.gif.sticker, isTrue);
      expect(page.more, isTrue);
      expect(asked.single.toString(), startsWith('https://api.giphy.com/v1/stickers/search?'));
      expect(asked.single.queryParameters, {
        'api_key': 'KEY',
        'q': 'cat',
        'limit': '${Giphy.perPage}',
        'offset': '${Giphy.perPage}',
        'rating': Giphy.rating,
      });
      expect(await giphy.categories(GifKind.stickers), isEmpty);
    });
  });

  group('Gifbox', () {
    Map<String, Object?> format(String id, String name, int w, int h) => {
      'url': 'https://media.gifbox.me/$id/$name',
      'dims': [w, h],
      'size': 1,
    };
    Map<String, Object?> result(String id) => {
      'id': id,
      'title': '',
      'content_description': 'A cat waving',
      'media_formats': {
        'tinygif': format(id, 'tiny.gif', 120, 90),
        'gif': format(id, 'full.gif', 480, 360),
        'mediumgif': format(id, 'medium.gif', 320, 240),
      },
    };

    test('a Tenor-shaped result gives a tiny preview, the medium GIF and its description', () {
      final found = parseTenorGif(result('7'))!;
      expect(found.preview, 'https://media.gifbox.me/7/tiny.gif');
      expect(found.gif.url, 'https://media.gifbox.me/7/medium.gif');
      expect(found.gif.link, 'https://media.gifbox.me/7/medium.gif');
      expect((found.gif.width, found.gif.height, found.gif.title), (320, 240, 'A cat waving'));
      expect(
        parseTenorGif({
          'id': '8',
          'media_formats': {'mp4': format('8', 'v.mp4', 1, 1)},
        }),
        isNull,
      );
    });

    test('pages follow the cursor each one hands back', () async {
      final asked = <Uri>[];
      final gifbox = Gifbox(
        'KEY',
        get: (uri) async {
          asked.add(uri);
          return jsonEncode({
            'results': [result('${asked.length}')],
            'next': asked.length == 1 ? 'CURSOR' : '',
          });
        },
      );
      expect(gifbox.stickers, isFalse);
      final first = await gifbox.search(GifKind.gifs, 'cat');
      expect(first.more, isTrue);
      final second = await gifbox.search(GifKind.gifs, 'cat', page: 2);
      expect(second.more, isFalse);
      expect(asked.first.toString(), startsWith('https://compat.gifbox.me/v2/search?'));
      expect(asked.first.queryParameters, {
        'key': 'KEY',
        'q': 'cat',
        'limit': '${Gifbox.perPage}',
        'contentfilter': Gifbox.contentFilter,
      });
      expect(asked.last.queryParameters['pos'], 'CURSOR');
      expect((await gifbox.search(GifKind.gifs, 'dog', page: 2)).items, isEmpty, reason: 'no cursor for it');
    });
  });

  test('the search is the picked provider while the build has its key, or the first it has', () {
    final keys = gifKeys;
    addTearDown(() {
      gifKeys = keys;
      chosenGifProvider.value = null;
    });
    gifKeys = {GifProvider.klipy: '', GifProvider.giphy: 'G', GifProvider.gifbox: 'B'};
    expect(availableGifProviders, [GifProvider.giphy, GifProvider.gifbox]);
    expect(gifSearch(), isA<Giphy>());
    chosenGifProvider.value = GifProvider.gifbox;
    expect(gifSearch(), isA<Gifbox>());
    chosenGifProvider.value = GifProvider.klipy;
    expect(gifSearch(), isA<Giphy>(), reason: 'no KLIPY key in this build');
    gifKeys = {for (final p in GifProvider.values) p: ''};
    expect(gifSearch(), isNull);
  });

  testWidgets('the GIF button browses, searches and sends what is picked', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final search = _Search();
    final previous = gifSearch;
    gifSearch = () => search;
    addTearDown(() => gifSearch = previous);
    final timeline = _Timeline([]);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
        home: HomeScreen(
          client: _Client(timeline),
          media: FixtureMedia(),
          onSessionChanged: () {},
          onLogout: () {},
          initialServer: '!haven',
          initialRoom: '!miscord',
        ),
      ),
    );
    await _settle(tester);

    await tester.tap(find.byTooltip('GIFs and stickers'));
    await _settle(tester);
    expect(find.text('Search KLIPY'), findsOneWidget, reason: 'KLIPY asks for the wording');
    expect(find.text('Powered by KLIPY'), findsOneWidget);
    expect(find.byKey(const ValueKey('category:high five')), findsOneWidget);
    expect(search.asked, ['categories gifs'], reason: 'nothing searched before asked');

    await tester.tap(find.byKey(const ValueKey('trending')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('gif:gifs-trending-1-0')), findsOneWidget);

    // Typing searches once it settles, not on every key.
    await tester.enterText(find.byType(TextField).last, 'c');
    await tester.enterText(find.byType(TextField).last, 'cat');
    await _settle(tester);
    expect(search.asked.where((a) => a.startsWith('search')), ['search gifs "cat" 1']);

    // Stickers are searched for the same words.
    await tester.tap(find.byKey(const ValueKey('kind:stickers')));
    await _settle(tester);
    expect(search.asked.last, 'search stickers "cat" 1');

    await tester.tap(find.byKey(const ValueKey('gif:stickers-cat-1-2')));
    await _settle(tester);
    expect(timeline.sent.single.link, 'https://static.klipy.com/ii/stickers-cat-1-2/md.gif');
    expect(timeline.sent.single.sticker, isTrue);
    expect(find.text('Powered by KLIPY'), findsNothing, reason: 'closed once picked');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the picker names its provider, and has no stickers tab when it has none', (tester) async {
    final search = _Search(stickers: false);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: GifPicker(search: search, onPick: (_) {}),
        ),
      ),
    );
    await _settle(tester);
    expect(find.byKey(const ValueKey('kind:gifs')), findsOneWidget);
    expect(find.byKey(const ValueKey('kind:stickers')), findsNothing);
    expect(find.text('Search KLIPY'), findsOneWidget);
  });

  testWidgets('a sent GIF shows at its size, or as its link when GIFs are off', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() => gifsEnabled.value = true);
    final previous = gifSearch;
    gifSearch = () => null;
    addTearDown(() => gifSearch = previous);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
        home: HomeScreen(
          client: _Client(_Timeline([TimelineEntry.event(_gifMessage())])),
          media: FixtureMedia(),
          onSessionChanged: () {},
          onLogout: () {},
          initialServer: '!haven',
          initialRoom: '!miscord',
        ),
      ),
    );
    await _settle(tester);
    expect(find.byTooltip('GIFs and stickers'), findsNothing, reason: 'no search in this build');
    expect(tester.getSize(find.byType(ExternalGifView)), const Size(300, 154), reason: '300×150 and its margin');
    expect(find.byTooltip('Hello there'), findsOneWidget);

    gifsEnabled.value = false;
    await tester.pump();
    expect(find.byType(ExternalGifView), findsNothing);
    expect(find.textContaining('static.klipy.com/ii/hello/md.gif', findRichText: true), findsOneWidget);
  });

  group('favourite GIFs', () {
    const wave = ExternalGif(
      url: 'https://static.klipy.com/ii/wave/md.gif',
      link: 'https://klipy.com/gifs/wave',
      width: 249,
      height: 140,
      title: 'Wave',
      sticker: false,
    );

    test('kept in account data, newest first, and come back from it', () async {
      final changes = StreamController<String>();
      final written = <String>[];
      final favourites = FavouriteGifs(changes: changes.stream, write: (json) async => written.add(json));
      addTearDown(favourites.dispose);
      await favourites.toggle(wave);
      expect(favourites.contains(wave), isTrue);
      final saved = jsonDecode(written.single) as Map;
      expect((saved['gifs'] as List).single, containsPair('link', 'https://klipy.com/gifs/wave'));

      // Another device's list replaces ours; one that isn't a GIF's file is skipped.
      changes.add(
        jsonEncode({
          'gifs': [
            {'url': 'https://evil.example/x.exe', 'link': 'x', 'width': 1, 'height': 1},
            {
              'url': 'https://static.klipy.com/ii/hi/md.gif',
              'link': 'https://klipy.com/gifs/hi',
              'width': 2,
              'height': 3,
            },
          ],
        }),
      );
      await Future<void>.delayed(Duration.zero);
      expect([for (final g in favourites.gifs) g.link], ['https://klipy.com/gifs/hi']);

      await favourites.toggle(favourites.gifs.single);
      expect(favourites.gifs, isEmpty);
    });

    testWidgets('starred from the results, they get a tile of their own first', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final favourites = FavouriteGifs(changes: const Stream.empty(), write: (_) async {});
      addTearDown(favourites.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: Scaffold(
            body: GifPicker(search: _Search(), favourites: favourites, onPick: (_) {}),
          ),
        ),
      );
      await _settle(tester);
      expect(find.byKey(const ValueKey('favourites')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('trending')));
      await _settle(tester);
      // Long-pressing a result stars it, as on a phone.
      await tester.longPress(find.byKey(const ValueKey('gif:gifs-trending-1-0')));
      await tester.pump();
      expect(favourites.gifs, hasLength(1));
      expect(find.byTooltip('Remove from favourites'), findsOneWidget);

      await tester.tap(find.byTooltip('Back'));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('favourites')));
      await _settle(tester);
      expect(find.byKey(ValueKey('gif:favourite:${favourites.gifs.single.url}')), findsOneWidget);
    });
  });
}
