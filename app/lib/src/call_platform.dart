import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'rust/api/calls.dart' show playRingtone;
import 'rust/api/camera.dart' show CameraDevice;
import 'rust/api/screen.dart' show ScreenEvent;
import 'errors.dart';

/// What a call needs from the phone: the microphone permission, and on
/// Android a foreground service whose notification keeps the call going
/// with the screen off (android/…/CallService.kt). Null on desktops.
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

/// iOS's side of a call (ios/Runner/AppDelegate.swift), on the same
/// channel: the microphone permission, and the audio session set for a call
/// while one's on, which keeps it going with the screen locked. A ringing
/// call buzzes there, and the ringtone is the core's, as on desktops.
class IOSCallPlatform extends AndroidCallPlatform {
  @override
  void ring(bool on) {
    super.ring(on);
    try {
      playRingtone(ringing: on);
    } catch (e) {
      debugPrint('ringtone: $e');
    }
  }
}

/// Whether a call ringing while Miscord is closed may take the whole
/// screen, over the lock screen. Android 14 lets the user, or the Play
/// Store, take that away; it rings as a pop-up notification then.
Future<bool> canRingFullScreen() async {
  if (kIsWeb || !Platform.isAndroid) return true;
  try {
    return await AndroidCallPlatform._call.invokeMethod<bool>('fullScreenCalls') ?? true;
  } catch (e) {
    debugPrint('full-screen calls: $e');
    return true;
  }
}

/// Opens Android's setting for [canRingFullScreen].
Future<void> allowRingingFullScreen() =>
    AndroidCallPlatform._call.invokeMethod<void>('allowFullScreenCalls').catchError((Object e) {
      debugPrint('full-screen calls setting: $e');
    });

/// Android's cameras, through Camera2 in the app (android/…/Cameras.kt),
/// which hands each frame to the core.
class AndroidCameras {
  static const _channel = MethodChannel('miscord/camera');

  Future<List<CameraDevice>> list() async {
    final cameras = await _channel.invokeListMethod<Map<Object?, Object?>>('list') ?? const [];
    return [for (final c in cameras) CameraDevice(id: c['id']! as String, name: c['name']! as String)];
  }

  /// Asks for the camera if it isn't allowed yet, then films; throws when
  /// it can't.
  Future<void> start(String? id) async {
    try {
      await _channel.invokeMethod<void>('start', id);
    } on PlatformException catch (e) {
      throw CameraUnavailable(e.message ?? e.code);
    }
  }

  void stop() => _channel.invokeMethod<void>('stop').catchError((Object e) => debugPrint('camera: $e'));
}

/// Sharing the screen on Android ("miscord/screen"): MediaProjection, in
/// the app; the core only shows and sends it.
class AndroidScreens {
  AndroidScreens() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'ended') _end(const ScreenEvent.ended());
    });
  }

  static const _channel = MethodChannel('miscord/screen');
  StreamController<ScreenEvent>? _events;

  /// Asks Android, which also picks the screen or an app, then captures.
  Stream<ScreenEvent> capture() {
    _end(null);
    final events = _events = StreamController<ScreenEvent>();
    _channel
        .invokeMethod<bool>('start')
        .then(
          (started) {
            if (_events != events) {
              // Stopped while Android was starting it.
              if (started ?? false) _channel.invokeMethod<void>('stop').catchError((Object _) {});
              return;
            }
            if (started ?? false) {
              events.add(const ScreenEvent.started());
            } else {
              _end(const ScreenEvent.ended());
            }
          },
          onError: (Object e) {
            if (_events != events) return;
            _end(ScreenEvent.failed(reason: e is PlatformException ? e.message ?? e.code : errorText(e)));
          },
        );
    return events.stream;
  }

  void stop() {
    _end(null);
    _channel.invokeMethod<void>('stop').catchError((Object e) => debugPrint('screen: $e'));
  }

  /// Records the phone's sound to go with the screen, or stops; throws
  /// why when it can't, as before Android 10.
  Future<void> sound(bool on) async {
    try {
      await _channel.invokeMethod<void>('sound', on);
    } on PlatformException catch (e) {
      throw ScreenSoundUnavailable(e.message ?? e.code);
    }
  }

  void _end(ScreenEvent? last) {
    final events = _events;
    _events = null;
    if (events == null) return;
    if (last != null) events.add(last);
    unawaited(events.close());
  }
}

/// Why the phone's sound can't go with the screen, as it said.
class ScreenSoundUnavailable implements Exception {
  const ScreenSoundUnavailable(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Why the camera can't be used, as the phone said.
class CameraUnavailable implements Exception {
  const CameraUnavailable(this.message);

  final String message;

  @override
  String toString() => message;
}
