import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';

import 'screenshots/fake_client.dart';

void main() {
  testWidgets('a dropped connection only shows once it lasts', (tester) async {
    final sync = StreamController<SyncStatus>();
    addTearDown(sync.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: HomeScreen(
          client: FakeClient(sync: sync.stream),
          media: FixtureMedia(),
          onSessionChanged: () {},
          onLogout: () {},
        ),
      ),
    );

    sync.add(const SyncStatus.reconnecting(message: 'error sending request'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Reconnecting…'), findsNothing);

    // Back before the grace period ends: nothing shown, even later.
    sync.add(const SyncStatus.running());
    await tester.pump(const Duration(seconds: 10));
    expect(find.text('Reconnecting…'), findsNothing);

    sync.add(const SyncStatus.reconnecting(message: 'error sending request'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Reconnecting…'), findsOneWidget);
    expect(find.textContaining('Sync stopped'), findsNothing);

    sync.add(const SyncStatus.running());
    await tester.pump();
    expect(find.text('Reconnecting…'), findsNothing);

    sync.add(const SyncStatus.failed(message: 'M_UNKNOWN_TOKEN'));
    await tester.pump();
    expect(find.textContaining('Sync stopped'), findsOneWidget);
  });
}
