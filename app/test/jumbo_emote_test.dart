import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/emotes.dart';
import 'package:miscord/src/timeline/message_tile.dart';

EventEntry _entry(String body, String html) => EventEntry(
  id: ItemId.event('\$$body'),
  sender: '@a:x',
  senderName: 'A',
  timestampMs: BigInt.from(0),
  isOwn: false,
  viewOnce: false,
  editable: false,
  canReply: true,
  highlighted: false,
  content: EntryContent.text(body: body, html: html, emote: false, notice: false, edited: false, emojiOnly: false),
  reactions: const [],
  sendState: const SendState.sent(),
  readBy: const [],
  playing: const [],
);

MessageActions _actions() => MessageActions(
  onReact: (_, _) {},
  onReply: (_) {},
  onEdit: (_) {},
  onDelete: (_) {},
  onNeedReply: (_) {},
  roomName: (_) => null,
  onShowProfile: (_, _) {},
  memberOf: (_) => null,
);

void main() {
  testWidgets("a message of only custom emoji is as tall as they are, not over the one above", (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Material(
          child: Column(
            children: [
              MessageTile(event: _entry('I am a banana', 'I am a banana'), grouped: false, actions: _actions()),
              MessageTile(
                event: _entry(':b:', '<img data-mx-emoticon height="32" src="mxc://x/b" alt=":b:" title=":b:" />'),
                grouped: true,
                actions: _actions(),
              ),
            ],
          ),
        ),
      ),
    );
    final above = tester.getRect(find.byType(MessageTile).first);
    final tile = tester.getRect(find.byType(MessageTile).last);
    final emote = tester.getRect(find.byType(EmoteImage));
    expect(emote.height, 48);
    expect(emote.top, greaterThanOrEqualTo(above.bottom));
    expect(emote.bottom, lessThanOrEqualTo(tile.bottom));
  });

  testWidgets('custom emoji in a sentence stay small, in the text', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Material(
          child: MessageTile(
            event: _entry('hi :b:', 'hi <img data-mx-emoticon height="32" src="mxc://x/b" alt=":b:" title=":b:" />'),
            grouped: true,
            actions: _actions(),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(EmoteImage)).height, 22);
  });
}
