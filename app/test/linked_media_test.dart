import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/attachments.dart';
import 'package:miscord/src/timeline/linked_media.dart';
import 'package:miscord/src/timeline/message_tile.dart';

EventEntry _message(String body) => EventEntry(
  id: const ItemId.event(r'$linked'),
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
  test('links straight to videos and songs are told apart from other links', () {
    expect(linkedMediaKind('https://example.org/clips/cat.mp4'), LinkedMediaKind.video);
    expect(linkedMediaKind('https://example.org/clips/cat.WEBM?t=3#x'), LinkedMediaKind.video);
    expect(linkedMediaKind('http://example.org/song.mp3'), LinkedMediaKind.audio);
    expect(linkedMediaKind('https://example.org/talk.opus'), LinkedMediaKind.audio);
    // Not a file, or not one that plays.
    expect(linkedMediaKind('https://example.org/'), isNull);
    expect(linkedMediaKind('https://example.org/watch?v=cat.mp4'), isNull);
    expect(linkedMediaKind('https://example.org/cat.png'), isNull);
    expect(linkedMediaKind('https://example.mp4/'), isNull);
    // Only web links.
    expect(linkedMediaKind('file:///home/me/cat.mp4'), isNull);
    expect(linkedMediaKind('ftp://example.org/cat.mp4'), isNull);
    expect(linkedMediaName('https://example.org/clips/cat.mp4?t=3'), 'cat.mp4');
  });

  test('Imgur\'s .gifv links play as their .mp4', () {
    expect(linkedMediaKind('https://i.imgur.com/abc.gifv'), LinkedMediaKind.video);
    expect(linkedMediaPlayUrl('https://i.imgur.com/abc.gifv'), 'https://i.imgur.com/abc.mp4');
    expect(linkedMediaPlayUrl('https://example.org/a.mp4'), 'https://example.org/a.mp4');
  });

  testWidgets('linked media get players, named after their files, and open on their site', (tester) async {
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: LinkedMedia(
            urls: const ['https://example.org/cat.mp4', 'https://example.org/song.ogg'],
            onOpen: opened.add,
          ),
        ),
      ),
    );
    expect(find.byType(VideoAttachment), findsOneWidget);
    expect(find.byType(AudioAttachment), findsOneWidget);
    expect(find.text('cat.mp4'), findsOneWidget);
    expect(find.text('song.ogg'), findsOneWidget);
    // Nothing fetched yet: both wait for play.
    expect(find.byIcon(Icons.play_arrow_rounded), findsNWidgets(2));

    final open = find.byTooltip('Open link');
    expect(open, findsNWidgets(2));
    await tester.tap(open.first);
    await tester.tap(open.last);
    expect(opened, ['https://example.org/cat.mp4', 'https://example.org/song.ogg']);
  });

  test('a message plays its links to videos and songs instead of previewing them, unless switched off', () {
    final actions = MessageActions(
      onReact: (_, _) {},
      onReply: (_) {},
      onEdit: (_) {},
      onDelete: (_) {},
      onNeedReply: (_) {},
      roomName: (_) => null,
      linkPreviews: true,
    );
    final event = _message('look https://example.org/cat.mp4 and https://example.org/about');
    var shown = actions.previewsOf(event);
    expect(shown.media, ['https://example.org/cat.mp4']);
    expect(shown.urls, ['https://example.org/about']);

    linkedMediaEnabled.value = false;
    addTearDown(() => linkedMediaEnabled.value = true);
    shown = actions.previewsOf(event);
    expect(shown.media, isEmpty);
    expect(shown.urls, ['https://example.org/cat.mp4', 'https://example.org/about']);
  });
}
