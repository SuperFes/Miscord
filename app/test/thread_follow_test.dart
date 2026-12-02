import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/threads.dart';

import 'screenshots/fake_client.dart';

void main() {
  testWidgets('the bell follows and unfollows a thread, and replying follows it', (tester) async {
    tester.view.physicalSize = const Size(500, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = FakeClient();
    final errors = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        // Desktop, where Enter sends.
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
        home: Scaffold(
          body: ThreadPanel(
            client: client,
            roomId: '!r',
            rootId: r'$root',
            title: 'A thread',
            roomName: 'general',
            kind: TimelineKind.serverChannel,
            resolveRoom: (_) => null,
            onClose: () {},
            onError: errors.add,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byTooltip('Follow thread: every reply notifies'), findsOneWidget);

    await tester.tap(find.byType(FollowButton));
    await tester.pump(const Duration(milliseconds: 500));
    expect(client.followed, {r'!r/$root'});
    expect(find.byTooltip('Unfollow thread'), findsOneWidget);

    await tester.tap(find.byType(FollowButton));
    await tester.pump(const Duration(milliseconds: 500));
    expect(client.followed, isEmpty);

    await tester.enterText(find.byType(TextField).last, 'me too');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byTooltip('Unfollow thread'), findsOneWidget, reason: 'replying follows it');
    expect(errors, isEmpty);
  });
}
