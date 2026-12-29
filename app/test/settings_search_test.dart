import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/screens/settings_screen.dart';
import 'package:miscord/src/theme.dart';

import 'screenshots/fake_client.dart';

void main() {
  testWidgets('a setting is found by what it is called, and shown on its page', (tester) async {
    tester.view.physicalSize = const Size(900, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: SettingsScreen(client: FakeClient()),
      ),
    );
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('settings-search'));

    // A page by what's on it.
    await tester.enterText(search, 'socks');
    await tester.pump();
    expect(find.text('Proxy'), findsOneWidget);
    expect(find.text('Notifications'), findsNothing);

    await tester.enterText(search, 'zzz');
    await tester.pump();
    expect(find.text('No settings match “zzz”.'), findsOneWidget);

    // Settings by any word of their names, with the page they're on.
    await tester.enterText(search, 'receipts');
    await tester.pump();
    expect(find.text('Send read receipts'), findsOneWidget);
    expect(find.text('Show read receipts'), findsOneWidget);
    // The page, whose summary says read receipts, and the page each is on.
    expect(find.text('Privacy'), findsNWidgets(3));

    await tester.tap(find.text('Show read receipts'));
    await tester.pump();
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(PrivacySection), findsOneWidget);
    expect(find.byKey(const ValueKey('setting-found')), findsOneWidget, reason: 'pointed out');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('setting-found')), findsNothing, reason: 'for a moment');

    // Clearing the search brings the pages back.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Clear'));
    await tester.pump();
    expect(find.text('Notifications'), findsOneWidget);
  });

  testWidgets('an X on a page opened from Settings closes Settings altogether', (tester) async {
    tester.view.physicalSize = const Size(900, 1300);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => SettingsScreen(client: FakeClient()))),
              child: const Text('open settings'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open settings'));
    await tester.pumpAndSettle();
    final close = find.byKey(const ValueKey('close-settings'));
    expect(close, findsNothing, reason: "Settings' own page has its back arrow");
    await tester.tap(find.text('Privacy'));
    await tester.pumpAndSettle();
    expect(find.byType(PrivacySection), findsOneWidget);
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsNothing);
    expect(find.byType(PrivacySection), findsNothing);
    expect(find.text('open settings'), findsOneWidget);
  });

  test("every setting on Settings' pages can be searched for", () {
    // The titles, headings and labels on the pages, as written in them; a
    // new one is added to settingsEntries, or here if it's no setting (a
    // button, a choice among others, a dialog's).
    const notSettings = {
      'settings', 'userSettings', 'appSettings', 'allAccountsDirectMessagesTogether',
      // The pages themselves, found by their names.
      'profile', 'yourEmoji', 'scanAQrCode', 'activity', 'accountSecurity', 'appearance', 'language', 'notifications',
      'privacy', 'proxy', 'voiceVideo', 'startupTray', 'desktop', 'messages', 'troubleshooting', 'about',
      // Choices and buttons.
      'theThemes',
      'yourDesktops',
      'yourOwn',
      'cozy',
      'compact',
      'onlyMine',
      'pickAnotherFolder',
      'sendInAMessage',
      'sendToMiscord',
      'signOut',
      'signOutQuestion',
      'share',
      'openFolder',
      'copyPath',
      'voiceActivity',
      'decideAutomatically',
      'db',
      'turnDownBy',
      'joining',
      'serversYouChoose', 'add2', 'privacyIn', 'showWhatYourePlaying', 'membersCanShowWhatTheyrePlaying',
      'connectListenbrainz', 'connect', 'stopConnectingLastFm', 'connectLastFm', 'continueLabel',
      'languageSystem', 'languageTranslate', 'lock', 'chooseAPin', 'pin', 'again', 'yourPin', 'addMyFriends',
      'everyoneOn', 'playThemInMiscord', 'picturesAndVideoThroughFxtwitter', 'scriptsAndShortcuts', 'doNotDisturb',
      'systemTray', 'voiceProcessing', 'outOfOffice', 'whatTheyreTold', 'otherChatApps',
      'underNamePlaying', 'underNameStatus', 'underNameStatusOnly',
    };
    const files = [
      'lib/src/screens/settings_screen.dart',
      'lib/src/screens/voice_settings.dart',
      'lib/src/widgets/desktop_settings.dart',
      'lib/src/widgets/activity_settings.dart',
      'lib/src/widgets/scrobble_settings.dart',
      'lib/src/widgets/proxy_settings.dart',
      'lib/src/widgets/language_picker.dart',
      'lib/src/widgets/app_lock_settings.dart',
      'lib/src/widgets/invite_rules.dart',
      'lib/src/widgets/away_settings.dart',
      'lib/src/about.dart',
    ];
    final title = RegExp(
      r'(?:\btitle:\s*(?:Text\(|title\()?|_heading\(context,\s*|_sectionHeading\(context,\s*|\blabel:\s*(?:Text\()?)'
      r'\s*context\.l\.(\w+)',
    );
    final index = File('lib/src/settings_search.dart').readAsStringSync();
    final missing = <String>{
      for (final file in files)
        for (final m in title.allMatches(File(file).readAsStringSync()))
          if (!notSettings.contains(m[1]) && !RegExp('\\bl\\.${m[1]}\\b').hasMatch(index)) '${m[1]} ($file)',
    };
    expect(missing, isEmpty, reason: 'add these to settingsEntries in lib/src/settings_search.dart');
  });
}
