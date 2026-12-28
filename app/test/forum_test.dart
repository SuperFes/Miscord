import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/forum.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/forum.dart';

class _Posts implements ForumPostList {
  final posts = StreamController<List<ForumPost>>();
  bool disposed = false;

  /// Pages before the room's start; and how many were asked for.
  int pagesLeft = 0;
  int paged = 0;

  @override
  Future<bool> paginate() async {
    paged++;
    return pagesLeft-- <= 0;
  }

  @override
  Stream<List<ForumPost>> watch() => posts.stream;

  @override
  void dispose() => disposed = true;

  @override
  bool get isDisposed => disposed;
}

class _Backend implements ForumBackend {
  final posted = <(String, String, List<String>)>[];
  List<ForumTag>? saved;

  @override
  Future<ForumPostList> open(String roomId) async => throw UnimplementedError();

  @override
  Future<String> post(String roomId, String title, String text, List<String> tags) async {
    posted.add((title, text, tags));
    return r'$new';
  }

  final pictured = <(String, List<int>, String)>[];

  @override
  Future<String> postPicture(
    String roomId,
    String title,
    String text,
    List<String> tags,
    Uint8List data,
    String filename,
  ) async {
    pictured.add((title, data, filename));
    return r'$pic';
  }

  @override
  Future<void> saveTags(String roomId, List<ForumTag> tags) async => saved = tags;
}

const _tags = [ForumTag(id: 'help', name: 'Help', emoji: '🆘'), ForumTag(id: 'idea', name: 'Idea')];

ForumPost _post(
  String id,
  String title, {
  List<String> tags = const [],
  int created = 0,
  int active = 0,
  String? picture,
}) => ForumPost(
  root: ThreadEvent(eventId: id, sender: '@kai:x', senderName: 'Kai', timestampMs: BigInt.from(created), body: title),
  latest: active == 0
      ? null
      : ThreadEvent(eventId: '$id-r', sender: '@lou:x', timestampMs: BigInt.from(active), body: 'reply'),
  replies: active == 0 ? 0 : 3,
  title: title,
  tags: tags,
  excerpt: 'About $title',
  picture: picture,
);

/// A 1x1 PNG.
const _png = [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01, //
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x44,
  0x41, //
  0x54,
  0x78,
  0x9C,
  0x63,
  0xF8,
  0xCF,
  0xC0,
  0xF0,
  0x1F,
  0x00,
  0x05,
  0x00,
  0x01,
  0xFF,
  0x89,
  0x99,
  0x3D,
  0x1D,
  0x00,
  0x00, //
  0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];

