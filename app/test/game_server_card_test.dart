import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/game_server_card.dart';

GameServerStatus _status({bool up = true}) => GameServerStatus(
  game: 'minecraft',
  address: 'mc.example.org',
  name: 'Survival',
  up: up,
  players: 4,
  max: 20,
  map: '',
  motd: 'A friendly world',
  version: '1.21.4',
  sinceMs: BigInt.from(DateTime(2026, 12, 18, 14, 5).millisecondsSinceEpoch),
);

Future<void> _show(WidgetTester tester, GameServerStatus status) => tester.pumpWidget(
  MaterialApp(
    theme: buildTheme(Brightness.dark),
    home: Scaffold(body: GameServerCard(status: status)),
  ),
);

void main() {
  testWidgets('an up server says who is playing, and its address copies', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    await _show(tester, _status());
    expect(find.text('Survival'), findsOneWidget);
    expect(find.text('Up'), findsOneWidget);
    expect(find.textContaining('4 of 20 playing'), findsOneWidget);
    expect(find.text('A friendly world · 1.21.4'), findsOneWidget);
    expect(find.textContaining('since Dec 18'), findsOneWidget);
    await tester.tap(find.byTooltip('Copy address'));
    await tester.pump();
    expect(copied, ['mc.example.org']);
  });

  testWidgets('a server that is down says so, without players', (tester) async {
    await _show(tester, _status(up: false));
    expect(find.text('Not answering'), findsOneWidget);
    expect(find.textContaining('playing'), findsNothing);
  });
}
