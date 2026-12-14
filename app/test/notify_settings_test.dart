import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/notification_privacy.dart';
import 'package:miscord/src/quiet_hours.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/screens/settings_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/reaction_notify_setting.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screenshots/fake_client.dart';

Future<FakeClient> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(600, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final client = FakeClient();
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(
        body: SingleChildScrollView(child: NotificationSettings(client: client, supported: false)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return client;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('reactions to our messages notify only once chosen, kept in the account', (tester) async {
    final client = await _pump(tester);
    expect(find.text('Reactions to your messages'), findsOneWidget);
    expect(find.text('Never'), findsOneWidget);
    await tester.tap(find.text('Never'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('In direct messages').last);
    await tester.pumpAndSettle();
    expect(client.accountSettings[reactionNotifyKind], '{"where":"direct"}');
    expect(ReactionNotify.of('{"where":"everywhere"}'), ReactionNotify.everywhere);
    expect(ReactionNotify.of('nonsense'), ReactionNotify.off);
  });

  testWidgets('defaults for DMs and channels are chosen in settings', (tester) async {
    final client = await _pump(tester);
    expect(find.text('Direct messages'), findsWidgets);
    await tester.tap(find.text('All messages'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Only @mentions').last);
    await tester.pumpAndSettle();
    expect(client.notifyDefaultsNow.direct, NotifyLevel.mentions);
    expect(client.notifyDefaultsNow.group, NotifyLevel.mentions);
  });

  testWidgets('how often DMs and channels alert is chosen in settings', (tester) async {
    final client = await _pump(tester);
    expect(find.byKey(const ValueKey('cadence-default')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('cadence-default')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Once until I look').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('cadence-direct')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Automatically').last);
    await tester.pumpAndSettle();
    expect(client.cadenceCalls, ['default room onceUntilLook', 'direct room automatic']);
  });

  testWidgets('keywords are added and removed', (tester) async {
    final client = await _pump(tester);
    expect(find.widgetWithText(InputChip, 'miscord'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Add a keyword'), ' pineapple ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(client.notifyDefaultsNow.keywords, ['miscord', 'release', 'pineapple']);
    await tester.tap(find.byTooltip('Remove release'));
    await tester.pumpAndSettle();
    expect(client.notifyDefaultsNow.keywords, ['miscord', 'pineapple']);
    expect(find.widgetWithText(InputChip, 'release'), findsNothing);
  });

  testWidgets('quiet hours are kept on this device', (tester) async {
    await _pump(tester);
    expect(find.text('From'), findsNothing);
    await tester.tap(find.text('Quiet hours'));
    await tester.pumpAndSettle();
    expect(find.text('10:00 PM'), findsOneWidget);
    expect(find.text('8:00 AM'), findsOneWidget);
    expect((await QuietHours.load()).on, isTrue);
  });

  testWidgets('what notifications show is chosen here, kept on this device; the lock screen only on Android', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.byKey(const ValueKey('notification-lock-screen')), findsOneWidget, reason: 'tests run as Android');
    await tester.ensureVisible(find.byKey(const ValueKey('notification-content-nothing')));
    await tester.tap(find.byKey(const ValueKey('notification-content-nothing')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('notification-lock-screen')));
    await tester.tap(find.byKey(const ValueKey('notification-lock-screen')));
    await tester.pumpAndSettle();
    expect(
      await NotificationPrivacy.load(),
      const NotificationPrivacy(content: NotificationContent.nothing, hideOnLockScreen: true),
    );
  });

  test('quiet hours cover the night, past midnight', () {
    const night = QuietHours(on: true);
    expect(night.covers(DateTime(2026, 11, 29, 23, 30)), isTrue);
    expect(night.covers(DateTime(2026, 11, 29, 7, 59)), isTrue);
    expect(night.covers(DateTime(2026, 11, 29, 8)), isFalse);
    expect(night.covers(DateTime(2026, 11, 29, 12)), isFalse);
    const lunch = QuietHours(on: true, start: TimeOfDay(hour: 12, minute: 0), end: TimeOfDay(hour: 13, minute: 0));
    expect(lunch.covers(DateTime(2026, 11, 29, 12, 30)), isTrue);
    expect(lunch.covers(DateTime(2026, 11, 29, 23)), isFalse);
    expect(const QuietHours().covers(DateTime(2026, 11, 29, 23)), isFalse);
  });
}
