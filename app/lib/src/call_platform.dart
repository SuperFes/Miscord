import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'rust/api/calls.dart' show playRingtone;
import 'rust/api/camera.dart' show CameraDevice;
import 'rust/api/screen.dart' show ScreenEvent;
import 'errors.dart';
import 'l10n.dart';
import 'sailfish.dart' show isSailfish;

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

  /// What the call's notification says, with its Mute and Deafen.
  void show(CallNotice notice);

  /// The notification's Mute and Deafen, pressed, as the call should be.
  void onControls({required void Function(bool muted) muted, required void Function(bool deafened) deafened});

  /// Whether leaving the app shrinks the call into a window over other
  /// apps (picture-in-picture); see [pictureInPicture].
  void pictureInPicture(bool allowed);
}

/// Something a call on a phone can play through.
@immutable
class AudioOutput {
  const AudioOutput({required this.id, required this.kind, this.name, this.playing = false, this.chosen = false});

  /// From what Android says: see CallService.outputs.
  factory AudioOutput.from(Map<Object?, Object?> map) => AudioOutput(
    id: '${map['id']}',
    kind: AudioOutputKind.values.asNameMap()[map['kind']] ?? AudioOutputKind.speaker,
    name: map['name'] as String?,
    playing: map['playing'] == true,
    chosen: map['chosen'] == true,
  );

  final String id;
  final AudioOutputKind kind;

  /// A Bluetooth device's own name.
  final String? name;

  /// The call's playing through it.
  final bool playing;

  /// Picked, rather than the best there is.
  final bool chosen;

  @override
  bool operator ==(Object other) =>
      other is AudioOutput &&
      other.id == id &&
      other.kind == kind &&
      other.name == name &&
      other.playing == playing &&
      other.chosen == chosen;

  @override
  int get hashCode => Object.hash(id, kind, name, playing, chosen);
}

enum AudioOutputKind { earpiece, speaker, wired, usb, bluetooth, hearingAid }

/// What the call can play through, on Android and Sailfish, as it
/// changes; empty elsewhere, and out of a call.
final callOutputs = ValueNotifier<List<AudioOutput>>(const []);

/// Plays the call through output [id], or the best there is with null:
/// a headset when there is one, else the speaker.
Future<void> chooseCallOutput(String? id) async {
  if (!Platform.isAndroid && !isSailfish) return;
  try {
    await (isSailfish ? SailfishCallPlatform._call : AndroidCallPlatform._call).invokeMethod<void>('chooseOutput', id);
  } catch (e) {
    debugPrint('call output: $e');
  }
}

/// True while the app's shrunk into a picture-in-picture window, which
/// then shows only the call (HomeScreen); Android tells.
final inPictureInPicture = ValueNotifier<bool>(false);

/// The call as its notification shows it, as a phone's call: who's in it,
/// for how long, and whether we're muted, deafened or sharing.
@immutable
class CallNotice {
  const CallNotice({
    required this.muted,
    required this.deafened,
    required this.others,
    required this.sharing,
    this.connectedAtMs,
  });

  final bool muted;
  final bool deafened;

  /// Everyone else in it.
  final int others;

  /// Our screen's shared.
  final bool sharing;

  /// When we got in, for the call's timer; none while connecting.
  final int? connectedAtMs;

  /// What Android's given: the state, the text, and the buttons' words.
  Map<String, Object?> toMap(L l) => {
    'muted': muted,
    'deafened': deafened,
    'connectedAt': connectedAtMs,
    'text': [
      l.youAndOthersInTheCall(others),
      if (deafened) l.deafened else if (muted) l.muted,
      if (sharing) l.sharingYourScreen,
    ].join(' · '),
    'title': l.voiceConnected,
    'mute': l.mute,
    'unmute': l.unmute2,
    'deafen': l.deafen,
    'undeafen': l.undeafen,
    'speaker': l.speaker,
    'speakerOff': l.speakerOff,
    'hangUp': l.disconnect,
  };

  @override
  bool operator ==(Object other) =>
      other is CallNotice &&
      other.muted == muted &&
      other.deafened == deafened &&
      other.others == others &&
      other.sharing == sharing &&
      other.connectedAtMs == connectedAtMs;

  @override
  int get hashCode => Object.hash(muted, deafened, others, sharing, connectedAtMs);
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

  @override
  void show(CallNotice notice) => _invoke('show', notice.toMap(words));

  @override
  void pictureInPicture(bool allowed) => _invoke('pictureInPicture', allowed);

  @override
  void onControls({required void Function(bool muted) muted, required void Function(bool deafened) deafened}) {
    _call.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'muted':
          muted(call.arguments == true);
        case 'deafened':
          deafened(call.arguments == true);
        case 'pictureInPicture':
          inPictureInPicture.value = call.arguments == true;
        case 'outputs':
          callOutputs.value = [
            for (final output in call.arguments as List<Object?>? ?? const [])
              if (output is Map) AudioOutput.from(output),
          ];
      }
    });
  }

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

  // Calls there show no notification.
  @override
  void show(CallNotice notice) {}

  @override
  void onControls({required void Function(bool muted) muted, required void Function(bool deafened) deafened}) {}

  // Not on iOS yet: its picture-in-picture needs AVKit's own player.
  @override
  void pictureInPicture(bool allowed) {}
}

/// Sailfish's side of a call, in its runner (sailfish/runner/call_audio.h):
/// while one's on, the sound policy is told it's a call, so Miscord's call
/// sound and microphone are routed as a call's, with other apps' sound
/// held down. Ringing is the core's ringtone, as on desktops; there's no
/// call notification or picture-in-picture there.
class SailfishCallPlatform implements CallPlatform {
  static const _call = MethodChannel('miscord/call', JSONMethodCodec());

  // Sailfish asks nothing: an app that's installed may record.
  @override
  Future<bool> askMicrophone() async => true;

  @override
  void started(String place) => _invoke('started');

  @override
  void ended() => _invoke('ended');

  @override
  void ring(bool on) {
    try {
      playRingtone(ringing: on);
    } catch (e) {
      debugPrint('ringtone: $e');
    }
  }

  @override
  void show(CallNotice notice) {}

  // The runner tells the earpiece and the loudspeaker (call_audio.h).
  @override
  void onControls({required void Function(bool muted) muted, required void Function(bool deafened) deafened}) {
    _call.setMethodCallHandler((call) async {
      if (call.method == 'outputs') {
        callOutputs.value = [
          for (final output in call.arguments as List<Object?>? ?? const [])
            if (output is Map) AudioOutput.from(output),
        ];
      }
    });
  }

  @override
  void pictureInPicture(bool allowed) {}

  void _invoke(String method) =>
      _call.invokeMethod<void>(method).catchError((Object e) => debugPrint('call sound: $e'));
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

/// The phone's cameras, filmed outside the core, which takes each frame:
/// Android's through Camera2 in the app (android/…/Cameras.kt), Sailfish's
/// through GStreamer in its runner (sailfish/runner/camera.h, [sailfish]).
class AndroidCameras {
  AndroidCameras({bool sailfish = false})
    : _channel = sailfish
          ? const MethodChannel('miscord/camera', JSONMethodCodec())
          : const MethodChannel('miscord/camera');

  final MethodChannel _channel;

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
