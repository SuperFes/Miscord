import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/gifs.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/screen_security.dart';
import 'package:miscord/src/screens/settings_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/timeline_controller.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'screenshots/fake_client.dart';

void main() {
  testWidgets('privacy switches and link previews are saved as they change', (tester) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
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
      const PrivacySettings(
        readReceipts: false,
        typing: false,
        linkPreviews: PreviewLinks.everywhere,
        sendHistory: SendHistory.automatically,
      ),
    );
    // Open rooms check their link previews again.
    expect(privacyVersion.value, version + 3);

    await tester.ensureVisible(find.text('Ask me first'));
    await tester.pump();
    await tester.tap(find.text('Ask me first'));
    await tester.pump();
    expect(client.privacySettings.sendHistory, SendHistory.askFirst);
  });

  testWidgets('on a phone, screen security and an incognito keyboard are kept on this device', (tester) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(() {
      secureScreen.value = false;
      incognitoKeyboard.value = false;
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: ListView(children: [PrivacySection(client: FakeClient())]),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('secure-screen')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('incognito-keyboard')));
    await tester.pump();
    expect((secureScreen.value, incognitoKeyboard.value), (true, true));
    secureScreen.value = false;
    incognitoKeyboard.value = false;
    await loadScreenSecurity();
    expect((secureScreen.value, incognitoKeyboard.value), (true, true), reason: 'read back');
  });

  testWidgets('on a desktop, neither is offered', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
        home: Scaffold(
          body: ListView(children: [PrivacySection(client: FakeClient())]),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('secure-screen')), findsNothing);
    expect(find.byKey(const ValueKey('incognito-keyboard')), findsNothing);
  });

  testWidgets('with keys for more than one, the GIF search can be picked', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final keys = gifKeys;
    addTearDown(() {
      gifKeys = keys;
      chosenGifProvider.value = null;
    });
    // Tall enough for the whole section: a dropdown's menu opens in view.
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<void> show() async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: Scaffold(
            body: ListView(children: [PrivacySection(client: FakeClient())]),
          ),
        ),
      );
      await tester.pump();
    }

    gifKeys = {GifProvider.klipy: 'K', GifProvider.giphy: '', GifProvider.gifbox: ''};
    await show();
    expect(find.text('GIFs from KLIPY'), findsOneWidget);
    expect(find.byKey(const ValueKey('gif-provider')), findsNothing, reason: 'nothing to pick from');

    gifKeys = {GifProvider.klipy: 'K', GifProvider.giphy: 'G', GifProvider.gifbox: ''};
    await tester.pumpWidget(const SizedBox());
    await show();
    expect(find.text('GIFs'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('gif-provider')));
    await tester.tap(find.byKey(const ValueKey('gif-provider')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('GIPHY').last);
    await tester.pumpAndSettle();
    expect(chosenGifProvider.value, GifProvider.giphy);
    expect((await SharedPreferences.getInstance()).getString('gif_provider'), 'giphy');
    expect(find.textContaining('goes to GIPHY.'), findsOneWidget);
  });
}
