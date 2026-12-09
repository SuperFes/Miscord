import 'dart:async';

import 'package:flutter/services.dart';

/// On the phones the browser finishes signing in by opening
/// `com.github.superfes.miscord:/callback?…`, which the app (MainActivity on
/// Android, AppDelegate.swift on iOS) passes on through this channel.
class AuthRedirects {
  static const _channel = MethodChannel('miscord/auth');
  static Completer<String>? _waiting;

  /// The next redirect. Fails if [cancel] is called first.
  static Future<String> next() async {
    _waiting?.completeError(const AuthRedirectCancelled());
    final waiting = _waiting = Completer<String>();
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'redirect') _deliver(call.arguments as String);
    });
    // It may have arrived while the app was being recreated.
    final early = await _channel.invokeMethod<String>('takeRedirect');
    if (early != null) _deliver(early);
    return waiting.future;
  }

  static void cancel() {
    _waiting?.completeError(const AuthRedirectCancelled());
    _waiting = null;
  }

  static void _deliver(String url) {
    _waiting?.complete(url);
    _waiting = null;
  }
}

class AuthRedirectCancelled implements Exception {
  const AuthRedirectCancelled();
}
