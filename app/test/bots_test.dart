import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/bots.dart';

import 'screenshots/fake_client.dart';

const _hookshot = ServerBot(
  userId: '@hookshot:example.org',
  name: 'Hookshot',
  description: 'Posts webhooks and feeds',
  usage: 'Send `!hookshot webhook NAME` in the channel.',
  level: 50,
  channels: [],
);

Future<void> _show(WidgetTester tester, FakeClient client) async {
  tester.view.physicalSize = const Size(1000, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(
        body: BotsDialog(
          client: client,
          serverId: '!gamers',
          serverName: 'Gamers',
          channels: const [('!general', 'general'), ('!builds', 'builds')],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a bot is added to the channels picked, then shows how to use it', (tester) async {
    final client = FakeClient()..botsNow = [_hookshot];
    await _show(tester, client);
    expect(find.text('Hookshot'), findsOneWidget);
    expect(find.text('Not in any channel'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('Add Hookshot'), findsOneWidget);
    expect(find.textContaining('moderator rights'), findsOneWidget, reason: 'it says what the bot gets');
    final save = find.widgetWithText(FilledButton, 'Save');
    expect(tester.widget<FilledButton>(save).onPressed, isNull, reason: 'nothing picked yet');

    await tester.tap(find.text('#builds'));
    await tester.pump();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(client.botChanges, ['add @hookshot:example.org to !builds']);
    expect(find.text('In #builds'), findsOneWidget);
    expect(find.text('Send `!hookshot webhook NAME` in the channel.'), findsOneWidget);
  });

  testWidgets('unticking a channel takes the bot out of it', (tester) async {
    final client = FakeClient()
      ..botsNow = [
        const ServerBot(
          userId: '@hookshot:example.org',
          name: 'Hookshot',
          description: '',
          usage: '',
          level: 50,
          channels: ['!general', '!builds'],
        ),
      ];
    await _show(tester, client);
    expect(find.text('In #general, #builds'), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Channels'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('#general'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(client.botChanges, ['remove @hookshot:example.org from !general']);
    expect(find.text('In #builds'), findsOneWidget);
  });

  testWidgets('a homeserver without bots says so', (tester) async {
    await _show(tester, FakeClient());
    expect(find.text('Your homeserver doesn\'t offer any bots.'), findsOneWidget);
  });
}
