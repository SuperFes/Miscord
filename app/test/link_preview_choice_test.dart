import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/link_preview_choice.dart';

import 'screenshots/fake_client.dart';

// Not pumpAndSettle: the typing dots in an open channel never stop.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  testWidgets('a channel\'s menu chooses its link previews just for us', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = FakeClient();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
        home: HomeScreen(
          client: client,
          media: FixtureMedia(),
          onSessionChanged: () {},
          onLogout: () {},
          initialServer: '!haven',
          initialRoom: '!miscord',
        ),
      ),
    );
    await _settle(tester);

    Future<void> choose(String option) async {
      await tester.tap(find.text('general'), buttons: kSecondaryButton);
      await _settle(tester);
      await tester.tap(find.text('Link previews…'));
      await _settle(tester);
      expect(find.byType(LinkPreviewChoiceDialog), findsOneWidget);
      await tester.tap(find.text(option));
      await tester.tap(find.text('Save'));
      await _settle(tester);
    }

    await choose('Off');
    expect(client.ownLinkPreviewsNow, {'!general': false});

    // The dialog starts on what was chosen, and can go back to the default.
    await tester.tap(find.text('general'), buttons: kSecondaryButton);
    await _settle(tester);
    await tester.tap(find.text('Link previews…'));
    await _settle(tester);
    expect(find.text('Default (on)'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await _settle(tester);
    await choose('Default (on)');
    expect(client.ownLinkPreviewsNow, {'!general': null});
  });
}
