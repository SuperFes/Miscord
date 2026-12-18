import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/linked_room_dialog.dart';
import 'package:miscord/src/widgets/profile_card.dart' show ProfileCardView;

import 'screenshots/fake_client.dart';

/// A channel whose one message links to a person, a room by its address,
/// and a message in another channel.
class _LinkingClient extends FakeClient {
  final joined = <String>[];
  final looked = <String>[];

  @override
  Future<RoomTimeline> openTimeline({required String roomId, required TimelineKind kind, String? thread}) async =>
      FakeTimeline([
        TimelineEntry.event(
          EventEntry(
            id: const ItemId.event(r'$links'),
            sender: '@kai:example.org',
            senderName: 'Kai',
            timestampMs: BigInt.from(DateTime.now().millisecondsSinceEpoch),
            isOwn: false,
            viewOnce: false,
            editable: false,
            canReply: true,
            highlighted: false,
            content: const EntryContent.text(
              body: 'Theo, come to Lounge, and see this',
              html:
                  '<a href="https://matrix.to/#/@theo:example.org">Theo</a>, come to '
                  '<a href="https://matrix.to/#/%23lounge:example.org">Lounge</a>, and see '
                  '<a href="https://matrix.to/#/!general/\$review">this</a>',
              emote: false,
              notice: false,
              edited: false,
              emojiOnly: false,
            ),
            reactions: const [],
            sendState: const SendState.sent(),
            readBy: const [],
            playing: const [],
          ),
        ),
      ]);

  @override
  Future<LinkedRoom> linkedRoom({required String room, required List<String> via}) async {
    looked.add(room);
    return LinkedRoom(
      roomId: '!lounge',
      name: 'The Lounge',
      topic: 'Kick back',
      members: BigInt.from(42),
      space: false,
      joined: false,
      knock: false,
      knocked: false,
    );
  }

  @override
  Future<void> joinRoom({required String room, required List<String> via}) async => joined.add(room);
}

/// A channel whose one message is a file with a caption that mentions
/// someone.
class _CaptionClient extends _LinkingClient {
  @override
  Future<RoomTimeline> openTimeline({required String roomId, required TimelineKind kind, String? thread}) async =>
      FakeTimeline([
        TimelineEntry.event(
          EventEntry(
            id: const ItemId.event(r'$notes'),
            sender: '@kai:example.org',
            senderName: 'Kai',
            timestampMs: BigInt.from(DateTime.now().millisecondsSinceEpoch),
            isOwn: false,
            viewOnce: false,
            editable: false,
            canReply: true,
            highlighted: false,
            content: EntryContent.media(
              kind: MediaKind.file,
              filename: 'notes.pdf',
              caption: 'Notes for Theo',
              captionHtml: 'Notes for <a href="https://matrix.to/#/@theo:example.org">Theo</a>',
              size: BigInt.from(2431000),
              sourceJson: '"mxc://example.org/notes"',
              mimetype: 'application/pdf',
              animated: false,
              voice: false,
            ),
            reactions: const [],
            sendState: const SendState.sent(),
            readBy: const [],
            playing: const [],
          ),
        ),
      ]);
}

Future<void> _open(WidgetTester tester, FakeClient client) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
      home: HomeScreen(
        client: client,
        media: FixtureMedia(),
        onSessionChanged: () {},
        onLogout: () {},
        initialServer: '!haven',
        initialRoom: '!miscord',
      ),
    ),
  );
  await _settle(tester);
}

/// Taps [text] in a message, which is selectable text: pills are drawn in
/// line with the words around them.
Future<void> _tapText(WidgetTester tester, String text) async {
  final state = tester.state<EditableTextState>(
    find.byWidgetPredicate((w) => w is EditableText && w.controller.text.contains(text)),
  );
  final start = state.textEditingValue.text.indexOf(text);
  final boxes = state.renderEditable.getBoxesForSelection(
    TextSelection(baseOffset: start, extentOffset: start + text.length),
  );
  await tester.tapAt(state.renderEditable.localToGlobal(boxes.first.toRect().center));
}

// Not pumpAndSettle: the typing dots in an open channel never stop.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  testWidgets('a mention of someone opens their card in Miscord', (tester) async {
    await _open(tester, _LinkingClient());
    await _tapText(tester, '@Theo');
    await _settle(tester);
    expect(find.byType(ProfileCardView), findsOneWidget);
  });

  testWidgets('a mention in a caption is a pill too', (tester) async {
    await _open(tester, _CaptionClient());
    await _tapText(tester, '@Theo');
    await _settle(tester);
    expect(find.byType(ProfileCardView), findsOneWidget);
  });

  testWidgets('a room address we haven\'t joined offers to join it', (tester) async {
    final client = _LinkingClient();
    await _open(tester, client);
    await _tapText(tester, '#Lounge');
    await _settle(tester);
    expect(client.looked, ['#lounge:example.org']);
    expect(find.byType(LinkedRoomDialog), findsOneWidget);
    expect(find.text('The Lounge'), findsOneWidget);
    expect(find.text('Room · 42 members'), findsOneWidget);
    await tester.tap(find.text('Join room'));
    await _settle(tester);
    expect(client.joined, ['#lounge:example.org']);
  });

  testWidgets('a link to a message in one of our channels jumps to it', (tester) async {
    final client = _LinkingClient();
    await _open(tester, client);
    await _tapText(tester, 'this');
    await _settle(tester);
    expect(client.openedAround, [r'$review']);
  });
}
