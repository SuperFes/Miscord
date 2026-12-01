import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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

  test('logs saved on different devices or a moment apart don\'t share a name', () {
    expect(logFileName('android', DateTime(2026, 12, 1, 9, 5, 7)), 'miscord-log-android-2026-12-01-090507.txt');
    expect(logFileName('linux', DateTime(2026, 12, 1, 9, 5, 8)), 'miscord-log-linux-2026-12-01-090508.txt');
  });
}
