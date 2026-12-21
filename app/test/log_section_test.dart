import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/about.dart';
import 'package:miscord/src/incoming.dart';
import 'package:miscord/src/screens/settings_screen.dart';
import 'package:miscord/src/theme.dart';

void main() {
  testWidgets('the log goes to "Share to" as a file named for the device and the moment', (tester) async {
    final dir = Directory.systemTemp.createTempSync('miscord-log');
    addTearDown(() => dir.deleteSync(recursive: true));
    final log = File('${dir.path}/miscord.log')..writeAsStringSync('joining the call\n');
    final got = <Incoming>[];
    addTearDown(IncomingHub.instance.listen(got.add));

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(body: LogSection(path: log.path)),
      ),
    );
    expect(find.text(log.path), findsOneWidget, reason: 'desktops show where it is');
    await tester.runAsync(() async {
      await tester.tap(find.text('Send in a message'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });

    final share = got.single as IncomingShare;
    final now = DateTime.now();
    final day = '${now.year}-${'${now.month}'.padLeft(2, '0')}-${'${now.day}'.padLeft(2, '0')}';
    expect(share.files.single.name, matches(RegExp('^miscord-log-linux-$day-\\d{6}\\.txt\$')));
    expect(String.fromCharCodes(share.files.single.bytes!), 'joining the call\n');
    expect(share.roomId, isNull, reason: 'the picker asks where');
  });

  testWidgets('with a collector, the log is looked over and sent there, scrubbed', (tester) async {
    final dir = Directory.systemTemp.createTempSync('miscord-log');
    addTearDown(() => dir.deleteSync(recursive: true));
    final log = File('${dir.path}/miscord.log')
      ..writeAsStringSync(
        '2026-12-21T10:00:00Z INFO joining !abc:example.org\n2026-12-21T10:00:01Z WARN the call dropped\n',
      );
    final sent = <String>[];
    AppVersion.debugCurrent = const AppVersion(version: '0.47.0', build: '1', platform: 'Linux x64');
    addTearDown(() => AppVersion.debugCurrent = null);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: LogSection(
            path: log.path,
            dsn: 'https://key@problems.example/1',
            send: (text, version) async {
              sent.add(text);
              return true;
            },
          ),
        ),
      ),
    );
    expect(find.text('Send in a message'), findsNothing);
    await tester.tap(find.text('Send to Miscord'));
    // The version comes in the test's time, the log from the disk in real time.
    for (var i = 0; i < 20 && find.text('Send the log to Miscord').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('Send the log to Miscord'), findsOneWidget);
    final shown = tester.widget<TextField>(find.byKey(const ValueKey('log-text'))).controller!.text;
    expect(shown, contains('the call dropped'));
    expect(shown, contains('<room>'), reason: 'room IDs are taken out');
    expect(shown, isNot(contains('example.org')));

    await tester.enterText(find.byKey(const ValueKey('log-said')), 'My call keeps dropping');
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Send to Miscord')));
    await tester.pumpAndSettle();
    expect(sent.single, startsWith('Log from Troubleshooting: My call keeps dropping\n'));
    expect(sent.single, contains('WARN the call dropped'));
    expect(find.text('Send the log to Miscord'), findsNothing);
  });

  test('logs saved on different devices or a moment apart don\'t share a name', () {
    expect(logFileName('android', DateTime(2026, 12, 1, 9, 5, 7)), 'miscord-log-android-2026-12-01-090507.txt');
    expect(logFileName('linux', DateTime(2026, 12, 1, 9, 5, 8)), 'miscord-log-linux-2026-12-01-090508.txt');
  });
}
