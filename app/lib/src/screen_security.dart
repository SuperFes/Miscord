import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// On Android, if chosen: no screenshots or screen recordings of Miscord,
/// and a blank card for it in the app switcher (`FLAG_SECURE`).
final secureScreen = ValueNotifier(false);

/// On phones, if chosen: the keyboard doesn't learn from or suggest what's
/// typed in messages and searches.
final incognitoKeyboard = ValueNotifier(false);

const _secureKey = 'privacy.secureScreen';
const _keyboardKey = 'privacy.incognitoKeyboard';
const _window = MethodChannel('miscord/desktop');

/// Reads both, and secures the window if chosen.
Future<void> loadScreenSecurity() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    secureScreen.value = prefs.getBool(_secureKey) ?? false;
    incognitoKeyboard.value = prefs.getBool(_keyboardKey) ?? false;
  } catch (e) {
    debugPrint('screen security: $e');
  }
  if (secureScreen.value) await _apply(true);
}

Future<void> setSecureScreen(bool on) async {
  secureScreen.value = on;
  await _apply(on);
  await (await SharedPreferences.getInstance()).setBool(_secureKey, on);
}

Future<void> setIncognitoKeyboard(bool on) async {
  incognitoKeyboard.value = on;
  await (await SharedPreferences.getInstance()).setBool(_keyboardKey, on);
}

/// Secured while something that shouldn't be kept is open (a view-once
/// picture), whatever the setting; back to the setting after.
Future<void> secureWhile(Future<void> Function() open) async {
  await _apply(true);
  try {
    await open();
  } finally {
    await _apply(secureScreen.value);
  }
}

Future<void> _apply(bool on) async {
  if (kIsWeb || !Platform.isAndroid) return;
  try {
    await _window.invokeMethod<void>('secure', on);
  } catch (e) {
    debugPrint('secure screen: $e');
  }
}
