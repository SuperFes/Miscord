import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/appearance_sync.dart';
import 'package:miscord/src/clock.dart';
import 'package:miscord/src/media.dart';
import 'package:miscord/src/profiles.dart';
import 'package:miscord/src/rust/api/client.dart' show ObsStatus;
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/activity_settings.dart';
import 'package:miscord/src/widgets/playing_now.dart';
import 'package:miscord/src/widgets/profile_card.dart' show UntilGone;
import 'package:miscord/src/widgets/user_panel.dart';

class _Account implements AccountSettings {
  final incoming = StreamController<String>.broadcast();
  final saved = <Map<String, Object?>>[];

  @override
  Stream<String> watch() => incoming.stream;

  @override
  Future<void> save(String json) async => saved.add(jsonDecode(json) as Map<String, Object?>);
}

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  home: Material(child: SingleChildScrollView(child: child)),
);

void main() {
  testWidgets('sharing is off until turned on, and each part follows it', (tester) async {
    final account = _Account();
    await tester.pumpWidget(_app(ActivitySettings(account: account)));
    final music = find.widgetWithText(SwitchListTile, 'Music');
    expect(tester.widget<SwitchListTile>(music).onChanged, isNull, reason: 'nothing to choose while it\'s off');

    await tester.tap(find.text('Share what you\'re playing'));
    await tester.pump();
    expect(account.saved.last['enabled'], isTrue);
    expect(account.saved.last['browsers'], isFalse, reason: 'browsers only if allowed');

    await tester.tap(music);
    await tester.pump();
    expect(account.saved.last['music'], isFalse);

    final messages = find.widgetWithText(SwitchListTile, 'On your messages too');
    expect(tester.widget<SwitchListTile>(messages).value, isFalse, reason: 'not on messages unless chosen');
    await tester.ensureVisible(messages);
    await tester.tap(messages);
    await tester.pump();
    expect(account.saved.last['messages'], isTrue);

    await tester.enterText(find.byType(TextField), '  Firefox ');
    await tester.ensureVisible(find.text('Add'));
    await tester.tap(find.text('Add'));
    await tester.pump();
    expect(account.saved.last['hidden'], ['Firefox']);
    await tester.ensureVisible(find.byTooltip('Show Firefox again'));
    await tester.tap(find.byTooltip('Show Firefox again'));
    await tester.pump();
    expect(account.saved.last['hidden'], isEmpty);
  });

  testWidgets('what another device chose shows here', (tester) async {
    final account = _Account();
    await tester.pumpWidget(_app(ActivitySettings(account: account)));
    account.incoming.add('{"enabled": true, "games": false, "hidden": ["Steam"]}');
    await tester.pump();
    expect(tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Games')).value, isFalse);
    expect(find.text('Steam'), findsOneWidget);
  });

  testWidgets('a game is added from what\'s running, named, and forgotten', (tester) async {
    final account = _Account();
    await tester.pumpWidget(
      _app(ActivitySettings(account: account, programs: () async => ['steam', 'hollow_knight', 'kate'])),
    );
    account.incoming.add('{"enabled": true}');
    await tester.pump();
    final add = find.text('Add a game');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('kate'), findsOneWidget);

    // Typing narrows what's running to choose from.
    await tester.enterText(find.widgetWithText(TextField, 'Pick one below, or type its name'), 'hollow');
    await tester.pump();
    expect(find.text('kate'), findsNothing);
    await tester.tap(find.text('hollow_knight'));
    await tester.pump();
    expect(find.text('Hollow Knight'), findsOneWidget, reason: 'a name to start from');

    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(account.saved.last['own'], [
      {'program': 'hollow_knight', 'name': 'Hollow Knight'},
    ]);
    expect(find.text('Hollow Knight'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Forget Hollow Knight'));
    await tester.tap(find.byTooltip('Forget Hollow Knight'));
    await tester.pump();
    expect(account.saved.last['own'], isEmpty);
  });

  testWidgets('no games to add where nothing\'s looked for', (tester) async {
    await tester.pumpWidget(_app(ActivitySettings(account: _Account())));
    expect(find.text('Add a game'), findsNothing);
  });

  testWidgets('games are passed on to Discord only if chosen, and only on computers', (tester) async {
    final account = _Account();
    await tester.pumpWidget(_app(ActivitySettings(account: account, programs: () async => const [])));
    account.incoming.add('{"enabled": true}');
    await tester.pump();
    final pass = find.widgetWithText(SwitchListTile, 'Hear games while Discord is open too');
    expect(tester.widget<SwitchListTile>(pass).value, isFalse, reason: 'off unless chosen');
    await tester.ensureVisible(pass);
    await tester.tap(pass);
    await tester.pump();
    expect(account.saved.last['with_discord'], isTrue);

    account.incoming.add('{"enabled": true, "games": false, "with_discord": true}');
    await tester.pump();
    expect(tester.widget<SwitchListTile>(pass).onChanged, isNull, reason: 'nothing to pass on without games');

    await tester.pumpWidget(_app(ActivitySettings(account: _Account())));
    expect(find.text('Hear games while Discord is open too'), findsNothing);
  });

  testWidgets('shown everywhere, or in the servers chosen', (tester) async {
    final account = _Account();
    await tester.pumpWidget(
      _app(
        ActivitySettings(
          account: account,
          servers: () async => [(id: '!a:x', name: 'Alpha', may: true), (id: '!b:x', name: 'Beta', may: false)],
        ),
      ),
    );
    account.incoming.add('{"enabled": true}');
    await tester.pump();
    expect(find.text('Alpha'), findsNothing, reason: 'servers listed only when it\'s server by server');

    await tester.ensureVisible(find.text('Servers you choose'));
    await tester.tap(find.text('Servers you choose'));
    await tester.pump();
    expect(account.saved.last['by_server'], isTrue);
    expect(account.saved.last['servers'], {'!a:x': true, '!b:x': true}, reason: 'nothing changes till one is off');
    expect(account.saved.last['new_servers'], isFalse, reason: 'servers joined later don\'t see it');
    expect(account.saved.last['profile'], isTrue);
    expect(find.textContaining('admins haven\'t let members'), findsOneWidget, reason: 'Beta\'s admins');

    final alpha = find.widgetWithText(SwitchListTile, 'Alpha');
    await tester.ensureVisible(alpha);
    await tester.tap(alpha);
    await tester.pump();
    expect(account.saved.last['servers'], {'!a:x': false, '!b:x': true});

    final profile = find.widgetWithText(SwitchListTile, 'Your profile');
    await tester.ensureVisible(profile);
    await tester.tap(profile);
    await tester.pump();
    expect(account.saved.last['profile'], isFalse);
  });

  test('one server turned off keeps the others as they were', () {
    final everywhere = ActivityChoices.of('{"enabled": true}');
    expect(everywhere.shownIn('!a:x'), isTrue);
    final next = everywhere.showingIn('!a:x', false, ['!a:x', '!b:x']);
    expect(next.byServer, isTrue);
    expect(next.shownIn('!a:x'), isFalse);
    expect(next.shownIn('!b:x'), isTrue);
    expect(next.shownIn('!later:x'), isFalse, reason: 'servers joined later aren\'t shown unless chosen');
    final back = ActivityChoices.of(next.toJson());
    expect(back, next);
  });

  testWidgets('a server\'s Privacy turns it off there alone', (tester) async {
    final account = _Account();
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => ServerActivityDialog(
            account: account,
            serverId: '!a:x',
            serverName: 'Alpha',
            allServers: const ['!a:x', '!b:x'],
            may: () async => true,
          ),
        ),
      ),
    );
    account.incoming.add('{"enabled": true}');
    await tester.pump();
    final show = find.widgetWithText(SwitchListTile, 'Show what you\'re playing');
    expect(tester.widget<SwitchListTile>(show).value, isTrue);
    await tester.tap(show);
    await tester.pump();
    expect(account.saved.last['by_server'], isTrue);
    expect(account.saved.last['servers'], {'!a:x': false, '!b:x': true});
  });

  test('programs go by their files\' names', () {
    expect(programKey(r'C:\Games\Hades\Hades.EXE'), 'hades');
    expect(programKey(' /usr/bin/factorio '), 'factorio');
    expect(ActivityChoices.of('{"own": [{"program": "hades.exe", "name": "Hades"}, {"program": 3}]}').own, [
      const OwnGame(program: 'hades.exe', name: 'Hades'),
    ]);
  });

  test('choices read carefully', () {
    expect(ActivityChoices.of('not json'), const ActivityChoices());
    expect(ActivityChoices.of('{"enabled": "yes", "hidden": [1, " ", "Amarok"]}').hidden, ['Amarok']);
    expect(ActivityChoices.of('{"enabled": "yes"}').enabled, isFalse);
  });

  testWidgets('a track shows how far in it is, a game how long it\'s been on', (tester) async {
    final now = DateTime(2026, 12, 12, 20);
    clock = () => now;
    addTearDown(() => clock = DateTime.now);
    BigInt ms(DateTime t) => BigInt.from(t.millisecondsSinceEpoch);
    final song = PlayingNow(
      game: false,
      live: false,
      name: 'Song',
      artist: 'Artist',
      app: 'Spotify',
      since: ms(now.subtract(const Duration(seconds: 65))),
      ends: ms(now.add(const Duration(seconds: 115))),
    );
    expect(playingLine(song), 'Listening to Song by Artist');
    expect(playingHeading(song), 'LISTENING ON SPOTIFY');
    await tester.pumpWidget(_app(PlayingNowView(playing: song)));
    expect(find.text('1:05'), findsOneWidget);
    expect(find.text('3:00'), findsOneWidget);
    // Without a cover, what kind it is.
    expect(find.byIcon(Icons.music_note_rounded), findsOneWidget);

    final game = PlayingNow(
      game: true,
      live: false,
      name: 'HOG',
      since: ms(now.subtract(const Duration(hours: 2, minutes: 5))),
    );
    expect(playingLine(game), 'Playing HOG');
    await tester.pumpWidget(_app(PlayingNowView(playing: game)));
    expect(find.text('for 2 hours'), findsOneWidget);

    // The game's art is asked for at the size it shows.
    final pictured = PlayingNow(game: true, live: false, name: 'HOG', picture: 'mxc://example.org/art');
    await tester.pumpWidget(_app(PlayingNowView(playing: pictured)));
    final art = tester.widget<MxcImage>(find.byType(MxcImage));
    expect(art.mxc, 'mxc://example.org/art');
    expect(tester.getSize(find.byType(MxcImage)), const Size.square(56));
  });

  testWidgets('what someone was playing goes when it stops counting, card open or not', (tester) async {
    var now = DateTime(2026, 12, 12, 20);
    clock = () => now;
    addTearDown(() => clock = DateTime.now);
    final until = now.add(const Duration(minutes: 3)).millisecondsSinceEpoch;
    await tester.pumpWidget(_app(UntilGone(until: until, child: const Text('Playing HOG'))));
    expect(find.text('Playing HOG'), findsOneWidget);
    now = now.add(const Duration(minutes: 3));
    await tester.pump(const Duration(minutes: 3));
    expect(find.text('Playing HOG'), findsNothing);
    // Said again, further on.
    await tester.pumpWidget(_app(UntilGone(until: until + 60000, child: const Text('Playing HOG'))));
    expect(find.text('Playing HOG'), findsOneWidget);
    // Never said: stays.
    await tester.pumpWidget(_app(const UntilGone(until: null, child: Text('Playing HOG'))));
    now = now.add(const Duration(days: 1));
    await tester.pump(const Duration(days: 1));
    expect(find.text('Playing HOG'), findsOneWidget);
  });

  testWidgets('streaming shows as Live, with a button to watch', (tester) async {
    final now = DateTime(2026, 12, 18, 20);
    clock = () => now;
    addTearDown(() => clock = DateTime.now);
    BigInt ms(DateTime t) => BigInt.from(t.millisecondsSinceEpoch);
    final live = PlayingNow(
      game: false,
      live: true,
      name: 'Live',
      app: 'OBS',
      since: ms(now.subtract(const Duration(minutes: 30))),
      link: 'https://twitch.tv/someone',
      until: ms(now.add(const Duration(minutes: 2))),
    );
    expect(playingLine(live), 'Live');
    expect(playingHeading(live), 'LIVE');
    await tester.pumpWidget(_app(PlayingNowView(playing: live)));
    expect(find.text('for 30 minutes'), findsOneWidget);
    expect(find.text('OBS'), findsOneWidget);
    expect(find.byIcon(Icons.sensors_rounded), findsOneWidget);

    final opened = <Uri>[];
    await tester.pumpWidget(_app(PlayingActions(playing: live, open: opened.add)));
    expect(find.text('Listen along'), findsNothing);
    expect(find.text('Find it'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('watch-stream')));
    expect(opened, [Uri.parse('https://twitch.tv/someone')]);

    // Beside their name in a list, while it counts.
    UserCard card(PlayingNow p) => UserCard(links: const [], userId: '@kai:x', themeColors: const [], playing: [p]);
    Widget mark(PlayingNow p) => _app(
      ProfileScope(
        store: ProfileStore.fixed([card(p)]),
        child: const LiveMark(userId: '@kai:x'),
      ),
    );
    await tester.pumpWidget(mark(live));
    expect(find.text('LIVE'), findsOneWidget);
    final game = PlayingNow(game: true, live: false, name: 'HOG');
    await tester.pumpWidget(mark(game));
    expect(find.text('LIVE'), findsNothing);
    clock = () => now.add(const Duration(minutes: 3));
    await tester.pumpWidget(mark(live));
    expect(find.text('LIVE'), findsNothing, reason: 'past when it counts');
  });

  testWidgets('the Live mark is set up on a computer: its link, OBS\'s password kept here, how OBS answers', (
    tester,
  ) async {
    final account = _Account();
    var status = ObsStatus.notFound;
    String? password;
    final obs = (status: () => status, hasPassword: () => password != null, setPassword: (String? p) => password = p);
    await tester.pumpWidget(_app(ActivitySettings(account: account, obs: obs)));
    account.incoming.add('{"enabled": true}');
    await tester.pump();
    expect(find.byKey(const ValueKey('live-link')), findsNothing, reason: 'only once it\'s on');
    await tester.tap(find.text('Live while OBS streams'));
    await tester.pump();
    expect(account.saved.last['live'], isTrue);
    account.incoming.add(jsonEncode(account.saved.last));
    await tester.pump();
    expect(find.textContaining("OBS isn't answering"), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('live-link')), ' https://twitch.tv/me ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(account.saved.last['live_link'], 'https://twitch.tv/me');

    status = ObsStatus.needsPassword;
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('has a password'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('obs-password')), 'hunter2');
    await tester.ensureVisible(find.byKey(const ValueKey('obs-password-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('obs-password-save')));
    await tester.pump();
    expect(password, 'hunter2');
    expect(account.saved.every((s) => !jsonEncode(s).contains('hunter2')), isTrue, reason: 'never in the account');
    expect(find.text('Set, and kept on this computer only'), findsOneWidget);

    status = ObsStatus.live;
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining("you're shown as live"), findsOneWidget);
  });

  group('under our name', () {
    const game = PlayingNow(game: true, live: false, name: 'HOG');
    const song = PlayingNow(game: false, live: false, name: 'Song', artist: 'Artist');
    const live = PlayingNow(game: false, live: true, name: 'Live');

    test('what\'s playing first, else the status; or the status first; or only the status', () {
      const playing = ActivityChoices();
      expect(playing.underNameOf(const [game, song], hasStatus: true), game);
      expect(playing.underNameOf(const [], hasStatus: true), isNull);
      const status = ActivityChoices(underName: UnderName.status);
      expect(status.underNameOf(const [game], hasStatus: true), isNull);
      expect(status.underNameOf(const [game], hasStatus: false), game);
      const only = ActivityChoices(underName: UnderName.statusOnly);
      expect(only.underNameOf(const [game], hasStatus: false), isNull);
    });

    test('a kind left out goes to the next playing, or to the status', () {
      const noGames = ActivityChoices(underNameHides: {PlayingKind.game});
      expect(noGames.underNameOf(const [game, song], hasStatus: false), song);
      const noMusic = ActivityChoices(underNameHides: {PlayingKind.music, PlayingKind.live});
      expect(noMusic.underNameOf(const [live, song], hasStatus: false), isNull);
    });

    test('the choice is kept with the rest, and read back', () {
      const choices = ActivityChoices(underName: UnderName.statusOnly, underNameHides: {PlayingKind.music});
      final json = jsonDecode(choices.toJson()) as Map<String, Object?>;
      expect(json['under_name'], 'status_only');
      expect(json['under_name_hides'], ['music']);
      expect(ActivityChoices.of(choices.toJson()), choices);
      final old = ActivityChoices.of('{"enabled": true, "under_name": "?", "under_name_hides": ["x", 3]}');
      expect(old.underName, UnderName.playing);
      expect(old.underNameHides, isEmpty);
    });

    testWidgets('chosen in the settings, once sharing is on', (tester) async {
      final account = _Account();
      await tester.pumpWidget(_app(ActivitySettings(account: account)));
      account.incoming.add('{"enabled": true}');
      await tester.pump();
      await tester.ensureVisible(find.text('Status first'));
      await tester.tap(find.text('Status first'));
      await tester.pump();
      expect(account.saved.last['under_name'], 'status');

      account.incoming.add(jsonEncode(account.saved.last));
      await tester.pump();
      final music = find.byKey(const ValueKey('under-name-music'));
      await tester.ensureVisible(music);
      await tester.tap(music);
      await tester.pump();
      expect(account.saved.last['under_name_hides'], ['music']);

      account.incoming.add(jsonEncode({...account.saved.last, 'under_name': 'status_only'}));
      await tester.pump();
      expect(music, findsNothing, reason: 'no kinds to pick when it never shows');
    });

    Widget panel({PlayingNow? playing, UserStatus? status}) => _app(
      UserPanel(
        userId: '@me:example.org',
        profile: const Profile(userId: '@me:example.org', displayName: 'Me'),
        verified: true,
        onVerify: () {},
        onLogout: () {},
        status: status,
        playing: playing,
      ),
    );

    testWidgets('the panel says what\'s playing, with its kind, or else the status', (tester) async {
      await tester.pumpWidget(
        panel(
          playing: game,
          status: const UserStatus(emoji: '', text: 'Busy'),
        ),
      );
      expect(find.text('Playing HOG'), findsOneWidget);
      expect(find.byIcon(Icons.sports_esports_rounded), findsOneWidget);
      expect(find.text('Busy'), findsNothing);

      await tester.pumpWidget(panel(playing: song));
      expect(find.text('Listening to Song by Artist'), findsOneWidget);
      expect(find.byIcon(Icons.music_note_rounded), findsOneWidget);

      await tester.pumpWidget(
        panel(
          status: const UserStatus(emoji: '', text: 'Busy'),
        ),
      );
      expect(find.text('Busy'), findsOneWidget);
    });
  });
}
