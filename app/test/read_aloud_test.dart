import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/l10n/app_localizations.dart';
import 'package:miscord/src/read_aloud.dart';
import 'package:miscord/src/streamer_mode.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/read_aloud_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Notes what it's asked to say.
class _Voices implements Voices {
  _Voices({this.there = true, this.piper = false});

  final bool there;

  /// Piper's voices are offered; Joe's fetched once asked.
  final bool piper;
  final installed = <String>{};
  final fetches = <String, StreamController<DownloadProgress>>{};
  final said = <(String, String?, double)>[];
  int stopped = 0;

  @override
  Future<bool> available() async => there;

  @override
  Future<List<SpeechVoice>> voices(String? language) async => [
    if (there) ...[
      SpeechVoice(id: 'en-1', name: 'Ada', language: 'en-GB'),
      if (language == null) SpeechVoice(id: 'fr-1', name: 'Amélie', language: 'fr-FR'),
    ],
  ];

  @override
  Future<bool> speak(String text, String? voice, double rate) async {
    said.add((text, voice, rate));
    return true;
  }

  @override
  Future<void> stop() async => stopped++;

  @override
  List<PiperVoice> piperVoices() => [
    if (piper)
      for (final (key, name) in [('en_US-joe-medium', 'Joe'), ('en_US-sam-medium', 'Sam')])
        PiperVoice(
          key: key,
          name: name,
          language: 'en-US',
          licence: 'CC0',
          bytes: BigInt.from(63228268),
          installed: installed.contains(key),
        ),
  ];

  @override
  Stream<DownloadProgress> fetchPiper(String key) => (fetches[key] = StreamController()).stream;

  @override
  Future<void> forgetPiper(String key) async => installed.remove(key);
}

SpokenMessage _message({
  String room = '!general:x',
  String id = r'$1',
  String body = 'gg everyone',
  bool tts = false,
  bool direct = false,
}) => SpokenMessage(
  roomId: room,
  eventId: id,
  senderId: '@kai:x',
  senderName: 'Kai',
  body: body,
  isDirect: direct,
  tts: tts,
);

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  localizationsDelegates: L.localizationsDelegates,
  supportedLocales: L.supportedLocales,
  home: Material(child: SingleChildScrollView(child: child)),
);

