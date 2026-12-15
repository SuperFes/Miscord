import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'session_store.dart' show keychainOnThisDevice;
import 'l10n.dart';

/// Where the PIN's hash is kept: the system's keychain, as sessions are.
abstract interface class PinStore {
  Future<String?> read();
  Future<void> write(String? value);
}

class _KeychainPins implements PinStore {
  static const _storage = FlutterSecureStorage(iOptions: keychainOnThisDevice);
  static const _key = 'app_lock.pin';

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String? value) =>
      value == null ? _storage.delete(key: _key) : _storage.write(key: _key, value: value);
}

/// The fingerprint or face check, where the device has one.
abstract interface class Biometrics {
  Future<bool> available();
  Future<bool> check(String reason);
}

class _LocalAuth implements Biometrics {
  final _auth = LocalAuthentication();

  @override
  Future<bool> available() async {
    try {
      return await _auth.isDeviceSupported() && (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (e) {
      // Linux has no plugin for it.
      debugPrint('biometrics: $e');
      return false;
    }
  }

  @override
  Future<bool> check(String reason) async {
    try {
      return await _auth.authenticate(localizedReason: reason, biometricOnly: true);
    } catch (e) {
      debugPrint('biometrics: $e');
      return false;
    }
  }
}

/// A PIN, fingerprint or face to open Miscord, asked for after a chosen
/// time away. While it's locked, notifications say nothing. Kept on this
/// device.
class AppLock extends ChangeNotifier {
  AppLock({PinStore? pins, Biometrics? biometrics, DateTime Function()? clock})
    : _pins = pins ?? _KeychainPins(),
      biometrics = biometrics ?? _LocalAuth(),
      _clock = clock ?? DateTime.now;

  /// The app's.
  static AppLock instance = AppLock();

  final PinStore _pins;
  final Biometrics biometrics;
  final DateTime Function() _clock;

  static const _onKey = 'app_lock.on';
  static const _afterKey = 'app_lock.after';
  static const _biometricsKey = 'app_lock.biometrics';
  static const _awayKey = 'app_lock.away_since';
  static const _lockedKey = 'app_lock.locked';

  /// Minutes away before it locks: at once, or after a while.
  static const choices = [0, 1, 5, 15, 60];

  /// PINs this long.
  static const pinLengths = (min: 4, max: 8);

  bool _on = false;
  int _after = 0;
  bool _useBiometrics = false;
  bool _locked = false;
  bool _loaded = false;

  /// Wrong PINs in a row, and when the next try's allowed.
  int _wrong = 0;
  DateTime? _waitUntil;

  /// Signs every account out, for a forgotten PIN; set by the app.
  Future<void> Function()? signOutEverywhere;

  bool get on => _on;
  int get afterMinutes => _after;
  bool get useBiometrics => _useBiometrics;
  bool get locked => _on && _locked;
  bool get loaded => _loaded;

  /// When the next PIN may be tried, after too many wrong ones.
  DateTime? get waitUntil => _waitUntil != null && _waitUntil!.isAfter(_clock()) ? _waitUntil : null;

  /// Reads the settings; a lock that's on starts locked.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _on = (prefs.getBool(_onKey) ?? false) && await _pins.read() != null;
      _after = prefs.getInt(_afterKey) ?? 0;
      _useBiometrics = prefs.getBool(_biometricsKey) ?? false;
      _locked = _on;
      if (_on) await prefs.setBool(_lockedKey, true);
    } catch (e) {
      debugPrint('app lock: $e');
    }
    _loaded = true;
    notifyListeners();
  }

