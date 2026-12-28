import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/media_gallery.dart';
import 'package:miscord/src/timeline/message_tile.dart';

EventEntry _media(
  String id, {
  String sender = '@a:x',
  int at = 0,
  MediaKind kind = MediaKind.image,
  String? caption,
  List<Reaction> reactions = const [],
  bool sent = true,
}) => EventEntry(
  id: ItemId.event('\$$id'),
  sender: sender,
  timestampMs: BigInt.from(at),
  isOwn: false,
  viewOnce: false,
  editable: false,
  canReply: true,
  highlighted: false,
  content: EntryContent.media(
    kind: kind,
    filename: '$id.jpg',
    caption: caption,
    sourceJson: '"mxc://x/$id"',
    animated: false,
    voice: false,
  ),
  reactions: reactions,
  sendState: sent ? const SendState.sent() : SendState.sending(sent: BigInt.zero, total: BigInt.one),
  readBy: const [],
  playing: const [],
);

EventEntry _text(String id, {int at = 0}) => EventEntry(
  id: ItemId.event('\$$id'),
  sender: '@a:x',
  timestampMs: BigInt.from(at),
  isOwn: false,
  viewOnce: false,
  editable: false,
  canReply: true,
  highlighted: false,
  content: const EntryContent.text(body: 'hi', emote: false, notice: false, edited: false, emojiOnly: false),
  reactions: const [],
  sendState: const SendState.sent(),
  readBy: const [],
  playing: const [],
);

TimelineEntry _e(EventEntry e) => TimelineEntry.event(e);

List<String> _ids(List<EventEntry> run) => [for (final e in run) (e.id as ItemId_Event).field0];

GalleryItem _item(String id, {bool video = false}) =>
    GalleryItem(sourceJson: '"mxc://x/$id"', filename: '$id.jpg', video: video);

