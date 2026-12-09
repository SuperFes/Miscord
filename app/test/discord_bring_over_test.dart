import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/client.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/discord_bring_over.dart';

const _bot = DiscordBot(id: '42', name: 'Den Mover');

DiscordBridgeStatus _signedIn(List<DiscordGuild> guilds) => DiscordBridgeStatus(
  signedIn: true,
  connected: true,
  bot: _bot,
  inviteUrl: 'https://discord.com/oauth2/authorize?client_id=42',
  guilds: guilds,
);

const _signedOut = DiscordBridgeStatus(signedIn: false, connected: false, guilds: []);

Future<String?> _open(WidgetTester tester, DiscordBridgeCalls bridge, {List<Uri>? opened}) async {
  String? result;
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => result = await showDialog<String>(
              context: context,
              builder: (_) => DiscordBringOverDialog(
                bridge: bridge,
                openUrl: (url) async {
                  opened?.add(url);
                  return true;
                },
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return result;
}

void main() {
  testWidgets('a bot with its intents off is sent back to the portal', (tester) async {
    final signedIn = <String>[];
    await _open(
      tester,
      DiscordBridgeCalls(
        status: () async => _signedOut,
        check: (token) async => DiscordTokenCheck(bot: _bot, missing: ['message_content'], inviteUrl: ''),
        signIn: (token) async {
          signedIn.add(token);
          return _signedIn([]);
        },
        signOut: () async => _signedOut,
        bringOver: (_) async => '!x:example.org',
      ),
    );
    expect(find.text('Bring over a Discord server'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('discord-token')), 'abc.def');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Den Mover still has Message Content Intent off'), findsOneWidget);
    expect(signedIn, isEmpty, reason: 'never handed to the bridge');
  });

  testWidgets('sign the bot in, wait for it to join, bring the server over', (tester) async {
    var guilds = <DiscordGuild>[];
    final opened = <Uri>[];
    final broughtOver = <String>[];
    var signedIn = false;
    String? space;
    final bridge = DiscordBridgeCalls(
      status: () async => signedIn ? _signedIn(guilds) : _signedOut,
      check: (token) async => const DiscordTokenCheck(bot: _bot, missing: [], inviteUrl: ''),
      signIn: (token) async {
        expect(token, 'abc.def');
        signedIn = true;
        return _signedIn(guilds);
      },
      signOut: () async => _signedOut,
      bringOver: (guild) async {
        broughtOver.add(guild);
        return '!den:example.org';
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => space = await showDialog<String>(
                context: context,
                builder: (_) => DiscordBringOverDialog(
                  bridge: bridge,
                  openUrl: (url) async {
                    opened.add(url);
                    return true;
                  },
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open the Developer Portal'));
    await tester.enterText(find.byKey(const Key('discord-token')), '  abc.def ');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Pick the server'), findsOneWidget);
    expect(find.textContaining('Add Den Mover to your Discord server'), findsOneWidget);
    expect(find.textContaining('Waiting for the bot to join one'), findsOneWidget);

    await tester.tap(find.text('Add the bot to a Discord server'));
    guilds = [const DiscordGuild(id: '7', name: 'The Den', icon: '')];
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('The Den'), findsOneWidget);
    expect(opened.map((u) => u.host), ['discord.com', 'discord.com']);

    await tester.tap(find.text('The Den'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bring over'));
    await tester.pumpAndSettle();
    expect(broughtOver, ['7']);
    expect(space, '!den:example.org');
  });

  testWidgets('the link to add the bot is there while the bridge is still connecting', (tester) async {
    final opened = <Uri>[];
    // Signed in, but the bridge doesn't know the bot yet: no link from it.
    const connecting = DiscordBridgeStatus(signedIn: false, connected: false, guilds: []);
    await _open(
      tester,
      DiscordBridgeCalls(
        status: () async => connecting,
        check: (token) async => const DiscordTokenCheck(
          bot: _bot,
          missing: [],
          inviteUrl: 'https://discord.com/oauth2/authorize?client_id=4242',
        ),
        signIn: (token) async => connecting,
        signOut: () async => _signedOut,
        bringOver: (_) async => '!x:example.org',
      ),
      opened: opened,
    );
    await tester.enterText(find.byKey(const Key('discord-token')), 'abc.def');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Pick the server'), findsOneWidget);
    await tester.tap(find.text('Add the bot to a Discord server'));
    expect(opened.single.queryParameters['client_id'], '4242');
  });

  testWidgets('a server brought over already is opened, not brought again', (tester) async {
    final relaysFor = <String>[];
    final result = _open(
      tester,
      DiscordBridgeCalls(
        status: () async => _signedIn([const DiscordGuild(id: '7', name: 'The Den', icon: '', space: '!den:x')]),
        check: (_) async => throw UnimplementedError(),
        signIn: (_) async => throw UnimplementedError(),
        signOut: () async => _signedOut,
        bringOver: (_) async => throw StateError('brought over twice'),
        setUpRelays: (space) async {
          relaysFor.add(space);
          return 0;
        },
      ),
    );
    await result;
    expect(find.text('Brought over already'), findsOneWidget);
    await tester.tap(find.text('The Den'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open it'));
    await tester.pumpAndSettle();
    expect(find.text('Pick the server'), findsNothing);
    expect(relaysFor, ['!den:x'], reason: 'channels without a relay are caught up on');
  });
}
