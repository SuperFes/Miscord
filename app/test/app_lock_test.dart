import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/app_lock.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/app_lock_settings.dart';
import 'package:miscord/src/widgets/lock_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Pins implements PinStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String? value) async => this.value = value;
}

class _Biometrics implements Biometrics {
  _Biometrics({this.have = false, this.match = true});

  final bool have;
  bool match;
  var asked = 0;

  @override
  Future<bool> available() async => have;

  @override
  Future<bool> check(String reason) async {
    asked++;
    return match;
  }
}

/// Pumps until [done], the PIN's hashing done meanwhile.
Future<void> _until(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump();
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('PBKDF2-HMAC-SHA256 gives the standard test vectors', () {
    String of(int c) =>
        [for (final b in pbkdf2(utf8.encode('password'), utf8.encode('salt'), c)) b.toRadixString(16).padLeft(2, '0')]
            .join();
    expect(of(1), '120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b');
    expect(of(2), 'ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43');
  });

  test('a lock that\'s on starts locked, opens with its PIN, and waits after five wrong ones', () async {
    var now = DateTime(2026, 12, 13, 9);
    final pins = _Pins();
    final lock = AppLock(pins: pins, biometrics: _Biometrics(), clock: () => now);
    await lock.load();
    expect(lock.locked, isFalse, reason: 'off');
    await lock.setPin('2468');
    expect(pins.value, isNot(contains('2468')), reason: 'only a salted hash is kept');

    final again = AppLock(pins: pins, biometrics: _Biometrics(), clock: () => now);
    await again.load();
    expect(again.locked, isTrue);
    expect(await AppLock.hidesNotifications(clock: () => now), isTrue);
    for (var i = 0; i < 5; i++) {
      expect(await again.unlockWithPin('1111'), isFalse);
    }
    expect(again.waitUntil, now.add(const Duration(seconds: 30)));
    expect(await again.unlockWithPin('2468'), isFalse, reason: 'waiting');
    now = now.add(const Duration(seconds: 31));
    expect(await again.unlockWithPin('2468'), isTrue);
    expect(again.locked, isFalse);
    expect(await AppLock.hidesNotifications(clock: () => now), isFalse);
  });

  test('it locks after the time away chosen, and notifications go quiet once it\'s been long enough', () async {
    var now = DateTime(2026, 12, 13, 9);
    final lock = AppLock(pins: _Pins(), biometrics: _Biometrics(), clock: () => now);
    await lock.load();
    await lock.setPin('2468');
    await lock.setAfter(5);
    await lock.away();
    now = now.add(const Duration(minutes: 2));
    expect(await AppLock.hidesNotifications(clock: () => now), isFalse);
    await lock.back();
    expect(lock.locked, isFalse, reason: 'two minutes is less than five');

    await lock.away();
    now = now.add(const Duration(minutes: 6));
    expect(await AppLock.hidesNotifications(clock: () => now), isTrue, reason: 'while still away');
    await lock.back();
    expect(lock.locked, isTrue);

    await lock.setAfter(0);
    await lock.unlockWithPin('2468');
    await lock.away();
    expect(lock.locked, isTrue, reason: 'at once');

    await lock.turnOff();
    expect(lock.locked, isFalse);
    expect(await AppLock.hidesNotifications(clock: () => now), isFalse);
  });

  testWidgets('the lock screen covers the app till the PIN\'s typed, or a fingerprint matches', (tester) async {
    final biometrics = _Biometrics(have: true, match: false);
    final lock = AppLock(pins: _Pins(), biometrics: biometrics);
    await tester.runAsync(() async {
      await lock.load();
      await lock.setPin('2468');
      await lock.setUseBiometrics(true);
      await lock.lockNow();
    });
    var tapped = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: AppLockGate(
          lock: lock,
          child: Scaffold(
            body: TextButton(onPressed: () => tapped++, child: const Text('the app')),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Miscord is locked'), findsOneWidget);
    expect(biometrics.asked, 1, reason: 'asked for at once');
    await tester.tap(find.text('the app'), warnIfMissed: false);
    expect(tapped, 0, reason: 'nothing behind it can be touched');

    for (final d in '1357'.split('')) {
      await tester.tap(find.byKey(ValueKey('lock-digit-$d')));
    }
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('lock-enter')));
    await _until(tester, () => find.text('That\'s not it.').evaluate().isNotEmpty);
    expect(find.text('That\'s not it.'), findsOneWidget);

    for (final d in '2468'.split('')) {
      await tester.tap(find.byKey(ValueKey('lock-digit-$d')));
    }
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('lock-enter')));
    await _until(tester, () => !lock.locked);
    await tester.pump();
    expect(find.text('Miscord is locked'), findsNothing);
    await tester.tap(find.text('the app'));
    expect(tapped, 1);

    await tester.runAsync(lock.lockNow);
    await tester.pump();
    biometrics.match = true;
    await tester.tap(find.byKey(const ValueKey('lock-biometrics')));
    await _until(tester, () => !lock.locked);
    await tester.pump();
    expect(find.text('Miscord is locked'), findsNothing);
  });

  testWidgets('a forgotten PIN signs everyone out and turns the lock off', (tester) async {
    final lock = AppLock(pins: _Pins(), biometrics: _Biometrics());
    var signedOut = false;
    lock.signOutEverywhere = () async => signedOut = true;
    await tester.runAsync(() async {
      await lock.load();
      await lock.setPin('2468');
      await lock.lockNow();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: AppLockGate(
          lock: lock,
          child: const Scaffold(body: Text('the app')),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('lock-forgot')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('lock-forgot-sign-out')));
    await _until(tester, () => !lock.on);
    await tester.pump();
    expect(signedOut, isTrue);
    expect(lock.on, isFalse);
    expect(find.text('Miscord is locked'), findsNothing);
  });

  testWidgets('it\'s turned on in settings with a PIN typed twice, and off only with it', (tester) async {
    final lock = AppLock(pins: _Pins(), biometrics: _Biometrics());
    await tester.runAsync(lock.load);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(body: AppLockSettings(lock: lock)),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('app-lock')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('new-pin')), '2468');
    await tester.enterText(find.byKey(const ValueKey('new-pin-again')), '2469');
    await tester.tap(find.byKey(const ValueKey('new-pin-save')));
    await tester.pump();
    expect(find.text('The two don\'t match'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('new-pin-again')), '2468');
    await tester.tap(find.byKey(const ValueKey('new-pin-save')));
    await _until(tester, () => lock.on);
    await tester.pumpAndSettle();
    expect(lock.on, isTrue);
    expect(find.byKey(const ValueKey('app-lock-after')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('app-lock')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('current-pin')), '2468');
    await tester.tap(find.byKey(const ValueKey('current-pin-ok')));
    await _until(tester, () => !lock.on);
    await tester.pumpAndSettle();
    expect(lock.on, isFalse);
  });
}
