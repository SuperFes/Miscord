import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/gifs.dart';
import 'package:miscord/src/rust/api/timeline.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/message_tile.dart' show ExternalGifView;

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
  final asked = <String>[];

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
  editable: false,
  canReply: true,
  highlighted: false,
  content: const EntryContent.gif(_hello),
  reactions: const [],
  sendState: const SendState.sent(),
  readBy: const [],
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
}
