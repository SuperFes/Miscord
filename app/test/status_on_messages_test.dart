import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/appearance_sync.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/message_tile.dart';
import 'package:miscord/src/widgets/status_dialog.dart';

class _Account implements AccountSettings {
  final incoming = StreamController<String>.broadcast();
  final saved = <Map<String, Object?>>[];

  @override
  Stream<String> watch() => incoming.stream;

  @override
  Future<void> save(String json) async => saved.add(jsonDecode(json) as Map<String, Object?>);
}

EventEntry _message({UserStatus? status}) => EventEntry(
  id: const ItemId.event(r'$m'),
  sender: '@brother:x',
  senderName: 'Brother',
  timestampMs: BigInt.zero,
  isOwn: false,
  editable: false,
  canReply: true,
  highlighted: false,
  content: const EntryContent.text(body: 'gg', emote: false, notice: false, edited: false, emojiOnly: false),
  reactions: const [],
  sendState: const SendState.sent(),
  readBy: const [],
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
    expect(find.text('Clear after'), findsNothing, reason: 'nothing to clear yet');
    await tester.enterText(find.byType(TextField), '  on a boss  ');
    await tester.pump();
    expect(find.text('Clear after'), findsOneWidget);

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
}
