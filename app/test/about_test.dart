import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/about.dart';
import 'package:miscord/src/theme.dart';

void main() {
  test('versions read as releases or development builds', () {
    const release = AppVersion(version: '0.9.0', build: '123', platform: 'Linux x64');
    expect(release.label, '0.9.0 (build 123)');
    expect(release.releasePage.toString(), 'https://github.com/SuperFes/Miscord/releases/tag/v0.9.0');
    expect(release.report, 'Miscord 0.9.0 (build 123) · Linux x64');

    const ci = AppVersion(version: '0.0.0-dev.ed235cb', build: '88', platform: 'Android arm64');
    expect(ci.label, 'development build ed235cb');
    expect(ci.releasePage, isNull);

    const byHand = AppVersion(version: '0.0.0-dev', build: '1', platform: 'Linux x64');
    expect(byHand.label, 'development build');
  });

  test('the bundled licence is the repository\'s', () {
    expect(File('assets/licenses/miscord.txt').readAsStringSync(), File('../LICENSE').readAsStringSync());
  });

  test('the Rust licences are for the crates locked now', () {
    // Run scripts/rust-licenses.py after changing core/Cargo.lock.
    final lock = File('../core/Cargo.lock').readAsStringSync();
    final locked = RegExp(r'name = "matrix-sdk"\nversion = "([^"]+)"').firstMatch(lock)!.group(1);
    final entries = jsonDecode(File('assets/licenses/rust.json').readAsStringSync()) as List<Object?>;
    final crates = {
      for (final e in entries.cast<Map<String, Object?>>()) ...(e['crates']! as List<Object?>).cast<String>(),
    };
    expect(crates, contains('matrix-sdk $locked'));
    expect(crates, contains('webrtc (in WebRTC)'));
  });

  testWidgets('About lists Miscord\'s version and the licences of what it\'s built from', (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AppVersion.debugCurrent = const AppVersion(version: '0.9.0', build: '123', platform: 'Linux x64');
    addTearDown(() => AppVersion.debugCurrent = null);
    registerLicenses();

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Scaffold(body: AboutSection()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Changelog'), findsOneWidget);
    expect(find.text('What\'s new in 0.9.0, and each version before'), findsOneWidget);
    expect(find.text('Version 0.9.0 (build 123)'), findsOneWidget);

    final names = <String>{};
    await tester.runAsync(() async {
      await for (final l in LicenseRegistry.licenses) {
        names.addAll(l.packages);
      }
    });
    expect(names, containsAll(['Miscord', 'Inter (font)', 'emojibase-data', 'matrix-sdk', 'webrtc (in WebRTC)']));

    await tester.tap(find.text('Open-source licences'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(LicensePage), findsOneWidget);
  });
}
