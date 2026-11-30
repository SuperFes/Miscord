import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/clock.dart';
import 'package:miscord/src/presence.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';

import 'screenshots/fake_client.dart';

Future<void> _open(WidgetTester tester, FakeClient client) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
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
}

// Not pumpAndSettle: the typing dots in an open channel never stop.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  testWidgets('offline members move to their own group, and the people shown are followed', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    expect(find.text('OFFLINE — 2'), findsOneWidget);
    expect(find.text('MEMBERS — 1'), findsOneWidget);
    final followed = client.trackedPresence.last.toSet();
    // The channel's members, and the people in one-to-one DMs.
    expect(followed, containsAll(['@theo:example.org', '@rook:example.org', '@jonas:example.org', '@uma:example.org']));
  });

  testWidgets('a server without presence shows no dots and no offline group', (tester) async {
    final client = FakeClient()
      ..presence = [
        for (final p in samplePresence())
          UserPresence(userId: p.userId, activity: Activity.offline, currentlyActive: false),
      ];
    await _open(tester, client);
    expect(find.textContaining('OFFLINE'), findsNothing);
    expect(find.text('MEMBERS — 3'), findsOneWidget);
    final store = PresenceScope.read(tester.element(find.text('Theo').last))!;
    expect(store.works, isFalse);
    expect(store.of('@theo:example.org'), isNull);
  });

  testWidgets('choosing a status from the user menu', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    await tester.tap(find.byTooltip('User settings'));
    await _settle(tester);
    await tester.tap(find.text('Online'));
    await _settle(tester);
    await tester.tap(find.text('Invisible'));
    await _settle(tester);
    expect(client.presenceStatusValue, PresenceStatus.invisible);
  });

  testWidgets('online drops to idle while the app is out of sight', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(client.awayCalls, [true, false]);
  });

  testWidgets('online drops to idle after ten minutes untouched, and comes back at a touch', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(700, 400));
    // Using it now and then keeps it online.
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(minutes: 4));
      await mouse.moveBy(const Offset(5, 0));
    }
    expect(client.awayCalls, isEmpty);
    await tester.pump(const Duration(minutes: 11));
    expect(client.awayCalls, [true]);
    await mouse.moveBy(const Offset(5, 0));
    await tester.pump();
    expect(client.awayCalls, [true, false]);
    // Hidden counts even after a touch.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(client.awayCalls.last, true);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await mouse.removePointer();
  });

  test('last seen reads naturally', () {
    final now = DateTime(2026, 11, 28, 12);
    clock = () => now;
    addTearDown(() => clock = DateTime.now);
    {
      UserPresence seen(Duration ago) => UserPresence(
        userId: '@a:b',
        activity: Activity.offline,
        lastActiveTs: BigInt.from(now.subtract(ago).millisecondsSinceEpoch),
        currentlyActive: false,
      );
      expect(activityLabel(seen(const Duration(seconds: 20))), 'Last seen just now');
      expect(activityLabel(seen(const Duration(minutes: 1))), 'Last seen 1 minute ago');
      expect(activityLabel(seen(const Duration(hours: 3))), 'Last seen 3 hours ago');
      expect(activityLabel(seen(const Duration(days: 45))), 'Last seen 1 month ago');
    }
  });
}
