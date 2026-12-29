import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/screens/sessions_screen.dart';
import 'package:miscord/src/screens/settings_screen.dart';
import 'package:miscord/src/theme.dart';

import 'screenshots/fake_client.dart';

Future<void> _show(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(900, 1300);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(theme: buildTheme(Brightness.dark), home: screen));
  await tester.pumpAndSettle();
}

Future<void> _choose(WidgetTester tester, String session, String action) async {
  final tile = find.ancestor(of: find.text(session), matching: find.byType(Row)).first;
  await tester.tap(find.descendant(of: tile, matching: find.byTooltip('Session options')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(action).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists this session first, then the others with their state', (tester) async {
    var verifyAsked = false;
    final client = FakeClient();
    client.deviceList = [
      for (final d in client.deviceList)
        d.current
            ? DeviceInfo(
                deviceId: d.deviceId,
                displayName: d.displayName,
                lastSeenTs: d.lastSeenTs,
                current: true,
                verified: false,
              )
            : d,
    ];
    await _show(tester, SessionsScreen(client: client, onVerify: () => verifyAsked = true));

    expect(find.text('THIS SESSION'), findsOneWidget);
    expect(find.text('OTHER SESSIONS — 3'), findsOneWidget);
    expect(find.text('Element Android'), findsOneWidget);
    expect(find.textContaining('Last active 3h ago · 203.0.113.7 · PHONE42'), findsOneWidget);
    // No name: the ID instead. Not seen for months: inactive.
    expect(find.text('OLDBOT'), findsOneWidget);
    expect(find.textContaining('Inactive for 6 months'), findsOneWidget);
    expect(find.text('No encryption'), findsOneWidget);
    expect(find.text('Not verified'), findsNWidgets(2));

    await tester.tap(find.text('Verify this session'));
    expect(verifyAsked, isTrue);
  });

  testWidgets('renames, and signing out asks for the password until it\'s right', (tester) async {
    final client = FakeClient();
    await _show(tester, SessionsScreen(client: client));

    await _choose(tester, 'Element Android', 'Rename');
    await tester.enterText(find.byType(TextField), 'My phone');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('My phone'), findsOneWidget);

    await _choose(tester, 'app.element.io: Firefox on Linux', 'Sign out');
    expect(find.text('Sign out app.element.io: Firefox on Linux?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm it\'s you'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'wrong');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('That password isn\'t right.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'hunter2');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('app.element.io: Firefox on Linux'), findsNothing);
    expect(find.text('OTHER SESSIONS — 2'), findsOneWidget);
    expect(client.deviceCalls, [
      'rename PHONE42 My phone',
      'sign out WEBTAB',
      'sign out WEBTAB with wrong',
      'sign out WEBTAB with hunter2',
    ]);

    await tester.tap(find.text('Sign out of all other sessions'));
    await tester.pumpAndSettle();
    expect(find.text('Sign out 2 sessions?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(client.deviceCalls, hasLength(4));
  });

  testWidgets('says which app each session is, and turns its notifications off', (tester) async {
    final client = FakeClient();
    await _show(tester, SessionsScreen(client: client));
    expect(find.text('Miscord 0.11.0 on Linux'), findsOneWidget);
    expect(find.text('Element X 25.11.0'), findsOneWidget);
    // The phone is woken by push; the rest notify while they sync.
    expect(find.text('Push notifications'), findsOneWidget);

    final phone = find.ancestor(of: find.text('Element Android'), matching: find.byType(Row)).first;
    await tester.tap(find.descendant(of: phone, matching: find.byType(Switch)));
    await tester.pumpAndSettle();
    expect(client.deviceCalls, ['notifications PHONE42 off']);
    expect(tester.widget<Switch>(find.descendant(of: phone, matching: find.byType(Switch))).value, isFalse);
  });

  testWidgets('signs out of the inactive sessions in one go', (tester) async {
    final client = FakeClient();
    final old = client.deviceList.last;
    client.deviceList = [
      ...client.deviceList,
      DeviceInfo(
        deviceId: 'OLDTAB',
        displayName: 'Old tablet',
        lastSeenTs: old.lastSeenTs,
        current: false,
        verified: false,
      ),
    ];
    await _show(tester, SessionsScreen(client: client));

    await tester.tap(find.text('Sign out of 2 inactive sessions'));
    await tester.pumpAndSettle();
    expect(find.text('Sign out 2 inactive sessions?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'hunter2');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();

    expect(client.deviceCalls.last, 'sign out OLDBOT,OLDTAB with hunter2');
    expect(find.text('OTHER SESSIONS — 2'), findsOneWidget);
    // Nothing inactive is left to sign out of.
    expect(find.textContaining('inactive session'), findsNothing);
    expect(find.text('Sign out of all other sessions'), findsOneWidget);
  });

  testWidgets('accounts on an authentication service sign out on their account page', (tester) async {
    final opened = <Uri>[];
    final client = FakeClient()..accountPageUrl = 'https://account.example.org/';
    await _show(
      tester,
      SessionsScreen(
        client: client,
        openUrl: (url) async {
          opened.add(url);
          return true;
        },
      ),
    );
    expect(find.text('Sessions on your account page'), findsOneWidget);

    await _choose(tester, 'Element Android', 'Sign out');
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm it\'s you'), findsNothing);
    expect(opened, [Uri.parse('https://account.example.org/')]);
    expect(find.text('Finish signing out on your account page.'), findsOneWidget);
  });

  testWidgets('settings lead to sessions, and to the account page when there is one', (tester) async {
    final client = FakeClient()..accountPageUrl = 'https://account.example.org/';
    await _show(tester, SettingsScreen(client: client));
    await tester.tap(find.text('Account & security'));
    await tester.pumpAndSettle();
    expect(find.text('Account'), findsOneWidget);
    await tester.tap(find.text('Sessions'));
    await tester.pumpAndSettle();
    expect(find.byType(SessionsScreen), findsOneWidget);
  });

  testWidgets('Settings signs out once asked to be sure', (tester) async {
    var signedOut = 0;
    await _show(tester, SettingsScreen(client: FakeClient(), onSignOut: () => signedOut++));
    await tester.ensureVisible(find.byKey(const ValueKey('sign out')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sign out')));
    await tester.pumpAndSettle();
    expect(find.text('Sign out of this device?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(signedOut, 0);

    await tester.tap(find.byKey(const ValueKey('sign out')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Sign out'));
    await tester.pumpAndSettle();
    expect(signedOut, 1);
  });

  testWidgets('Link a new device says why where this device can\'t, rather than not being there', (tester) async {
    await _show(tester, SessionsScreen(client: FakeClient()));
    final tile = tester.widget<ListTile>(find.byKey(const ValueKey('link a new device')));
    expect(tile.enabled, isFalse);
    expect(find.textContaining('This device signed in with a password'), findsOneWidget);
  });

  testWidgets('Link a new device is there to use where this device signed in through its server\'s page', (
    tester,
  ) async {
    await _show(tester, SessionsScreen(client: _Linking()));
    expect(tester.widget<ListTile>(find.byKey(const ValueKey('link a new device'))).enabled, isTrue);
    expect(find.textContaining('This device signed in with a password'), findsNothing);
    expect(find.text('Sign in on a phone or computer by scanning a code, already verified.'), findsOneWidget);
  });
}

/// Signed in through its server's page.
class _Linking extends FakeClient {
  @override
  bool canLinkDevices() => true;
}
