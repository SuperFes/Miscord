import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/appearance_sync.dart';
import 'package:miscord/src/clock.dart';
import 'package:miscord/src/media.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/activity_settings.dart';
import 'package:miscord/src/widgets/playing_now.dart';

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

    final game = PlayingNow(game: true, name: 'HOG', since: ms(now.subtract(const Duration(hours: 2, minutes: 5))));
    expect(playingLine(game), 'Playing HOG');
    await tester.pumpWidget(_app(PlayingNowView(playing: game)));
    expect(find.text('for 2 hours'), findsOneWidget);

    // The game's art is asked for at the size it shows.
    final pictured = PlayingNow(game: true, name: 'HOG', picture: 'mxc://example.org/art');
    await tester.pumpWidget(_app(PlayingNowView(playing: pictured)));
    final art = tester.widget<MxcImage>(find.byType(MxcImage));
    expect(art.mxc, 'mxc://example.org/art');
    expect(tester.getSize(find.byType(MxcImage)), const Size.square(56));
  });
}
