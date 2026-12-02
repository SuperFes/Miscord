import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/screens/settings_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/timeline_controller.dart';

import 'screenshots/fake_client.dart';

void main() {
  testWidgets('privacy switches and link previews are saved as they change', (tester) async {
    final client = FakeClient();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: ListView(children: [PrivacySection(client: client)]),
        ),
      ),
    );
    final version = privacyVersion.value;

    await tester.tap(find.text('Send read receipts'));
    await tester.pump();
    expect(client.privacySettings.readReceipts, isFalse);
    expect(client.privacySettings.typing, isTrue);

    await tester.tap(find.text('Show when you\'re typing'));
    await tester.ensureVisible(find.text('Everywhere'));
    await tester.pump();
    await tester.tap(find.text('Everywhere'));
    await tester.pump();
    expect(
      client.privacySettings,
      const PrivacySettings(readReceipts: false, typing: false, linkPreviews: PreviewLinks.everywhere),
    );
    // Open rooms check their link previews again.
    expect(privacyVersion.value, version + 3);
  });
}
