import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/message_tile.dart';
import 'package:miscord/src/widgets/profile_card.dart';

const _ghost = '@discord_4242:miscord.me';
const _ann = '@ann:miscord.me';

EventEntry _fromDiscord() => EventEntry(
  id: const ItemId.event(r'$old'),
  sender: _ghost,
  senderName: 'ann_on_discord',
  timestampMs: BigInt.from(DateTime(2026, 11, 2, 20).millisecondsSinceEpoch),
  isOwn: false,
  viewOnce: false,
  editable: false,
  canReply: true,
  highlighted: false,
  content: const EntryContent.text(body: 'gg', emote: false, notice: false, edited: false, emojiOnly: false),
  reactions: const [],
  sendState: const SendState.sent(),
  readBy: const [],
  playing: const [],
);

Widget _tile({required String? now, required List<String> opened}) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  home: Material(
    child: MessageTile(
      event: _fromDiscord(),
      grouped: false,
      actions: MessageActions(
        onReact: (_, _) {},
        onReply: (_) {},
        onEdit: (_) {},
        onDelete: (_) {},
        onNeedReply: (_) {},
        roomName: (_) => null,
        onShowProfile: (userId, _) => opened.add(userId),
        memberOf: (id) => switch (id) {
          _ghost => Member(userId: _ghost, name: 'ann_on_discord', nowKnownAs: now),
          _ann => const Member(userId: _ann, name: 'Ann'),
          _ => null,
        },
      ),
    ),
  ),
);

void main() {
  testWidgets('an old message from Discord says who its sender is now, and opens them', (tester) async {
    final opened = <String>[];
    await tester.pumpWidget(_tile(now: _ann, opened: opened));
    expect(find.text('DISCORD'), findsOneWidget);
    expect(find.text('now Ann'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('now-known-as')));
    expect(opened, [_ann]);
  });

  testWidgets('someone still on Discord has no "now"', (tester) async {
    await tester.pumpWidget(_tile(now: null, opened: []));
    expect(find.text('DISCORD'), findsOneWidget);
    expect(find.byKey(const ValueKey('now-known-as')), findsNothing);
  });

  testWidgets('their profile says who they are on Miscord now', (tester) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProfileCardView(
              userId: _ghost,
              name: 'ann_on_discord',
              nowKnownAs: (userId: _ann, name: 'Ann'),
              onOpenNow: () => opened++,
            ),
          ),
        ),
      ),
    );
    expect(find.text('NOW ON MISCORD'), findsOneWidget);
    expect(find.text('Ann  ·  $_ann'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('profile-now-known-as')));
    expect(opened, 1);
  });
}
