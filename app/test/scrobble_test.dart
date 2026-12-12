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
}) => ScrobbleView(
  locked: locked,
  listenbrainzConnected: connected,
  listenbrainzUser: user,
  listenbrainzUrl: url,
  listenbrainzRejected: rejected,
  skipPlayers: skip,
  waiting: waiting,
);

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
    expect(find.text('Not connected'), findsOneWidget);

    await tester.tap(find.text('Connect'));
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
    await tester.tap(find.text('Disconnect'));
    await tester.pump();
    expect(s.disconnects, 1);
  });

  testWidgets('a token turned away asks to connect again', (tester) async {
    final s = _Scrobbling();
    await tester.pumpWidget(_app(ScrobbleSettings(scrobbling: s)));
    s.views.add(_view(connected: true, user: 'me', rejected: true));
    await tester.pump();
    expect(find.text('Connected as me · The token stopped working: connect again'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Connect'), findsOneWidget);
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
}
