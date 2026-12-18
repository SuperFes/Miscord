import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/appearance_sync.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/message_tile.dart';
import 'package:miscord/src/widgets/profile_card.dart';
import 'package:miscord/src/widgets/status_dialog.dart';

class _Account implements AccountSettings {
  final incoming = StreamController<String>.broadcast();
  final saved = <Map<String, Object?>>[];

  @override
  Stream<String> watch() => incoming.stream;

  @override
  Future<void> save(String json) async => saved.add(jsonDecode(json) as Map<String, Object?>);
}

EventEntry _message({UserStatus? status, List<PlayingNow> playing = const []}) => EventEntry(
  id: const ItemId.event(r'$m'),
  sender: '@brother:x',
  senderName: 'Brother',
  timestampMs: BigInt.zero,
  isOwn: false,
  viewOnce: false,
  editable: false,
  canReply: true,
  highlighted: false,
  content: const EntryContent.text(body: 'gg', emote: false, notice: false, edited: false, emojiOnly: false),
  reactions: const [],
  sendState: const SendState.sent(),
  readBy: const [],
  playing: playing,
  status: status,
);

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  home: Material(child: child),
);

void main() {
  final actions = MessageActions(
    onReact: (_, _) {},
    onReply: (_) {},
    onEdit: (_) {},
    onDelete: (_) {},
    onNeedReply: (_) {},
    roomName: (_) => null,
  );

  testWidgets('a message shows the status it was sent with after its time', (tester) async {
    await tester.pumpWidget(
      _app(
        MessageTile(
          event: _message(
            status: UserStatus(emoji: '🎮', text: 'raiding'),
          ),
          grouped: false,
          actions: actions,
        ),
      ),
    );
    expect(find.text('🎮 raiding'), findsOneWidget);
    expect(find.byTooltip('🎮 raiding'), findsOneWidget);

    await tester.pumpWidget(_app(MessageTile(event: _message(), grouped: false, actions: actions)));
    expect(find.byType(SentStatus), findsNothing);
  });

  testWidgets('a message shows what its sender had on, a game first', (tester) async {
    await tester.pumpWidget(
      _app(
        MessageTile(
          event: _message(
            playing: const [
              PlayingNow(game: true, live: false, name: 'HOG'),
              PlayingNow(game: false, live: false, name: 'Song', artist: 'Artist'),
            ],
          ),
          grouped: false,
          actions: actions,
        ),
      ),
    );
    expect(find.text('HOG'), findsOneWidget);
    expect(find.byIcon(Icons.sports_esports_rounded), findsOneWidget);
    expect(find.byTooltip('Playing HOG\nListening to Song by Artist'), findsOneWidget);

    await tester.pumpWidget(
      _app(
        MessageTile(
          event: _message(
            playing: const [PlayingNow(game: false, live: false, name: 'Song', artist: 'Artist')],
          ),
          grouped: false,
          actions: actions,
        ),
      ),
    );
    expect(find.text('Song · Artist'), findsOneWidget);
    expect(find.byIcon(Icons.music_note_rounded), findsOneWidget);

    await tester.pumpWidget(_app(MessageTile(event: _message(), grouped: false, actions: actions)));
    expect(find.byType(SentPlaying), findsNothing);
  });

  testWidgets('the status box sets the status and puts it on messages', (tester) async {
    final account = _Account();
    UserStatus? saved;
    var saves = 0;
    await tester.pumpWidget(
      _app(
        StatusDialog(
          current: null,
          save: (status) async {
            saved = status;
            saves++;
          },
          onMessages: account,
        ),
      ),
    );
    expect(find.text('Clear after'), findsOneWidget, reason: 'when it clears can be picked from the start');
    await tester.enterText(find.byType(TextField), '  on a boss  ');
    await tester.pump();

    await tester.tap(find.text('Put my status on my messages'));
    await tester.pump();
    expect(account.saved, [
      {'enabled': true},
    ]);

    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(saves, 1);
    expect(saved?.text, 'on a boss');
    expect(saved?.emoji, '');
  });

  testWidgets('the switch follows what another device chose', (tester) async {
    final account = _Account();
    await tester.pumpWidget(_app(StatusOnMessagesSwitch(account: account)));
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isFalse);
    account.incoming.add('{"enabled": true}');
    await tester.pump();
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);
  });

  test('only an enabled setting turns it on', () {
    expect(messageStatusOn('{"enabled": true}'), isTrue);
    expect(messageStatusOn('{"enabled": "yes"}'), isFalse);
    expect(messageStatusOn('{}'), isFalse);
    expect(messageStatusOn('not json'), isFalse);
  });

  testWidgets('our own card sets the status at a click', (tester) async {
    var asked = 0;
    Widget card(UserStatus? status) => _app(
      SingleChildScrollView(
        child: ProfileCardView(
          userId: '@me:x',
          name: 'Me',
          card: status == null ? null : _card(status),
          onSetStatus: () => asked++,
        ),
      ),
    );
    await tester.pumpWidget(card(null));
    await tester.tap(find.text('Set a status'));
    expect(asked, 1);

    await tester.pumpWidget(card(UserStatus(emoji: '🍿', text: 'at the movies')));
    expect(find.text('Set a status'), findsNothing);
    await tester.tap(find.text('at the movies'));
    expect(asked, 2);
  });

  testWidgets('someone else\'s status is only shown', (tester) async {
    await tester.pumpWidget(
      _app(
        SingleChildScrollView(
          child: ProfileCardView(
            userId: '@them:x',
            card: _card(UserStatus(emoji: '', text: 'away')),
          ),
        ),
      ),
    );
    expect(find.text('away'), findsOneWidget);
    expect(find.text('Set a status'), findsNothing);
    expect(find.byIcon(Icons.edit_rounded), findsNothing);
  });
}

UserCard _card(UserStatus status) =>
    UserCard(links: const [], playing: const [], userId: '@me:x', themeColors: const [], status: status);
