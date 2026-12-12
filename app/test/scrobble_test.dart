import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/scrobble_settings.dart';

ScrobbleView _view({
  bool locked = false,
  bool connected = false,
  String? user,
  String? url,
  bool rejected = false,
  List<String> skip = const [],
  int waiting = 0,
  bool lastFm = false,
  String? lastFmUser,
  bool lastFmRejected = false,
  int lastFmWaiting = 0,
  bool showHeard = false,
}) => ScrobbleView(
  locked: locked,
  listenbrainzConnected: connected,
  listenbrainzUser: user,
  listenbrainzUrl: url,
  listenbrainzRejected: rejected,
  skipPlayers: skip,
  waiting: waiting,
  lastfmConnected: lastFm,
  lastfmUser: lastFmUser,
  lastfmRejected: lastFmRejected,
  lastfmWaiting: lastFmWaiting,
  showHeard: showHeard,
);

/// The button on a service's row.
Finder _on(String service, String button) =>
    find.descendant(of: find.widgetWithText(ListTile, service), matching: find.widgetWithText(TextButton, button));

/// Finishing failing, with what it says.
class _Fail {
  const _Fail(this.message);

  final String message;
}

class _Scrobbling implements Scrobbling {
  final views = StreamController<ScrobbleView>.broadcast();
  final connects = <(String, String?)>[];
  final skips = <List<String>>[];
  int disconnects = 0;
  Object? failWith;

  @override
  Stream<ScrobbleView> watch() => views.stream;

  @override
  Future<String> connectListenBrainz(String token, String? url) async {
    if (failWith case final e?) throw e;
    connects.add((token, url));
    return 'lb-user';
  }

  @override
  Future<void> disconnectListenBrainz() async => disconnects++;

  @override
  Future<void> setSkipPlayers(List<String> players) async => skips.add(players);

  final begins = <(String, String, String?)>[];
  final opened = <Uri>[];
  final shows = <bool>[];
  int lastFmDisconnects = 0;

  /// What finishing says, in turn.
  final finishes = <Object?>[];

  @override
  Future<String> beginLastFm(String key, String secret, String? url) async {
    if (failWith case final e?) throw e;
    begins.add((key, secret, url));
    return 'https://www.last.fm/api/auth/?api_key=$key&token=t';
  }

  @override
  Future<String?> finishLastFm() async {
    final next = finishes.isEmpty ? null : finishes.removeAt(0);
    if (next case _Fail(:final message)) throw message;
    return next as String?;
  }

  @override
  Future<void> disconnectLastFm() async => lastFmDisconnects++;

  @override
  Future<void> setShowHeard(bool on) async => shows.add(on);

  @override
  Future<void> open(Uri url) async => opened.add(url);
}

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  home: Material(child: SingleChildScrollView(child: child)),
);