void main() {
  testWidgets('with too few posts to scroll, older ones are loaded till the start, and the spinner goes', (
    tester,
  ) async {
    final posts = _Posts()..pagesLeft = 3;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: ForumBoard(
            backend: _Backend(),
            posts: () async => posts,
            roomId: '!f',
            roomName: 'showcase',
            tags: _tags,
            onOpen: (_, _) {},
          ),
        ),
      ),
    );
    posts.posts.add([_post(r'$hog', 'HOG', created: 100)]);
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    expect(posts.paged, 4, reason: 'three pages, then the start');
    expect(find.text('HOG'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('looking at the board marks the forum read once for each newer post or reply, not while away', (
    tester,
  ) async {
    final posts = _Posts();
    var seen = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: ForumBoard(
            backend: _Backend(),
            posts: () async => posts,
            roomId: '!f',
            roomName: 'showcase',
            tags: _tags,
            onOpen: (_, _) {},
            onSeen: () => seen++,
          ),
        ),
      ),
    );
    posts.posts.add([_post(r'$hog', 'HOG', created: 100)]);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(seen, 1);
    posts.posts.add([_post(r'$hog', 'HOG', created: 100)]);
    await tester.pump(const Duration(seconds: 1));
    expect(seen, 1, reason: 'nothing newer');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    posts.posts.add([_post(r'$hog', 'HOG', created: 100, active: 300)]);
    await tester.pump(const Duration(seconds: 1));
    expect(seen, 1, reason: 'not while the app is away');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
    expect(seen, 2);
  });

  testWidgets('a forum shows its posts as cards, filtered by tag, sorted by activity or newest, each opening', (
    tester,
  ) async {
    final posts = _Posts();
    final opened = <(String, String)>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: ForumBoard(
            backend: _Backend(),
            posts: () async => posts,
            roomId: '!f',
            roomName: 'help-desk',
            tags: _tags,
            onOpen: (id, title) => opened.add((id, title)),
          ),
        ),
      ),
    );
    await tester.pump();
    // As the list has them: the most recently active first.
    posts.posts.add([
      _post(r'$lag', 'Lag in voice', tags: ['help'], created: 100, active: 900),
      _post(r'$theme', 'A pink theme', tags: ['idea'], created: 500),
    ]);
    await tester.pump();
    expect(find.text('Lag in voice'), findsOneWidget);
    expect(find.text('About Lag in voice'), findsOneWidget);
    expect(find.text('🆘 Help'), findsNWidgets(2), reason: 'on its card and as a filter');
    double top(String title) => tester.getTopLeft(find.text(title)).dy;
    expect(top('Lag in voice'), lessThan(top('A pink theme')));

    // Newest posts first instead.
    await tester.tap(find.byKey(const ValueKey('forum-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Newest posts').last);
    await tester.pumpAndSettle();
    expect(top('A pink theme'), lessThan(top('Lag in voice')));

    // Only ideas.
    await tester.tap(find.byKey(const ValueKey('forum-filter-idea')));
    await tester.pump();
    expect(find.text('Lag in voice'), findsNothing);
    expect(find.text('A pink theme'), findsOneWidget);

    await tester.tap(find.text('A pink theme'));
    expect(opened, [(r'$theme', 'A pink theme')]);
  });

  testWidgets('a new post takes a title, a message and up to five tags, and opens once posted', (tester) async {
    final backend = _Backend();
    final opened = <(String, String)>[];
    final many = [for (var i = 0; i < 7; i++) ForumTag(id: 't$i', name: 'Tag $i')];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: ForumBoard(
            backend: backend,
            posts: () async => _Posts(),
            roomId: '!f',
            roomName: 'help-desk',
            tags: many,
            onOpen: (id, title) => opened.add((id, title)),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('forum-new-post')));
    await tester.pumpAndSettle();
    final send = find.byKey(const ValueKey('forum-post-send'));
    expect(tester.widget<FilledButton>(send).onPressed, isNull, reason: 'no title yet');
    await tester.enterText(find.byKey(const ValueKey('forum-post-title')), 'Movie night?');
    await tester.enterText(find.byKey(const ValueKey('forum-post-text')), 'Friday at **8**');
    for (var i = 0; i < 7; i++) {
      await tester.tap(find.byKey(ValueKey('forum-post-tag-t$i')));
      await tester.pump();
    }
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(backend.posted.single.$1, 'Movie night?');
    expect(backend.posted.single.$2, 'Friday at **8**');
    expect(backend.posted.single.$3, ['t0', 't1', 't2', 't3', 't4'], reason: 'five at most');
    expect(opened, [(r'$new', 'Movie night?')]);
  });

  testWidgets('a new post can carry a picture, sent with it', (tester) async {
    final backend = _Backend();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: ForumBoard(
            backend: backend,
            posts: () async => _Posts(),
            roomId: '!f',
            roomName: 'art',
            tags: const [],
            onOpen: (_, _) {},
            pickImage: () async => (Uint8List.fromList(_png), 'cat.png'),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('forum-new-post')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('forum-post-picture')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('forum-post-picture-remove')), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('forum-post-title')), 'My cat');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('forum-post-send')));
    await tester.pumpAndSettle();
    final (title, data, name) = backend.pictured.single;
    expect((title, name), ('My cat', 'cat.png'));
    expect(data, _png);
    expect(backend.posted, isEmpty);
  });

  testWidgets('a gallery forum shows its posts as pictures, and a manager switches it back to a list', (tester) async {
    final posts = _Posts();
    var gallery = true;
    final set = <bool>[];
    late StateSetter rebuild;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return ForumBoard(
                backend: _Backend(),
                posts: () async => posts,
                roomId: '!f',
                roomName: 'art',
                tags: const [],
                onOpen: (_, _) {},
                gallery: gallery,
                onSetGallery: (g) {
                  set.add(g);
                  rebuild(() => gallery = g);
                },
              );
            },
          ),
        ),
      ),
    );
    await tester.pump();
    posts.posts.add([_post(r'$a', 'Sunset', picture: '{"url":"mxc://x/a"}'), _post(r'$b', 'Words only')]);
    await tester.pump();
    expect(find.byKey(const ValueKey('forum-gallery')), findsOneWidget);
    expect(find.byType(ForumGalleryTile), findsNWidgets(2));
    expect(find.byType(PostPicture), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('forum-layout')));
    await tester.pump();
    expect(set, [false]);
    expect(find.byKey(const ValueKey('forum-gallery')), findsNothing);
    expect(find.byType(ForumPostCard), findsNWidgets(2));
    expect(find.byType(PostPicture), findsOneWidget, reason: 'beside its excerpt in the list');
  });

  testWidgets("a forum's tags are renamed, added and taken away, renamed ones keeping their IDs", (tester) async {
    List<ForumTag>? saved;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showForumTagsDialog(context, tags: _tags, save: (tags) async => saved = tags),
              child: const Text('tags'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('tags'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('forum-tag-name-0')), 'Help wanted');
    await tester.tap(find.byTooltip('Remove').at(1));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('forum-tag-add')));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('forum-tag-emoji-1')), '🐛');
    await tester.enterText(find.byKey(const ValueKey('forum-tag-name-1')), 'Bug');
    await tester.tap(find.byKey(const ValueKey('forum-tags-save')));
    await tester.pumpAndSettle();
    expect(saved, const [
      ForumTag(id: 'help', name: 'Help wanted', emoji: '🆘'),
      ForumTag(id: '', name: 'Bug', emoji: '🐛'),
    ]);
  });
}
