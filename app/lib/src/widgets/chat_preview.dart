import 'package:material_ui/material_ui.dart';

import '../clock.dart';
import '../rust/api/timeline_types.dart';
import '../theme.dart';
import '../timeline/message_tile.dart';

/// A few made-up messages, laid out as the chat settings have them.
class ChatPreview extends StatelessWidget {
  const ChatPreview({super.key});

  static final _actions = MessageActions(
    onReact: (_, _) {},
    onReply: (_) {},
    onEdit: (_) {},
    onDelete: (_) {},
    onNeedReply: (_) {},
    roomName: (_) => null,
  );

  EventEntry _message(String id, String sender, String name, String body, int minutesAgo) => EventEntry(
    id: ItemId.event(id),
    sender: sender,
    senderName: name,
    timestampMs: BigInt.from(clock().subtract(Duration(minutes: minutesAgo)).millisecondsSinceEpoch),
    isOwn: false,
    editable: false,
    canReply: false,
    highlighted: false,
    content: EntryContent.text(body: body, emote: false, notice: false, edited: false, emojiOnly: false),
    reactions: const [],
    sendState: const SendState.sent(),
    readBy: const [],
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final messages = [
      (_message('a', '@robin:example.org', 'Robin', 'Is anyone up for a game tonight?', 3), false),
      (_message('b', '@robin:example.org', 'Robin', 'Thinking around eight.', 2), true),
      (_message('c', '@ash:example.org', 'Ash', 'Count me in! I\'ll bring snacks 🍿', 1), false),
    ];
    return Container(
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.only(bottom: 12),
      decoration: ShapeDecoration(
        color: c.chat,
        shape: context.shapes.surface(8).copyWith(side: BorderSide(color: c.border)),
      ),
      child: IgnorePointer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (event, grouped) in messages)
              MessageTile(event: event, grouped: grouped, actions: _actions, menu: false),
          ],
        ),
      ),
    );
  }
}