void main() {
  group('pictures sent together', () {
    test('a run of plain pictures from one sender is one, in the first\'s place', () {
      final entries = [
        _e(_text('t')),
        _e(_media('a', at: 1)),
        _e(_media('b', at: 2)),
        _e(_media('c', at: 3)),
        _e(_text('u', at: 4)),
      ];
      final runs = mediaRuns(entries, {});
      expect(runs.keys, [1]);
      expect(_ids(runs[1]!), [r'$a', r'$b', r'$c']);
    });

    test('broken by another sender, a caption, reactions, sending or a hidden one between', () {
      expect(mediaRuns([_e(_media('a')), _e(_media('b', sender: '@b:x'))], {}), isEmpty);
      expect(mediaRuns([_e(_media('a')), _e(_media('b', caption: 'look'))], {}), isEmpty);
      expect(
        mediaRuns([
          _e(_media('a')),
          _e(
            _media(
              'b',
              reactions: const [
                Reaction(key: '👍', count: 1, byMe: false, senders: ['@b:x']),
              ],
            ),
          ),
        ], {}),
        isEmpty,
      );
      expect(mediaRuns([_e(_media('a')), _e(_media('b', sent: false))], {}), isEmpty);
      // A hidden one between doesn't break it.
      final runs = mediaRuns([_e(_media('a')), _e(_text('gone')), _e(_media('b'))], {1});
      expect(_ids(runs[0]!), [r'$a', r'$b']);
    });

    test('rows of two and three; three is laid out on its own', () {
      expect(MediaMosaic.rows(2), [2]);
      expect(MediaMosaic.rows(4), [2, 2]);
      expect(MediaMosaic.rows(5), [2, 3]);
      expect(MediaMosaic.rows(6), [3, 3]);
      expect(MediaMosaic.rows(7), [2, 2, 3]);
      expect(MediaMosaic.rows(8), [2, 3, 3]);
    });

    testWidgets('the mosaic shows the most it can and how many more', (tester) async {
      final items = [for (var i = 0; i < 11; i++) _item('p$i')];
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: Scaffold(body: MediaMosaic(items: items)),
        ),
      );
      expect(
        find.byWidgetPredicate(
          (w) => w.key is ValueKey<String> && '${(w.key! as ValueKey).value}'.startsWith('mosaic '),
        ),
        findsNWidgets(MediaMosaic.most),
      );
      expect(find.text('+3'), findsOneWidget);
    });
  });

  group('the viewer', () {
    Future<void> open(WidgetTester tester, List<GalleryItem> items, int start) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: Builder(
            builder: (context) =>
                TextButton(onPressed: () => showMediaGallery(context, items, start), child: const Text('open')),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    String position(WidgetTester tester) => tester.widget<Text>(find.byKey(const ValueKey('gallery position'))).data!;

    testWidgets('says where it is, and goes on by arrow keys and the strip', (tester) async {
      final items = [for (var i = 0; i < 5; i++) _item('p$i', video: i == 4)];
      await open(tester, items, 2);
      expect(position(tester), '3 of 5');
      expect(find.text('p2.jpg'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(position(tester), '4 of 5');

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(position(tester), '2 of 5');

      // Past the first, nothing.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(position(tester), '1 of 5');
    });

    testWidgets('swiped from one to the next', (tester) async {
      await open(tester, [_item('a'), _item('b')], 0);
      await tester.fling(find.byKey(const ValueKey('gallery pages')), const Offset(-400, 0), 1000);
      await tester.pumpAndSettle();
      expect(position(tester), '2 of 2');
      expect(find.text('b.jpg'), findsOneWidget);
    });

    testWidgets('one alone has no count or strip', (tester) async {
      await open(tester, [_item('a')], 0);
      expect(find.byKey(const ValueKey('gallery position')), findsNothing);
      expect(find.byKey(const ValueKey('gallery strip')), findsNothing);
    });
  });

  testWidgets('a gallery from another app is one mosaic with its caption, its other files under it', (tester) async {
    GalleryPart part(String name, MediaKind kind) =>
        GalleryPart(kind: kind, filename: name, sourceJson: '"mxc://x/$name"', animated: false);
    final gallery = EventEntry(
      id: const ItemId.event(r'$g'),
      sender: '@a:x',
      timestampMs: BigInt.zero,
      isOwn: false,
      viewOnce: false,
      editable: false,
      canReply: true,
      highlighted: false,
      content: EntryContent.gallery(
        caption: 'Our trip',
        items: [
          part('beach.jpg', MediaKind.image),
          part('waves.mp4', MediaKind.video),
          part('dunes.jpg', MediaKind.image),
          part('route.gpx', MediaKind.file),
        ],
      ),
      reactions: const [],
      sendState: const SendState.sent(),
      readBy: const [],
      playing: const [],
    );
    expect([for (final i in GalleryItem.allOf(gallery)) i.filename], ['beach.jpg', 'waves.mp4', 'dunes.jpg']);
    expect(GalleryItem.allOf(gallery).first.eventId, r'$g');
    expect(
      [
        for (final i in channelMedia([_e(_media('a')), _e(gallery)])) i.filename,
      ],
      ['a.jpg', 'beach.jpg', 'waves.mp4', 'dunes.jpg'],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SingleChildScrollView(
            child: MessageTile(
              event: gallery,
              grouped: false,
              actions: MessageActions(
                onReact: (_, _) {},
                onReply: (_) {},
                onEdit: (_) {},
                onDelete: (_) {},
                onNeedReply: (_) {},
                roomName: (_) => null,
                onShowProfile: (_, _) {},
                memberOf: (_) => null,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Our trip'), findsOneWidget);
    expect(find.byType(MediaMosaic), findsOneWidget);
    for (final name in ['beach.jpg', 'waves.mp4', 'dunes.jpg']) {
      expect(find.byKey(ValueKey('mosaic "mxc://x/$name"')), findsOneWidget);
    }
    expect(find.textContaining('route.gpx'), findsOneWidget);
  });

  testWidgets('a picture in a mosaic has its own menu', (tester) async {
    final replied = <String>[];
    final run = [_media('a'), _media('b', at: 1), _media('c', at: 2)];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SingleChildScrollView(
            child: MessageTile(
              event: run.first,
              grouped: false,
              mosaic: run,
              actions: MessageActions(
                onReact: (_, _) {},
                onReply: (e) => replied.add((e.id as ItemId_Event).field0),
                onEdit: (_) {},
                onDelete: (_) {},
                onNeedReply: (_) {},
                roomName: (_) => null,
                onShowProfile: (_, _) {},
                memberOf: (_) => null,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.longPress(find.byKey(const ValueKey('mosaic "mxc://x/b"')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reply'));
    await tester.pumpAndSettle();
    expect(replied, [r'$b']);
  });

  group('a channel\'s media', () {
    testWidgets('newest first, loading older till there\'s enough, then saying that\'s everything', (tester) async {
      final history = _History(
        loaded: [_e(_media('old')), _e(_text('t')), _e(_media('new'))],
        older: [
          [_e(_text('a')), _e(_text('b'))],
          [_e(_media('oldest'))],
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: ChannelMediaPage(name: 'general', history: history),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Media in general'), findsOneWidget);
      // A page with nothing to show didn't stop it.
      expect(history.asked, 2);
      final shown = [
        for (final w in tester.widgetList<ClipRRect>(find.byType(ClipRRect)))
          if (w.key case ValueKey<String>(:final value) when value.startsWith('media ')) value,
      ];
      expect(shown, ['media "mxc://x/new"', 'media "mxc://x/old"', 'media "mxc://x/oldest"']);
      expect(find.text("That's everything"), findsOneWidget);
    });

    testWidgets('a channel with none says so', (tester) async {
      final history = _History(loaded: [_e(_text('t'))], older: const []);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: ChannelMediaPage(name: 'general', history: history),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No pictures or videos here yet'), findsOneWidget);
    });
  });
}

class _History extends ChangeNotifier implements ChannelHistory {
  _History({required List<TimelineEntry> loaded, required this.older}) : entries = [...loaded];

  @override
  final List<TimelineEntry> entries;
  final List<List<TimelineEntry>> older;
  int asked = 0;

  @override
  bool get reachedStart => asked >= older.length;

  @override
  Future<void> loadOlder() async {
    if (reachedStart) return;
    entries.insertAll(0, older[asked++]);
    notifyListeners();
  }
}
