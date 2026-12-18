import 'package:flutter/rendering.dart';

import 'dart:ui' show Tristate;

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/message_speech.dart';
import 'package:miscord/src/timeline/message_tile.dart';

const _them = '@them:x';

EventEntry _message({
  EntryContent content = const EntryContent.text(
    body: 'see https://example.org',
    emote: false,
    notice: false,
    edited: false,
    emojiOnly: false,
  ),
  List<Reaction> reactions = const [],
  ReplyPreview? replyTo,
}) => EventEntry(
  id: const ItemId.event(r'$m'),
  sender: _them,
  senderName: 'Them',
  timestampMs: BigInt.from(DateTime(2026, 12, 11, 21, 40).millisecondsSinceEpoch),
  isOwn: false,
  viewOnce: false,
  editable: false,
  canReply: true,
  highlighted: false,
  content: content,
  reactions: reactions,
  replyTo: replyTo,
  sendState: const SendState.sent(),
  readBy: const [],
  playing: const [],
);

final _actions = MessageActions(
  onReact: (_, _) {},
  onReply: (_) {},
  onEdit: (_) {},
  onDelete: (_) {},
  onNeedReply: (_) {},
  onShowEvent: (_) {},
  onShowProfile: (_, _) {},
  roomName: (_) => null,
);

Future<void> _show(WidgetTester tester, EventEntry e) => tester.pumpWidget(
  MaterialApp(
    theme: buildTheme(Brightness.dark),
    home: Material(
      child: MessageTile(event: e, grouped: false, actions: _actions),
    ),
  ),
);

void main() {
  testWidgets('a message is read as one: who, when, what it answers, then what it says', (tester) async {
    final handle = tester.ensureSemantics();
    await _show(
      tester,
      _message(
        reactions: const [
          Reaction(key: '👍', count: 2, byMe: true, senders: [_them, '@me:x']),
        ],
        replyTo: const ReplyPreview(eventId: r'$q', sender: '@me:x', senderName: 'Me', body: 'lunch?\nor not'),
      ),
    );
    final message = find.bySemanticsLabel(RegExp(r'^Them, .*9:40.*, replying to Me: lunch\?$'));
    expect(message, findsOneWidget);
    final data = tester.getSemantics(message).getSemanticsData();
    final actions = [
      for (final id in data.customSemanticsActionIds ?? <int>[]) CustomSemanticsAction.getAction(id)!.label,
    ];
    expect(
      actions,
      containsAll(['Add reaction', 'Reply', 'Copy text', 'Them\'s profile', 'Go to the message it answers']),
    );
    expect(data.hasAction(SemanticsAction.longPress), isTrue, reason: 'the sheet, on a phone');

    // Its link and reactions are still each a thing to tap.
    expect(find.semantics.byLabel('https://example.org'), findsOne);
    final chip = tester.getSemantics(find.bySemanticsLabel('👍 2, reacted by them and me')).getSemanticsData();
    expect(chip.hasAction(SemanticsAction.tap), isTrue);
    expect(chip.flagsCollection.isSelected, Tristate.isTrue, reason: 'one of them is ours');
    expect(find.bySemanticsLabel('Them'), findsNothing, reason: 'the name is said once, in the message');
    handle.dispose();
  });

  testWidgets('plain text is read in it too', (tester) async {
    final handle = tester.ensureSemantics();
    await _show(
      tester,
      _message(
        content: const EntryContent.text(
          body: 'hi there',
          emote: false,
          notice: false,
          edited: false,
          emojiOnly: false,
        ),
      ),
    );
    expect(find.bySemanticsLabel(RegExp(r'^Them, .*9:40.*\nhi there$')), findsOneWidget);
    handle.dispose();
  });

  test('what isn\'t text is said in words', () {
    expect(
      contentSpeech(
        const EntryContent.media(kind: MediaKind.image, filename: 'a.png', animated: false, voice: false, alt: 'a cat'),
      ),
      'picture: a cat',
    );
    expect(
      contentSpeech(const EntryContent.media(kind: MediaKind.audio, filename: 'v.ogg', animated: false, voice: true)),
      'voice message',
    );
    expect(contentSpeech(const EntryContent.redacted()), 'message deleted');
  });
}