void main() {
  testWidgets('ListenBrainz is connected with a token, checked before the dialog closes', (tester) async {
    final s = _Scrobbling();
    await tester.pumpWidget(_app(ScrobbleSettings(scrobbling: s)));
    s.views.add(_view());
    await tester.pump();
    expect(find.text('Not connected'), findsNWidgets(2));

    await tester.tap(_on('ListenBrainz', 'Connect'));
    await tester.pumpAndSettle();
    final connect = find.widgetWithText(FilledButton, 'Connect');
    final fields = find.descendant(of: find.byType(ListenBrainzDialog), matching: find.byType(TextField));
    expect(tester.widget<FilledButton>(connect).onPressed, isNull, reason: 'nothing to send yet');

    s.failWith = 'That token isn\'t one the server knows';
    await tester.enterText(fields.first, ' bad ');
    await tester.pump();
    await tester.tap(connect);
    await tester.pumpAndSettle();
    expect(find.textContaining('server knows'), findsOneWidget);
    expect(find.text('Connect ListenBrainz'), findsOneWidget, reason: 'the dialog stays to try again');

    s.failWith = null;
    await tester.enterText(fields.first, 'good');
    await tester.enterText(fields.at(1), 'https://maloja.example/apis/listenbrainz');
    await tester.tap(connect);
    await tester.pumpAndSettle();
    expect(s.connects, [('good', 'https://maloja.example/apis/listenbrainz')]);
    expect(find.text('Connect ListenBrainz'), findsNothing);

    s.views.add(_view(connected: true, user: 'lb-user', url: 'https://maloja.example/apis/listenbrainz', waiting: 3));
    await tester.pump();
    // The dialog's last frame first.
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.text('Connected as lb-user on https://maloja.example/apis/listenbrainz · 3 listens waiting to send'),
      findsOneWidget,
    );
    await tester.tap(_on('ListenBrainz', 'Disconnect'));
    await tester.pump();
    expect(s.disconnects, 1);
  });

  testWidgets('a token turned away asks to connect again', (tester) async {
    final s = _Scrobbling();
    await tester.pumpWidget(_app(ScrobbleSettings(scrobbling: s)));
    s.views.add(_view(connected: true, user: 'me', rejected: true));
    await tester.pump();
    expect(find.text('Connected as me · The token stopped working: connect again'), findsOneWidget);
    expect(_on('ListenBrainz', 'Connect'), findsOneWidget);
  });

  testWidgets('players are left to scrobble on their own', (tester) async {
    final s = _Scrobbling();
    await tester.pumpWidget(_app(ScrobbleSettings(scrobbling: s)));
    s.views.add(_view(skip: ['Amarok']));
    await tester.pump();
    await tester.enterText(find.byType(TextField), ' Spotify ');
    await tester.tap(find.widgetWithText(TextButton, 'Add'));
    await tester.pump();
    expect(s.skips.last, ['Amarok', 'Spotify']);
    await tester.enterText(find.byType(TextField), 'amarok');
    await tester.tap(find.widgetWithText(TextButton, 'Add'));
    await tester.pump();
    expect(s.skips, hasLength(1), reason: 'already left to it');
    await tester.tap(find.byTooltip('Scrobble Amarok here'));
    await tester.pump();
    expect(s.skips.last, isEmpty);
  });

  testWidgets('without the key, nothing can be changed here yet', (tester) async {
    final s = _Scrobbling();
    await tester.pumpWidget(_app(ScrobbleSettings(scrobbling: s)));
    s.views.add(_view(locked: true));
    await tester.pump();
    expect(find.textContaining('doesn\'t have the key'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Connect'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
  });

  testWidgets('Last.fm is connected with your own key, approved in the browser', (tester) async {
    final s = _Scrobbling();
    await tester.pumpWidget(_app(ScrobbleSettings(scrobbling: s)));
    s.views.add(_view());
    await tester.pump();
    await tester.tap(_on('Last.fm', 'Connect'));
    await tester.pumpAndSettle();
    final dialog = find.byType(LastFmDialog);
    final fields = find.descendant(of: dialog, matching: find.byType(TextField));
    final go = find.widgetWithText(FilledButton, 'Continue');
    await tester.enterText(fields.first, ' key ');
    await tester.pump();
    expect(tester.widget<FilledButton>(go).onPressed, isNull, reason: 'the secret too');
    await tester.enterText(fields.at(1), 'secret');
    await tester.pump();

    s.finishes.addAll([null, 'lf-user']);
    await tester.tap(go);
    await tester.pump();
    expect(s.begins, [('key', 'secret', null)]);
    expect(s.opened.single.host, 'www.last.fm');
    expect(find.text('Waiting for Last.fm'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(dialog, findsOneWidget, reason: 'not approved yet');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);

    s.views.add(_view(lastFm: true, lastFmUser: 'lf-user', lastFmWaiting: 1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Connected as lf-user · 1 listen waiting to send'), findsOneWidget);
    await tester.ensureVisible(_on('Last.fm', 'Disconnect'));
    await tester.tap(_on('Last.fm', 'Disconnect'));
    await tester.pump();
    expect(s.lastFmDisconnects, 1);
  });

  testWidgets('an approval gone stale goes back to the key', (tester) async {
    final s = _Scrobbling();
    await tester.pumpWidget(_app(ScrobbleSettings(scrobbling: s)));
    s.views.add(_view());
    await tester.pump();
    await tester.tap(_on('Last.fm', 'Connect'));
    await tester.pumpAndSettle();
    final fields = find.descendant(of: find.byType(LastFmDialog), matching: find.byType(TextField));
    await tester.enterText(fields.first, 'key');
    await tester.enterText(fields.at(1), 'secret');
    await tester.pump();
    s.finishes.add(const _Fail('That took too long: start connecting again'));
    await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(find.textContaining('took too long'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Continue'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('what a scrobbler says is shown only once one is connected', (tester) async {
    final s = _Scrobbling();
    await tester.pumpWidget(_app(ScrobbleSettings(scrobbling: s, playersHere: false)));
    s.views.add(_view());
    await tester.pump();
    final show = find.byType(SwitchListTile);
    expect(tester.widget<SwitchListTile>(show).onChanged, isNull);
    expect(find.text('Left to the player'), findsNothing, reason: 'a phone has no players to leave');
    expect(find.textContaining('This phone can\'t see'), findsOneWidget);

    s.views.add(_view(lastFm: true, lastFmUser: 'me'));
    await tester.pump();
    await tester.pump();
    expect(tester.widget<SwitchListTile>(show).onChanged, isNotNull, reason: 'enabled');
    await tester.ensureVisible(show);
    await tester.tap(show);
    await tester.pump();
    expect(s.shows, [true]);
  });
}