void main() {
  final reader = ReadAloud.instance;
  late _Voices voices;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    StreamerMode.instance.reset();
    reader.reset();
    voices = _Voices();
    reader.voicesForTest = voices;
  });

  test('a room being read is read, whoever sent it and whatever channel is open', () async {
    await reader.setReading('!general:x', true, name: '#general');
    await reader.heard(_message(), open: false);
    expect(voices.said.single.$1, 'Kai said gg everyone');
    expect(reader.nameOf('!general:x'), '#general');
  });

  test('a /tts message is read only where its channel is open, and while let be', () async {
    await reader.heard(_message(id: r'$a', tts: true), open: false);
    expect(voices.said, isEmpty);
    await reader.heard(_message(id: r'$b', tts: true), open: true);
    expect(voices.said, hasLength(1));
    await reader.setTts(false);
    await reader.heard(_message(id: r'$c', tts: true), open: true);
    expect(voices.said, hasLength(1));
  });

  test('other messages in rooms not being read aren\'t', () async {
    await reader.heard(_message(), open: true);
    expect(voices.said, isEmpty);
  });

  test('a message is read once', () async {
    await reader.setReading('!general:x', true);
    await reader.heard(_message(), open: true);
    await reader.heard(_message(), open: true);
    expect(voices.said, hasLength(1));
  });

  test('DMs aren\'t read while streamer mode hides messages', () async {
    await reader.setReading('!dm:x', true);
    StreamerMode.instance.set(true);
    await reader.heard(_message(room: '!dm:x', direct: true), open: true);
    expect(voices.said, isEmpty);
    StreamerMode.instance.set(false);
    await reader.heard(_message(room: '!dm:x', id: r'$2', direct: true), open: true);
    expect(voices.said, hasLength(1));
  });

  test('without names, links said as such, at the voice and pace picked', () async {
    await reader.setNames(false);
    await reader.setVoice('en-1');
    await reader.setRate(1.5);
    await reader.setReading('!general:x', true);
    await reader.heard(_message(body: 'look https://example.org/a?b=c now'), open: true);
    expect(voices.said.single, ('look a link now', 'en-1', 1.5));
  });

  test('stopping reading a room stops what\'s being said, and it\'s kept', () async {
    await reader.setReading('!general:x', true, name: '#general');
    await reader.setReading('!general:x', false);
    expect(voices.stopped, 1);
    expect(reader.rooms, isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('read_aloud.rooms'), isEmpty);

    await reader.setReading('!b:x', true, name: '#b');
    reader.reset();
    await reader.load();
    expect(reader.rooms, {'!b:x'});
    expect(reader.nameOf('!b:x'), '#b');
  });

  testWidgets('settings list the rooms read, and try the voice', (tester) async {
    await reader.setReading('!general:x', true, name: '#general');
    await tester.pumpWidget(_app(ReadAloudSettings()));
    await tester.pumpAndSettle();
    expect(find.text('#general'), findsOneWidget);
    expect(find.byKey(const ValueKey('read-aloud-no-rooms')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('read-aloud-try')));
    await tester.pump();
    expect(voices.said.single.$1, 'This is how messages will sound.');

    await tester.tap(find.byTooltip('Stop reading it'));
    await tester.pumpAndSettle();
    expect(reader.rooms, isEmpty);
    expect(find.byKey(const ValueKey('read-aloud-no-rooms')), findsOneWidget);
  });

  testWidgets('a voice is picked from those in the app\'s language, or all', (tester) async {
    await tester.pumpWidget(_app(ReadAloudSettings()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('read-aloud-voice')));
    await tester.pumpAndSettle();
    expect(find.text('Ada'), findsOneWidget);
    expect(find.text('Amélie'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('voice-all-languages')));
    await tester.pumpAndSettle();
    expect(find.text('Amélie'), findsOneWidget);
    await tester.tap(find.text('Amélie'));
    await tester.pumpAndSettle();
    expect(reader.voice, 'fr-1');
    expect(find.text('Amélie'), findsOneWidget);
  });

  testWidgets('with no voices, it says so', (tester) async {
    reader.voicesForTest = _Voices(there: false);
    await tester.pumpWidget(_app(ReadAloudSettings()));
    await tester.pumpAndSettle();
    expect(find.textContaining('There are no voices to read with'), findsOneWidget);
    final tryIt = tester.widget<ButtonStyleButton>(find.byKey(const ValueKey('read-aloud-try')));
    expect(tryIt.onPressed, isNull);
  });

  testWidgets('a natural voice is fetched, picked if none was, and removed', (tester) async {
    final piper = _Voices(piper: true);
    reader.voicesForTest = piper;
    await tester.pumpWidget(_app(ReadAloudSettings()));
    await tester.pumpAndSettle();
    expect(find.text('Natural voices'), findsOneWidget);
    expect(find.text('en-US · CC0 · 63.2 MB'), findsNWidgets(2));

    await tester.tap(find.byKey(const ValueKey('piper-get-en_US-joe-medium')));
    await tester.pump();
    piper.fetches['en_US-joe-medium']!.add(
      DownloadProgress(received: BigInt.from(31614134), total: BigInt.from(63228268), done: false),
    );
    await tester.pump();
    final spinner = tester.widget<CircularProgressIndicator>(
      find.descendant(
        of: find.byKey(const ValueKey('piper-en_US-joe-medium')),
        matching: find.byType(CircularProgressIndicator),
      ),
    );
    expect(spinner.value, closeTo(0.5, 0.01));

    piper.installed.add('en_US-joe-medium');
    piper.fetches['en_US-joe-medium']!.add(DownloadProgress(received: BigInt.zero, done: true));
    await tester.pumpAndSettle();
    expect(reader.voice, 'piper:en_US-joe-medium');

    await tester.tap(find.byKey(const ValueKey('piper-try-en_US-joe-medium')));
    await tester.pump();
    expect(piper.said.last.$2, 'piper:en_US-joe-medium');

    await tester.tap(find.byKey(const ValueKey('piper-remove-en_US-joe-medium')));
    await tester.pumpAndSettle();
    expect(reader.voice, isNull);
    expect(find.byKey(const ValueKey('piper-get-en_US-joe-medium')), findsOneWidget);
  });

  testWidgets('natural voices aren\'t offered where there are none', (tester) async {
    await tester.pumpWidget(_app(ReadAloudSettings()));
    await tester.pumpAndSettle();
    expect(find.text('Natural voices'), findsNothing);
  });
}
