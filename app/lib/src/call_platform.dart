import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// What a call needs from the phone: the microphone permission, and a
/// foreground service whose notification keeps the call going with the
/// screen off (android/…/CallService.kt). Null on desktops.
abstract interface class CallPlatform {
  /// Asks for the microphone if it isn't allowed yet; whether it is.
  Future<bool> askMicrophone();

  /// In a call in [place], e.g. "General / My Server".
  void started(String place);

  void ended();

  /// Plays the phone's ringtone, or stops it, while a call rings us.
  void ring(bool on);
}

class AndroidCallPlatform implements CallPlatform {
  static const _call = MethodChannel('miscord/call');

  @override
  Future<bool> askMicrophone() async {
    try {
      return await _call.invokeMethod<bool>('askMicrophone') ?? false;
    } catch (e) {
      debugPrint('microphone permission: $e');
      return false;
    }
  }

  @override
  void started(String place) => _invoke('started', place);

  @override
  void ended() => _invoke('ended');

  @override
  void ring(bool on) => _invoke('ring', on);

  void _invoke(String method, [Object? argument]) =>
      _call.invokeMethod<void>(method, argument).catchError((Object e) => debugPrint('call service: $e'));
}
