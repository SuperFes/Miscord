import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/client.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/discord_moving.dart';

DiscordMoved _moved({int moved = 2, bool readOnly = false, bool commands = true}) => DiscordMoved(
  members: 40,
  invited: 20,
  moved: moved,
  people: [for (var i = 0; i < moved; i++) DiscordMover(name: 'Person $i', userId: '@p$i:example.org')],
  readOnly: readOnly,
  commands: commands,
);

void main() {
  group('a Discord person\'s link', () {
    test('its code', () {
      expect(discordJoinCode(' https://matrix.example.org:8443/discord/join/AbC-12_x?x=1 '), 'AbC-12_x');
      expect(discordJoinCode('https://matrix.example.org/discord/join/c.json'), 'c');
      for (final not in [
        'https://matrix.example.org/discord/join/',
        'https://x.org/join/c',
        '#den:example.org',
        'https://matrix.to/#/#den:example.org',
      ]) {
        expect(discordJoinCode(not), isNull, reason: not);
      }
    });
  });

  testWidgets('moving: the count, telling everyone, closing Discord\'s side', (tester) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final asked = <String>[];
    var state = _moved();
    final calls = DiscordMoveCalls(
      moved: () async => state,
      announce: () async {
        asked.add('announce');
        return state;
      },
      sendLinks: () async {
        asked.add('links');
        return 18;
      },
      setReadOnly: (on) async {
        asked.add('read only $on');
        return state = _moved(readOnly: on);
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDiscordMoveDialog(context, calls: calls, serverName: 'The Den'),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('2 of 40 have moved'), findsOneWidget);
    expect(find.text('20 have their own link.'), findsOneWidget);
    expect(find.textContaining('is now @p1:example.org', findRichText: true), findsOneWidget);
    expect(find.textContaining('miscord there'), findsOneWidget);

    await tester.tap(find.text('Post in Discord'));
    await tester.pumpAndSettle();
    expect(find.text('Posted in Discord.'), findsOneWidget);

    await tester.tap(find.text('DM everyone'));
    await tester.pumpAndSettle();
    expect(find.text('Sending 18 links, a second apart.'), findsOneWidget);

    await tester.ensureVisible(find.text('Read only on Discord'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Read only on Discord'));
    await tester.pumpAndSettle();
    expect(asked, ['announce', 'links', 'read only true']);
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);
  });

  testWidgets('without /miscord, links come by DM', (tester) async {
    final calls = DiscordMoveCalls(
      moved: () async => _moved(moved: 0, commands: false),
      announce: () async => throw Exception('The bot couldn\'t post in the Discord server'),
      sendLinks: () async => 0,
      setReadOnly: (_) async => _moved(),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: DiscordMoveDialog(calls: calls, serverName: 'The Den'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('0 of 40 have moved'), findsOneWidget);
    expect(find.textContaining('links come by DM'), findsOneWidget);
    await tester.tap(find.text('Post in Discord'));
    await tester.pumpAndSettle();
    expect(find.textContaining('couldn\'t post'), findsOneWidget);
    await tester.tap(find.text('DM everyone'));
    await tester.pumpAndSettle();
    expect(find.text('Everyone on Discord has their link already.'), findsOneWidget);
  });
}