  /// Miscord's out of sight (in the background, minimised, in the tray).
  Future<void> away() async {
    if (!_on || _locked) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_awayKey, _clock().millisecondsSinceEpoch);
    if (_after == 0) await _lock(prefs);
  }

  /// Miscord's back in sight: locked if it was away long enough.
  Future<void> back() async {
    if (!_on || _locked) return;
    final prefs = await SharedPreferences.getInstance();
    final since = prefs.getInt(_awayKey);
    await prefs.remove(_awayKey);
    if (since != null && _clock().millisecondsSinceEpoch - since >= _after * 60 * 1000) await _lock(prefs);
  }

  /// Locks it now.
  Future<void> lockNow() async {
    if (!_on) return;
    await _lock(await SharedPreferences.getInstance());
  }

  Future<void> _lock(SharedPreferences prefs) async {
    _locked = true;
    await prefs.setBool(_lockedKey, true);
    notifyListeners();
  }

  Future<void> _unlock() async {
    _locked = false;
    _wrong = 0;
    _waitUntil = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_lockedKey, false);
    await prefs.remove(_awayKey);
    notifyListeners();
  }

  /// Opens it with [pin]; false for a wrong one, or while waiting after
  /// too many.
  Future<bool> unlockWithPin(String pin) async {
    if (waitUntil != null) return false;
    if (await checkPin(pin)) {
      await _unlock();
      return true;
    }
    _wrong++;
    // Five tries, then a wait that doubles: 30 seconds, a minute, two…
    if (_wrong >= 5) _waitUntil = _clock().add(Duration(seconds: 30 << min(_wrong - 5, 8)));
    notifyListeners();
    return false;
  }

  /// Opens it with a fingerprint or face, if that's chosen and it matches.
  Future<bool> unlockWithBiometrics() async {
    if (!_useBiometrics || !_locked) return false;
    if (!await biometrics.check(words.unlockMiscord)) return false;
    await _unlock();
    return true;
  }

  /// Whether [pin] is the one set.
  Future<bool> checkPin(String pin) async {
    final stored = await _pins.read();
    if (stored == null) return false;
    final parts = stored.split(':');
    if (parts.length != 3) return false;
    final iterations = int.tryParse(parts[0]) ?? 0;
    final hash = await compute(_hashArgs, (pin, base64.decode(parts[1]), iterations));
    return _same(base64.encode(hash), parts[2]);
  }

  /// Turns it on with [pin], or sets a new PIN.
  Future<void> setPin(String pin) async {
    final salt = Uint8List.fromList(List.generate(16, (_) => Random.secure().nextInt(256)));
    final hash = await compute(_hashArgs, (pin, salt, _iterations));
    await _pins.write('$_iterations:${base64.encode(salt)}:${base64.encode(hash)}');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onKey, true);
    _on = true;
    notifyListeners();
  }

  /// Turns it off, forgetting the PIN.
  Future<void> turnOff() async {
    await _pins.write(null);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onKey, false);
    await prefs.setBool(_lockedKey, false);
    await prefs.remove(_awayKey);
    _on = false;
    _locked = false;
    notifyListeners();
  }

  Future<void> setAfter(int minutes) async {
    _after = minutes;
    await (await SharedPreferences.getInstance()).setInt(_afterKey, minutes);
    notifyListeners();
  }

  Future<void> setUseBiometrics(bool use) async {
    _useBiometrics = use;
    await (await SharedPreferences.getInstance()).setBool(_biometricsKey, use);
    notifyListeners();
  }

  /// A forgotten PIN: every account here signed out, and the lock off.
  Future<void> forgot() async {
    await signOutEverywhere?.call();
    await turnOff();
  }

  /// Whether notifications should say nothing: the lock's on, and Miscord
  /// is locked or has been away long enough to be. Read afresh, as a
  /// background check runs in its own isolate.
  static Future<bool> hidesNotifications({DateTime Function() clock = DateTime.now}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      if (!(prefs.getBool(_onKey) ?? false)) return false;
      if (prefs.getBool(_lockedKey) ?? false) return true;
      final since = prefs.getInt(_awayKey);
      final after = prefs.getInt(_afterKey) ?? 0;
      return since != null && clock().millisecondsSinceEpoch - since >= after * 60 * 1000;
    } catch (e) {
      debugPrint('app lock: $e');
      return false;
    }
  }

  static const _iterations = 60000;
}

Uint8List _hashArgs((String, List<int>, int) args) => pbkdf2(utf8.encode(args.$1), args.$2, args.$3);

/// PBKDF2 with HMAC-SHA256, one 32-byte block.
@visibleForTesting
Uint8List pbkdf2(List<int> password, List<int> salt, int iterations) {
  final hmac = Hmac(sha256, password);
  var u = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
  final out = Uint8List.fromList(u);
  for (var i = 1; i < iterations; i++) {
    u = hmac.convert(u).bytes;
    for (var j = 0; j < out.length; j++) {
      out[j] ^= u[j];
    }
  }
  return out;
}

/// Compared in the same time whatever the strings, as hashes should be.
bool _same(String a, String b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
  }
  return diff == 0;
}
