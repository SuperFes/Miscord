import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/message_tile.dart';

EventEntry _message(String body, {bool edited = false}) => EventEntry(
  id: const ItemId.event(r'$edited'),
  sender: '@me:x',
  timestampMs: BigInt.zero,
  isOwn: true,
  editable: true,
  canReply: true,
  highlighted: false,
  content: EntryContent.text(body: body, emote: false, notice: false, edited: edited, emojiOnly: false),
  reactions: const [],
  sendState: const SendState.sent(),
  readBy: const [],
  playing: const [],
);

// An edit came in, but the message went on showing its old text until the
// channel was opened again: every one-paragraph message gave the renderer
// the same source, so it never drew the new words.
void main() {
  testWidgets('an edited message shows its new text straight away', (tester) async {
    final actions = MessageActions(
      onReact: (_, _) {},
      onReply: (_) {},
      onEdit: (_) {},
      onDelete: (_) {},
      onNeedReply: (_) {},
      roomName: (_) => null,
    );
    Widget tile(EventEntry event) => MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Material(
        child: MessageTile(key: const ValueKey('tile'), event: event, grouped: false, actions: actions),
      ),
    );
    await tester.pumpWidget(tile(_message('my frist draft')));
    expect(find.textContaining('my frist draft', findRichText: true), findsOneWidget);
    await tester.pumpWidget(tile(_message('my first draft', edited: true)));
    expect(find.textContaining('my first draft', findRichText: true), findsOneWidget);
    expect(find.textContaining('my frist draft', findRichText: true), findsNothing);
  });
}
