import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/l10n.dart';
import 'package:miscord/src/rust/api/client.dart';
import 'package:miscord/src/rust/api/types.dart' show DownloadProgress;
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/transcripts.dart';

class _Source implements TranscriptSource {
  bool here = false;
  final transcribed = <String>[];
  final fetches = StreamController<DownloadProgress>();
  Completer<Transcript>? answer;
  Transcript? keptOne;

  @override
  bool get haveModel => here;

  @override
  int get modelBytes => 44324067;

  @override
  Stream<DownloadProgress> fetchModel() => fetches.stream;

  @override
  Future<void> forgetModel() async => here = false;

  @override
  Future<Transcript?> kept(String sourceJson) async => keptOne;

  @override
  Future<Transcript> transcribe(String sourceJson) {
    transcribed.add(sourceJson);
    return (answer = Completer()).future;
  }
}

Widget _app(Transcripts transcripts, Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  localizationsDelegates: L.localizationsDelegates,
  home: Scaffold(
    body: TranscriptScope(transcripts: transcripts, child: child),
  ),
);

void main() {
  testWidgets('the first transcript asks to fetch the model, then is made once and shown', (tester) async {
    final source = _Source();
    final transcripts = Transcripts(source);
    await tester.pumpWidget(_app(transcripts, const VoiceTranscript(sourceJson: 'mxc://a/voice')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('voice-transcript')));
    await tester.pumpAndSettle();
    // Asks first, saying how big.
    expect(find.textContaining('44 MB'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fetch-transcript-model')));
    // Progress spins: stepped, not settled.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    source.fetches.add(DownloadProgress(received: BigInt.from(22000000), total: BigInt.from(44324067), done: false));
    await tester.pump();
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, closeTo(0.5, 0.01));
    source.here = true;
    source.fetches.add(DownloadProgress(received: BigInt.zero, done: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));

    // Then made, once, however often it's tapped meanwhile.
    expect(source.transcribed, ['mxc://a/voice']);
    expect(find.text('Listening…'), findsOneWidget);
    source.answer!.complete(const Transcript(text: 'See you at nine', language: 'en'));
    await tester.pumpAndSettle();
    expect(find.text('See you at nine'), findsOneWidget);
    expect(find.byKey(const ValueKey('voice-transcript')), findsNothing);
  });

  testWidgets('a transcript made before shows at once, and a failure says why and can be tried again', (tester) async {
    final source = _Source()
      ..here = true
      ..keptOne = const Transcript(text: 'Kept from before', language: 'en');
    final transcripts = Transcripts(source);
    await tester.pumpWidget(_app(transcripts, const VoiceTranscript(sourceJson: 'mxc://a/old')));
    await tester.pumpAndSettle();
    expect(find.text('Kept from before'), findsOneWidget);
    expect(source.transcribed, isEmpty);

    source.keptOne = null;
    await tester.pumpWidget(_app(transcripts, const VoiceTranscript(sourceJson: 'mxc://a/new')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('voice-transcript')));
    await tester.pump();
    source.answer!.completeError(Exception("This recording isn't one Miscord can read."));
    await tester.pumpAndSettle();
    expect(find.textContaining("isn't one Miscord can read"), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('voice-transcript')));
    await tester.pump();
    expect(source.transcribed, ['mxc://a/new', 'mxc://a/new']);
  });

  testWidgets('settings say whether the model is here and delete it', (tester) async {
    final source = _Source()..here = true;
    await tester.pumpWidget(_app(Transcripts(source), TranscriptSection(source: source)));
    expect(find.textContaining('is on this device (44 MB)'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('forget-transcript-model')));
    await tester.pumpAndSettle();
    expect(source.here, isFalse);
    expect(find.textContaining("isn't here yet"), findsOneWidget);
  });
}
