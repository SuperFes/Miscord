import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'call_platform.dart';
import 'sailfish.dart';
import 'call_drawing.dart';
import 'any_app_key.dart';
import 'global_shortcut.dart';
import 'soundboard.dart';
import 'watch_together.dart';
import 'tray.dart' show AppWindow;
import 'rust/api/calls.dart';
import 'rust/api/camera.dart' as camera;
import 'rust/api/camera.dart' show CameraBackground, CameraDevice;
import 'rust/api/screen.dart' as screen;
import 'rust/api/screen.dart'
    show
        ScreenEvent,
        ScreenEvent_Started,
        ScreenEvent_Ended,
        ScreenEvent_Failed,
        ScreenSound,
        ScreenSound_None,
        ShareSource,
        SoundApp;
import 'rust/api/client.dart';
import 'rust/api/timeline_types.dart' show TimelineKind, UploadOptions;
import 'errors.dart';
import 'l10n.dart';
import 'limits.dart';
import 'proxy.dart' show callsAllowed, callsBlockedByProxy;

const _prefsKey = 'voice.settings';

/// How sharp and smooth a shared screen is sent, as Discord's Go Live
/// picker: its height, 0 for the source's own, and frames a second. The
/// bitrate follows, up to what the channel and its server allow.
typedef GoLive = ({int height, int fps});

/// What there is to pick from; the second is the default.
const goLivePresets = <GoLive>[
  (height: 720, fps: 30),
  (height: 1080, fps: 30),
  (height: 1080, fps: 60),
  (height: 1440, fps: 60),
  (height: 0, fps: 60),
];
const _peopleKey = 'voice.people';
const _mutedKey = 'voice.muted';
const _deafenedKey = 'voice.deafened';

/// Settings → Voice & Video, as kept on this device.
@immutable
class VoicePrefs {
  const VoicePrefs({
    this.inputDevice,
    this.outputDevice,
    this.inputVolume = 1,
    this.outputVolume = 1,
    this.noiseSuppression = true,
    this.highPass = true,
    this.autoSensitivity = true,
    this.threshold = -50,
    this.echoCancellation = true,
    this.autoGain = false,
    this.musicMode = false,
    this.soundboards = true,
    this.clips = false,
    this.sounds = true,
    this.pushToTalk = false,
    this.talkKey,
    this.attenuation = 0,
    this.attenuateOthers = true,
    this.attenuateMe = false,
    this.camera,
    this.cameraBackground = 'none',
    this.joinOnOpen = false,
    this.goLive = const (height: 1080, fps: 30),
  });

  /// Null for the system's default, which follows a headset plugged in.
  final String? inputDevice;
  final String? outputDevice;
  final double inputVolume;
  final double outputVolume;
  final bool noiseSuppression;
  final bool highPass;
  final bool autoSensitivity;

  /// dBFS the microphone has to pass to count as speaking.
  final double threshold;

  /// Takes what the speakers play back out of the microphone.
  final bool echoCancellation;

  /// Evens out a quiet or loud microphone.
  final bool autoGain;

  /// The microphone as it is, for an instrument or a game's sound: no
  /// noise suppression, filter, echo cancellation, automatic gain or
  /// gate, at 128 kbps or better.
  final bool musicMode;

  /// Others' soundboards are heard, where they come on their own track
  /// (everyone in the call on Miscord); off, only ours.
  final bool soundboards;

  /// The last 30 seconds of streams we watch are kept on this device, for
  /// clips. Off by default: keeping them costs some processor time.
  final bool clips;

  /// Chimes for joining, leaving, muting and deafening.
  final bool sounds;

  /// Heard only while a key is held.
  final bool pushToTalk;

  /// The key for it while Miscord is focused ([LogicalKeyboardKey.keyId]);
  /// the desktop's global shortcut works anywhere.
  final int? talkKey;

  /// How far other apps are turned down while the call talks: 0, not at
  /// all, to 1, silent. Linux desktops only.
  final double attenuation;

  /// Other apps are turned down while someone else in the call speaks,
  /// and while we do.
  final bool attenuateOthers;
  final bool attenuateMe;

  /// The camera to film with; null for the first there is.
  final String? camera;

  /// What's behind us on camera: `none`, `blur`, `builtin:<name>` (one of
  /// the pictures that come with Miscord) or `picture:<path>` (our own,
  /// copied into Miscord's files).
  final String cameraBackground;

  /// [cameraBackground] as the core takes it.
  CameraBackground get background => switch (cameraBackground) {
    'blur' => const CameraBackground.blur(),
    final b when b.startsWith('builtin:') => CameraBackground.builtIn(name: b.substring(8)),
    final b when b.startsWith('picture:') => CameraBackground.picture(path: b.substring(8)),
    _ => const CameraBackground.none(),
  };

  /// Opening a voice channel joins its call, as on Discord; otherwise its
  /// Join button does.
  final bool joinOnOpen;

  /// What screens were last shared at, picked again next time.
  final GoLive goLive;

  VoiceSettings get settings => VoiceSettings(
    inputDevice: inputDevice,
    outputDevice: outputDevice,
    inputVolume: inputVolume,
    outputVolume: outputVolume,
    noiseSuppression: noiseSuppression,
    highPass: highPass,
    autoSensitivity: autoSensitivity,
    threshold: threshold,
    echoCancellation: echoCancellation,
    autoGain: autoGain,
    musicMode: musicMode,
    soundboards: soundboards,
    clips: clips,
    sounds: sounds,
    pushToTalk: pushToTalk,
    attenuation: attenuation,
    attenuateOthers: attenuateOthers,
    attenuateMe: attenuateMe,
  );

  VoicePrefs copyWith({
    String? Function()? inputDevice,
    String? Function()? outputDevice,
    double? inputVolume,
    double? outputVolume,
    bool? noiseSuppression,
    bool? highPass,
    bool? autoSensitivity,
    double? threshold,
    bool? echoCancellation,
    bool? autoGain,
    bool? musicMode,
    bool? soundboards,
    bool? clips,
    bool? sounds,
    bool? pushToTalk,
    int? Function()? talkKey,
    double? attenuation,
    bool? attenuateOthers,
    bool? attenuateMe,
    String? Function()? camera,
    String? cameraBackground,
    bool? joinOnOpen,
    GoLive? goLive,
  }) => VoicePrefs(
    inputDevice: inputDevice == null ? this.inputDevice : inputDevice(),
    outputDevice: outputDevice == null ? this.outputDevice : outputDevice(),
    inputVolume: inputVolume ?? this.inputVolume,
    outputVolume: outputVolume ?? this.outputVolume,
    noiseSuppression: noiseSuppression ?? this.noiseSuppression,
    highPass: highPass ?? this.highPass,
    autoSensitivity: autoSensitivity ?? this.autoSensitivity,
    threshold: threshold ?? this.threshold,
    echoCancellation: echoCancellation ?? this.echoCancellation,
    autoGain: autoGain ?? this.autoGain,
    musicMode: musicMode ?? this.musicMode,
    soundboards: soundboards ?? this.soundboards,
    clips: clips ?? this.clips,
    sounds: sounds ?? this.sounds,
    pushToTalk: pushToTalk ?? this.pushToTalk,
    talkKey: talkKey == null ? this.talkKey : talkKey(),
    attenuation: attenuation ?? this.attenuation,
    attenuateOthers: attenuateOthers ?? this.attenuateOthers,
    attenuateMe: attenuateMe ?? this.attenuateMe,
    camera: camera == null ? this.camera : camera(),
    cameraBackground: cameraBackground ?? this.cameraBackground,
    joinOnOpen: joinOnOpen ?? this.joinOnOpen,
    goLive: goLive ?? this.goLive,
  );

  Map<String, Object?> toJson() => {
    'input_device': inputDevice,
    'output_device': outputDevice,
    'input_volume': inputVolume,
    'output_volume': outputVolume,
    'noise_suppression': noiseSuppression,
    'high_pass': highPass,
    'auto_sensitivity': autoSensitivity,
    'threshold': threshold,
    'echo_cancellation': echoCancellation,
    'auto_gain': autoGain,
    'music_mode': musicMode,
    'soundboards': soundboards,
    'clips': clips,
    'sounds': sounds,
    'push_to_talk': pushToTalk,
    'talk_key': talkKey,
    'attenuation': attenuation,
    'attenuate_others': attenuateOthers,
    'attenuate_me': attenuateMe,
    'camera': camera,
    'camera_background': cameraBackground,
    'join_on_open': joinOnOpen,
    'go_live_height': goLive.height,
    'go_live_fps': goLive.fps,
  };

  factory VoicePrefs.fromJson(Map<String, Object?> json) {
    double number(String key, double fallback) => (json[key] as num?)?.toDouble() ?? fallback;
    const d = VoicePrefs();
    return VoicePrefs(
      inputDevice: json['input_device'] as String?,
      outputDevice: json['output_device'] as String?,
      inputVolume: number('input_volume', d.inputVolume),
      outputVolume: number('output_volume', d.outputVolume),
      noiseSuppression: json['noise_suppression'] as bool? ?? d.noiseSuppression,
      highPass: json['high_pass'] as bool? ?? d.highPass,
      autoSensitivity: json['auto_sensitivity'] as bool? ?? d.autoSensitivity,
      threshold: number('threshold', d.threshold),
      echoCancellation: json['echo_cancellation'] as bool? ?? d.echoCancellation,
      autoGain: json['auto_gain'] as bool? ?? d.autoGain,
      musicMode: json['music_mode'] as bool? ?? d.musicMode,
      soundboards: json['soundboards'] as bool? ?? d.soundboards,
      clips: json['clips'] as bool? ?? d.clips,
      sounds: json['sounds'] as bool? ?? d.sounds,
      pushToTalk: json['push_to_talk'] as bool? ?? d.pushToTalk,
      talkKey: (json['talk_key'] as num?)?.toInt(),
      attenuation: number('attenuation', d.attenuation),
      attenuateOthers: json['attenuate_others'] as bool? ?? d.attenuateOthers,
      attenuateMe: json['attenuate_me'] as bool? ?? d.attenuateMe,
      camera: json['camera'] as String?,
      cameraBackground: json['camera_background'] as String? ?? d.cameraBackground,
      joinOnOpen: json['join_on_open'] as bool? ?? d.joinOnOpen,
      goLive: (
        height: (json['go_live_height'] as num?)?.toInt() ?? d.goLive.height,
        fps: (json['go_live_fps'] as num?)?.toInt() ?? d.goLive.fps,
      ),
    );
  }

  @override
  bool operator ==(Object other) => other is VoicePrefs && jsonEncode(other.toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}

/// What [Voice] asks of the core; a fake in tests.
abstract interface class VoiceBackend {
  Stream<List<RoomCall>> watchCalls();

  /// Our own soundboard sounds and entrance sound, and changing them.
  Stream<OwnSounds> watchOwnSounds();
  Future<void> addOwnSound(String name, String emoji, Uint8List data, String filename);
  Future<void> removeOwnSound(String id);
  Future<void> setEntranceSound(String? entrance);
  Future<Uint8List> ownSoundWav(String url);

  /// Each voice channel's status, and setting the one of a call we're in.
  Stream<List<VoiceStatus>> watchVoiceStatuses();
  Future<void> setVoiceStatus(String roomId, String? status);

  /// Draws the video [trackSid] of the call we're in into [view], a
  /// [VideoTextures] view, hearing its size as it changes.
  Stream<VideoSize> showVideo(BigInt view, String trackSid);
  void hideVideo(BigInt view);

  /// [view] is shown [height] physical pixels tall, so a camera on it is
  /// sent at the size that's sharp there and no bigger.
  void videoShownAt(BigInt view, int height);

  /// The cameras there are, filming with one, and seeing it.
  Future<List<CameraDevice>> cameras();
  Future<void> startCamera(String? id);
  void stopCamera();
  Stream<VideoSize> showCamera(BigInt view);

  /// Sends the camera in the call we're in, or takes it out.
  Future<void> setCamera(bool on);

  /// Puts [background] behind us on camera, in our view and the call's.
  Future<void> setCameraBackground(CameraBackground background);

  /// A built-in background, small, as a PNG.
  Future<Uint8List?> backgroundPreview(String name);

  /// Captures [source], from [shareSources], or on Wayland and Android,
  /// with none, the screen once it's picked there, hearing when that starts
  /// and ends; [stopCapturingScreen] stops it. And seeing what's captured.
  Stream<ScreenEvent> captureScreen({ShareSource? source});

  /// The screens and windows to pick from, where Miscord asks (X11 and
  /// Windows); none where the desktop or the phone asks itself.
  Future<List<ShareSource>> shareSources();

  /// A picture of [source] as it is, as a PNG, for the picker.
  Future<Uint8List?> shareSourcePicture(ShareSource source);
  void stopCapturingScreen();
  Stream<VideoSize> showScreen(BigInt view);

  /// Shares the screen in the call we're in, or takes it out.
  Future<void> setScreen(bool on);

  /// Captures and shares screens from now on at [goLive].
  void setGoLive(GoLive goLive);

  /// The apps playing sound, whose sound can go with the screen; none
  /// where that can't be done.
  Future<List<SoundApp>> soundApps();

  /// Sends [sound] with the shared screen, in place of any.
  Future<void> setScreenSound(ScreenSound sound);

  /// Who's speaking in the calls [listenTo] watches, which we're not in.
  Stream<List<RoomCall>> watchSpeakers();
  Future<void> listenTo(List<String> roomIds);

  Stream<CallState> join(
    String roomId,
    VoiceSettings settings, {
    required bool muted,
    required bool deafened,
    required List<PersonVolume> people,
    bool video = false,
    bool alongside = false,
  });
  Future<void> leave();

  /// Whether we're in [roomId]'s call on another of our devices.
  Future<bool> inCallElsewhere(String roomId);
  void setMuted(bool muted);
  void setDeafened(bool deafened);

  /// Raises our hand in the call, or lowers it; sends a reaction to it,
  /// false while our last one still shows. As Element Call's.
  Future<void> setHand(bool raised);
  Future<bool> react(String emoji, String name);

  /// Brings [userId] up on the stage of the call we're in, or sends them
  /// back to the audience; moderators only.
  Future<void> setSpeaker(String userId, bool speaking);

  /// The last 30 seconds of [participant]'s screen, which we're watching,
  /// as an MP4.
  Future<Uint8List> clipStream(String participant);

  /// Posts [clip] in [roomId]'s chat, as [name].
  Future<void> postClip(String roomId, Uint8List clip, String name);
  void setPerson(PersonVolume person);
  Future<void> setSettings(VoiceSettings settings);

  /// The push-to-talk key went down or up.
  void setTalking(bool talking);

  /// The calls ringing us, now and on every change.
  Stream<List<IncomingCall>> watchRings();
  Future<void> decline(String roomId);

  /// The desktop's ringtone on or off.
  void setRinging(bool ringing);

  /// Plays a soundboard clip in the call we're in, to everyone and to us;
  /// false when it couldn't be. An [entrance] sound plays muted too.
  bool playClip(Int16List samples, int rate, {bool entrance = false});
  void stopClips();

  /// Plays a sound to us only, over the call we're in: a hand going up,
  /// or a reaction.
  void playSound(Int16List samples, int rate);
}

class RustVoiceBackend implements VoiceBackend {
  RustVoiceBackend(this.client);

  final MiscordClient client;

  @override
  Stream<List<RoomCall>> watchCalls() => client.watchCalls();

  @override
  Stream<OwnSounds> watchOwnSounds() => client.watchOwnSounds();

  @override
  Future<void> addOwnSound(String name, String emoji, Uint8List data, String filename) =>
      client.addOwnSound(name: name, emoji: emoji, data: data, filename: filename);

  @override
  Future<void> removeOwnSound(String id) => client.removeOwnSound(id: id);

  @override
  Future<void> setEntranceSound(String? entrance) => client.setEntranceSound(entrance: entrance);

  @override
  Future<Uint8List> ownSoundWav(String url) => client.ownSoundWav(url: url);

  @override
  Stream<List<VoiceStatus>> watchVoiceStatuses() => client.watchVoiceStatuses();

  @override
  Future<void> setVoiceStatus(String roomId, String? status) => client.setVoiceStatus(roomId: roomId, status: status);

  @override
  Stream<VideoSize> showVideo(BigInt view, String trackSid) => client.showVideo(view: view, trackSid: trackSid);

  @override
  void hideVideo(BigInt view) => client.hideVideo(view: view);

  @override
  void videoShownAt(BigInt view, int height) => client.videoShownAt(view: view, height: height);

  static final _android = _phoneCameras;

  @override
  Future<List<CameraDevice>> cameras() => _android?.list() ?? camera.cameras();

  @override
  Future<void> startCamera(String? id) => _android?.start(id) ?? camera.startCamera(id: id);

  @override
  void stopCamera() {
    if (_android case final android?) {
      android.stop();
    } else {
      camera.stopCamera();
    }
  }

  @override
  Stream<VideoSize> showCamera(BigInt view) => camera.showCamera(view: view);

  @override
  Future<void> setCamera(bool on) => client.setCamera(sending: on);

  @override
  Future<void> setCameraBackground(CameraBackground background) => camera.setCameraBackground(background: background);

  @override
  Future<Uint8List?> backgroundPreview(String name) => camera.cameraBackgroundPreview(name: name);

  // Android shares with MediaProjection, in the app; the core only shows
  // and sends it.
  static final _androidScreens = Platform.isAndroid ? AndroidScreens() : null;

  @override
  Stream<ScreenEvent> captureScreen({ShareSource? source}) =>
      _androidScreens?.capture() ?? screen.captureScreen(source: source);

  @override
  Future<List<ShareSource>> shareSources() async => Platform.isAndroid ? const [] : await screen.shareSources();

  @override
  Future<Uint8List?> shareSourcePicture(ShareSource source) => screen.shareSourcePicture(source: source, longest: 400);

  @override
  void stopCapturingScreen() {
    if (_androidScreens case final android?) {
      android.stop();
    } else {
      screen.stopCapturingScreen();
    }
  }

  @override
  Stream<VideoSize> showScreen(BigInt view) => screen.showScreen(view: view);

  @override
  Future<void> setScreen(bool on) => client.setScreen(sharing: on);

  @override
  void setGoLive(GoLive goLive) => screen.setGoLive(height: goLive.height, fps: goLive.fps);

  @override
  Future<List<SoundApp>> soundApps() => screen.soundApps();

  @override
  Future<void> setScreenSound(ScreenSound sound) async {
    final android = _androidScreens;
    if (android == null) return client.setScreenSound(sound: sound);
    // The core listens first, then the phone records into it.
    if (sound is ScreenSound_None) {
      await android.sound(false);
      return client.setScreenSound(sound: sound);
    }
    await client.setScreenSound(sound: sound);
    try {
      await android.sound(true);
    } catch (_) {
      await client.setScreenSound(sound: const ScreenSound.none());
      rethrow;
    }
  }

  @override
  Stream<List<RoomCall>> watchSpeakers() => client.watchCallSpeakers();

  @override
  Future<void> listenTo(List<String> roomIds) => client.listenToCalls(roomIds: roomIds);

  @override
  Stream<CallState> join(
    String roomId,
    VoiceSettings settings, {
    required bool muted,
    required bool deafened,
    required List<PersonVolume> people,
    bool video = false,
    bool alongside = false,
  }) => client.joinCall(
    roomId: roomId,
    settings: settings,
    muted: muted,
    deafened: deafened,
    people: people,
    video: video,
    alongside: alongside,
  );

  @override
  Future<void> leave() => client.leaveCall();

  @override
  Future<bool> inCallElsewhere(String roomId) => client.inCallElsewhere(roomId: roomId);

  @override
  bool playClip(Int16List samples, int rate, {bool entrance = false}) =>
      client.playCallClip(samples: samples, rate: rate, entrance: entrance);

  @override
  void playSound(Int16List samples, int rate) => client.playCallSound(samples: samples, rate: rate);

  @override
  void stopClips() => client.stopCallClips();

  @override
  void setMuted(bool muted) => client.setCallMuted(muted: muted);

  @override
  void setDeafened(bool deafened) => client.setCallDeafened(deafened: deafened);

  @override
  Future<void> setHand(bool raised) => client.setCallHand(raised: raised);

  @override
  Future<bool> react(String emoji, String name) => client.callReact(emoji: emoji, name: name);

  @override
  Future<void> setSpeaker(String userId, bool speaking) => client.setCallSpeaker(userId: userId, speaking: speaking);

  @override
  Future<Uint8List> clipStream(String participant) => client.clipStream(participant: participant);

  @override
  Future<void> postClip(String roomId, Uint8List clip, String name) async {
    final timeline = await client.openTimeline(roomId: roomId, kind: TimelineKind.serverChannel);
    try {
      await timeline.sendBytes(
        data: clip,
        filename: name,
        options: const UploadOptions(compress: false, viewOnce: false),
      );
    } finally {
      timeline.dispose();
    }
  }

  @override
  void setPerson(PersonVolume person) => client.setPersonVolume(person: person);

  @override
  Future<void> setSettings(VoiceSettings settings) => client.setCallVoiceSettings(settings: settings);

  @override
  void setTalking(bool talking) => setPushToTalk(talking: talking);

  @override
  Stream<List<IncomingCall>> watchRings() => client.watchRings();

  @override
  Future<void> decline(String roomId) => client.declineCall(roomId: roomId);

  @override
  void setRinging(bool ringing) {
    try {
      playRingtone(ringing: ringing);
    } catch (e) {
      debugPrint('ringtone: $e');
    }
  }
}

/// Voice: who's in each room's call, the call we're in, mute and deafen,
/// everyone's volume and the sound settings. Mute, deafen and volumes are
/// remembered between calls, as in Discord.
/// Whether this app's in a call, whichever account's: switching accounts
/// leaves it, so it asks first.
final callInProgress = ValueNotifier(false);

/// A [ChangeNotifier] anyone holding it may set off.
class _Pulse extends ChangeNotifier {
  void pulse() => notifyListeners();
}

// Android films with Camera2, in the app, and Sailfish with GStreamer, in
// its runner; the core only shows and sends it.
final _phoneCameras = Platform.isAndroid
    ? AndroidCameras()
    : isSailfish
    ? AndroidCameras(sailfish: true)
    : null;

/// A camera to read codes with: the call's ([Voice]), or [LoneCamera] where
/// there's no account to call from yet.
abstract interface class ScanCamera {
  Future<List<CameraDevice>> cameras();

  /// Films for [user] until [releaseCamera]; false, with [cameraError],
  /// when it can't. With [camera], that one.
  Future<bool> useCamera(Object user, {String? camera});

  /// Films with [camera] for now, while [user] is all that's using it.
  Future<bool> switchCamera(Object user, String camera);
  void releaseCamera(Object user);
  String? get cameraError;

  /// What the camera films, drawn in `view`, until [hideVideo].
  Stream<VideoSize> showCamera(BigInt view);
  void hideVideo(BigInt view);
  void videoShownAt(BigInt view, int height);
}

/// The camera on its own, with no call around it: scanning another
/// device's code to sign in.
class LoneCamera implements ScanCamera {
  final _users = <Object>{};
  String? _error;

  @override
  String? get cameraError => _error;

  @override
  Future<List<CameraDevice>> cameras() => _phoneCameras?.list() ?? camera.cameras();

  Future<bool> _film(String? id) async {
    try {
      await (_phoneCameras?.start(id) ?? camera.startCamera(id: id));
      _error = null;
      return true;
    } catch (e) {
      _error = errorText(e);
      return false;
    }
  }

  void _stop() {
    if (_phoneCameras case final phone?) {
      phone.stop();
    } else {
      camera.stopCamera();
    }
  }

  @override
  Future<bool> useCamera(Object user, {String? camera}) async {
    final first = _users.isEmpty;
    _users.add(user);
    if (!first) return true;
    final filming = await _film(camera);
    if (!filming) {
      _users.remove(user);
    } else if (_users.isEmpty) {
      // Released while it was starting.
      _stop();
    }
    return filming && _users.contains(user);
  }

  @override
  Future<bool> switchCamera(Object user, String camera) async {
    if (_users.length != 1 || !_users.contains(user)) return false;
    return _film(camera);
  }

  @override
  void releaseCamera(Object user) {
    if (_users.remove(user) && _users.isEmpty) _stop();
  }

  @override
  Stream<VideoSize> showCamera(BigInt view) => camera.showCamera(view: view);

  @override
  void hideVideo(BigInt view) => camera.hideCamera(view: view);

  @override
  void videoShownAt(BigInt view, int height) {}
}

class Voice extends ChangeNotifier implements ScanCamera {
  /// Who's speaking changed, and nothing else: the speaking rings and the
  /// call's tiles follow it, not everything that listens to the call.
  Listenable get speakingChanged => _speaking;
  final _speaking = _Pulse();

  Voice(
    this._backend, {
    required this.ownId,
    this.platform,
    this.shortcut,
    this.anyAppKey,
    this.ink,
    this.watchBackend,
    this.watchPlayer,
  }) {
    addListener(_tellInProgress);
    addListener(_keepAwake);
    platform?.onControls(muted: setMuted, deafened: setDeafened);
    HardwareKeyboard.instance.addHandler(_onKey);
    try {
      _callsSub = _backend.watchCalls().listen((calls) {
        _calls = {for (final call in calls) call.roomId: call.userIds};
        _resumeIfDue();
        notifyListeners();
      }, onError: (Object e) => debugPrint('calls: $e'));
      _speakersSub = _backend.watchSpeakers().listen((speakers) {
        _speakers = {for (final call in speakers) call.roomId: call.userIds};
        _speaking.pulse();
      }, onError: (Object e) => debugPrint('speakers: $e'));
      _ringsSub = _backend.watchRings().listen((rings) {
        _rings = rings;
        _ringtone();
        notifyListeners();
      }, onError: (Object e) => debugPrint('rings: $e'));
    } catch (e) {
      // Clients without calls, as in tests.
      debugPrint('calls: $e');
    }
    try {
      _ownSoundsSub = _backend.watchOwnSounds().listen((own) {
        _ownSounds = own;
        notifyListeners();
      }, onError: (Object e) => debugPrint('own sounds: $e'));
    } catch (e) {
      debugPrint('own sounds: $e');
    }
    try {
      _statusesSub = _backend.watchVoiceStatuses().listen((statuses) {
        _statuses = {for (final s in statuses) s.roomId: s.status};
        notifyListeners();
      }, onError: (Object e) => debugPrint('voice statuses: $e'));
    } catch (e) {
      debugPrint('voice statuses: $e');
    }
    try {
      // Calls we're not in aren't watched while Miscord is out of sight.
      _lifecycle = AppLifecycleListener(
        onStateChange: (state) {
          _foreground = state == AppLifecycleState.resumed || state == AppLifecycleState.inactive;
          _relisten();
          _resumeIfDue();
        },
      );
    } catch (e) {
      debugPrint('lifecycle: $e');
    }
    AppWindow.beforeQuit.add(_leaveOnQuit);
    unawaited(_load());
  }

  /// Quitting leaves the call first, so the others see us go at once,
  /// but remembers it: starting again soon after joins it again.
  Future<void> _leaveOnQuit() => roomId == null ? Future.value() : leave(remember: true);

  /// Where the call we're in is remembered, with when we were last in it.
  String get _callKey => 'voice.call.$ownId';

  /// Starting again within this long of being in a call joins it again, as
  /// after a restart, an update or Miscord breaking; later, it's over.
  static const resumeWithin = Duration(minutes: 5);

  /// How long after starting a remembered call is waited for: until sync
  /// says who's in it, and Miscord is in sight.
  static const resumeWaits = Duration(minutes: 1);

  /// How often being in a call is noted, for [resumeWithin].
  static const _beatEvery = Duration(seconds: 30);
  Timer? _beat;

  /// The call to join again once someone's in it, until [_resumeUntil].
  ({String roomId, String place})? _resume;
  DateTime? _resumeUntil;

  void _remember(String roomId, String place) {
    final at = DateTime.now().millisecondsSinceEpoch;
    _save((p) => p.setString(_callKey, jsonEncode({'room': roomId, 'place': place, 'at': at})));
  }

  void _forget() {
    _beat?.cancel();
    _beat = null;
    _save((p) => p.remove(_callKey));
  }

  void _resumeIfDue() {
    final resume = _resume;
    if (resume == null) return;
    if (DateTime.now().isAfter(_resumeUntil!)) {
      _resume = null;
      _forget();
      return;
    }
    // Not from the background, as when a notification starts Miscord.
    if (roomId != null || !_foreground) return;
    // Nobody left to talk to: the call's over.
    if (!(_calls[resume.roomId] ?? const []).any((u) => u != ownId)) return;
    _resume = null;
    unawaited(_resumeUnlessElsewhere(resume.roomId, resume.place));
  }

  /// Joins the call we were in again, unless we're in it on another device
  /// now, as when the phone took it over while this one restarted.
  Future<void> _resumeUnlessElsewhere(String room, String place) async {
    bool elsewhere;
    try {
      elsewhere = await _backend.inCallElsewhere(room);
    } catch (e) {
      debugPrint('call elsewhere: $e');
      elsewhere = false;
    }
    if (elsewhere) {
      _forget();
      return;
    }
    // Joined something else meanwhile.
    if (roomId != null) return;
    join(room, place: place);
  }

  final VoiceBackend _backend;

  /// The phone's side of a call; null on desktops.
  final CallPlatform? platform;

  /// Push-to-talk's shortcut anywhere on the desktop; null where there's
  /// none.
  final GlobalShortcut? shortcut;

  /// Push-to-talk's key heard in any app, not only while Miscord's
  /// focused; null where there's no such thing (all but Windows).
  final AnyAppKey? anyAppKey;
  bool _talking = false;
  bool _shortcutBound = false;

  /// Bumped by every join and leave, so a join still asking for the
  /// microphone knows it was overtaken.
  int _joins = 0;

  /// Us.
  final String ownId;
  StreamSubscription<List<RoomCall>>? _callsSub;
  StreamSubscription<List<RoomCall>>? _speakersSub;
  AppLifecycleListener? _lifecycle;
  bool _foreground = true;

  /// Calls on screen, by room, with how many places show each.
  final Map<String, int> _watched = {};

  /// The calls the core is listening to for who's speaking.
  Set<String> _listening = const {};

  /// Who's speaking in calls we're not in, by room.
  Map<String, List<String>> _speakers = const {};
  StreamSubscription<List<IncomingCall>>? _ringsSub;
  List<IncomingCall> _rings = const [];
  bool _ringing = false;
  StreamSubscription<CallState>? _stateSub;

  Map<String, List<String>> _calls = const {};
  StreamSubscription<List<VoiceStatus>>? _statusesSub;
  StreamSubscription<OwnSounds>? _ownSoundsSub;
  OwnSounds _ownSounds = const OwnSounds(sounds: [], entrance: null);

  /// Our own soundboard sounds, as clips.
  List<SoundClip> get ownClips => [
    for (final s in _ownSounds.sounds) SoundClip(s.id, s.name, s.emoji.isEmpty ? '🔊' : s.emoji, url: s.url),
  ];

  /// The clip everyone hears as we join a call: one of ours, or one of
  /// Miscord's; null for none.
  SoundClip? get entrance => switch (_ownSounds.entrance) {
    null => null,
    final id => [...ownClips, ...soundClips].where((c) => c.id == id).firstOrNull,
  };

  /// Adds a sound of our own, made from [data], a sound file called
  /// [filename], cut to five seconds.
  Future<void> addOwnSound(String name, String emoji, Uint8List data, String filename) =>
      _backend.addOwnSound(name, emoji, data, filename);

  Future<void> removeOwnSound(SoundClip clip) => _backend.removeOwnSound(clip.id);

  /// Sets the sound everyone hears as we join a call, or none.
  Future<void> setEntrance(SoundClip? clip) => _backend.setEntranceSound(clip?.id);

  /// The entrance sound's due once the call we're joining is connected.
  bool _entranceDue = false;
  Map<String, String> _statuses = const {};
  CallState? _state;
  VoicePrefs _prefs = const VoicePrefs();
  Map<String, PersonVolume> _people = {};
  bool _muted = false;
  bool _deafened = false;

  /// Who's in each room's call, the earliest first.
  Map<String, List<String>> get calls => _calls;

  /// What [roomId]'s voice channel is for right now, while someone's in
  /// its call.
  String? statusOf(String roomId) => (_calls[roomId]?.isNotEmpty ?? false) ? _statuses[roomId] : null;

  /// Sets the status of the voice channel we're in the call of, or clears
  /// it with null or a blank one.
  Future<void> setStatus(String roomId, String? status) async {
    final line = status?.trim();
    await _backend.setVoiceStatus(roomId, line == null || line.isEmpty ? null : line);
  }

  /// The call we're in, or joining; null when in none.
  CallState? get state => _state;

  /// The room of the call we're in or joining.
  String? get roomId => switch (_state?.phase) {
    CallPhase.connecting || CallPhase.connected || CallPhase.reconnecting => _state!.roomId,
    _ => null,
  };

  VoicePrefs get prefs => _prefs;
  bool get muted => _muted;

  /// A soundboard clip can be played now: connected, and neither muted nor
  /// deafened nor in a stage's audience, as the others would hear it.
  bool get canPlayClips => state?.phase == CallPhase.connected && !_muted && !_deafened && !inAudience;

  /// The stage, when the call we're in is in a stage channel.
  StageState? get stage => _state?.phase == CallPhase.connected ? _state!.stage : null;

  /// We're in a stage's audience: our microphone's held off until a
  /// moderator brings us up.
  bool get inAudience => stage != null && !stage!.speakers.contains(ownId);

  /// Whether [userId] is on the stage of the call we're in; everyone is,
  /// in a call that isn't a stage's.
  bool onStage(String userId) => stage?.speakers.contains(userId) ?? true;

  /// Brings [userId] up on stage, or sends them back to the audience.
  Future<void> setSpeaker(String userId, bool speaking) => _backend.setSpeaker(userId, speaking);

  /// The last 30 seconds of [participant]'s screen, turning clips on first
  /// when they're off (then there's nothing yet, and it says so).
  Future<Uint8List> clip(String participant) async {
    if (!prefs.clips) await setPrefs(prefs.copyWith(clips: true));
    return _backend.clipStream(participant);
  }

  /// Posts [clip] in the call's channel, as [name].
  Future<void> postClip(Uint8List clip, String name) async {
    final room = roomId;
    if (room == null) throw StateError('not in a call');
    await _backend.postClip(room, clip, name);
  }

  /// Plays [clip] to everyone in the call, and to us; false when it can't be.
  /// An [entrance] sound plays muted or deafened too, as Discord's does.
  Future<bool> playClip(SoundClip clip, {bool entrance = false}) async {
    bool can() => entrance ? state?.phase == CallPhase.connected : canPlayClips;
    if (!can()) return false;
    final sound = await loadClip(clip, fetch: _backend.ownSoundWav);
    if (sound == null || !can()) return false;
    return _backend.playClip(sound.samples, sound.rate, entrance: entrance);
  }

  /// Stops our clips, for everyone.
  void stopClips() => _backend.stopClips();
  bool get deafened => _deafened;

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_prefsKey) case final json?) {
        _prefs = VoicePrefs.fromJson(jsonDecode(json) as Map<String, Object?>);
      }
      if (_prefs.cameraBackground != 'none') unawaited(_putBackground());
      if (prefs.getString(_peopleKey) case final json?) {
        _people = {
          for (final MapEntry(:key, :value) in (jsonDecode(json) as Map<String, Object?>).entries)
            key: PersonVolume(
              userId: key,
              volume: ((value as Map<String, Object?>)['volume'] as num?)?.toDouble() ?? 1,
              muted: value['muted'] as bool? ?? false,
              screenVolume: (value['screen'] as num?)?.toDouble() ?? 1,
              boardMuted: value['board_muted'] as bool? ?? false,
            ),
        };
      }
      _muted = prefs.getBool(_mutedKey) ?? false;
      _deafened = prefs.getBool(_deafenedKey) ?? false;
      if (prefs.getString(_callKey) case final json?) {
        final call = jsonDecode(json) as Map<String, Object?>;
        final at = DateTime.fromMillisecondsSinceEpoch(call['at'] as int);
        if (DateTime.now().difference(at) < resumeWithin && roomId == null) {
          _resume = (roomId: call['room'] as String, place: call['place'] as String? ?? '');
          _resumeUntil = DateTime.now().add(resumeWaits);
        } else {
          _forget();
        }
      }
      _pushToTalkChanged();
      _resumeIfDue();
      notifyListeners();
    } catch (e) {
      debugPrint('voice settings: $e');
    }
  }

  Future<void> _save(void Function(SharedPreferences prefs) write) async {
    try {
      write(await SharedPreferences.getInstance());
    } catch (e) {
      debugPrint('voice settings: $e');
    }
  }

  /// Joins the call in [roomId], leaving any other; [place] names it for
  /// the phone's notification. With [video], the camera goes on once we're
  /// in, and a DM rings the others as a video call.
  /// [alongside]: in it already on another of our devices, which stays, as
  /// when a second computer joins to share a screen; this one comes in
  /// muted and not hearing it, so the two don't echo each other.
  void join(String roomId, {String place = '', bool video = false, bool alongside = false}) {
    if (this.roomId == roomId) return;
    if (alongside) {
      _muted = _deafened = true;
      _save((p) => p.setBool(_mutedKey, true));
      _save((p) => p.setBool(_deafenedKey, true));
    }
    _resume = null;
    // Calls are WebRTC, which no proxy carries: the call server would see
    // the device's address.
    if (!callsAllowed) {
      _state = _ended(roomId, CallPhase.failed, callsBlockedByProxy);
      notifyListeners();
      return;
    }
    _stateSub?.cancel();
    _stateSub = null;
    _state = CallState(
      roomId: roomId,
      phase: CallPhase.connecting,
      encrypted: false,
      audio: false,
      muted: _muted,
      deafened: _deafened,
      speaking: false,
      speakingOnly: false,
      participants: const [],
      videos: const [],
      camera: false,
      screen: false,
      hands: const [],
      reactions: const [],
      handRaised: false,
    );
    _cameraOff();
    _screenOff();
    _ringtone();
    notifyListeners();
    _remember(roomId, place);
    _beat?.cancel();
    _beat = Timer.periodic(_beatEvery, (_) => _remember(roomId, place));
    _videoOnJoin = video;
    _entranceDue = true;
    // Filming already, so the picture's there as soon as we're in: a ring's
    // preview hands the camera on rather than it stopping and starting.
    if (video) unawaited(useCamera(#joining));
    unawaited(_connect(roomId, place, ++_joins, video: video, alongside: alongside));
  }

  /// How long after connecting the entrance sound plays: the others are
  /// hearing us by then.
  static const _entranceAfter = Duration(milliseconds: 700);

  /// The camera goes on once the call we're joining is connected.
  bool _videoOnJoin = false;

  Future<void> _connect(String roomId, String place, int join, {bool video = false, bool alongside = false}) async {
    if (platform case final platform?) {
      // Refused, the call goes on without the microphone: the others are
      // still heard.
      await platform.askMicrophone();
      if (join != _joins) return;
      platform.started(place);
    }
    _stateSub = _backend
        .join(
          roomId,
          _prefs.settings,
          muted: _muted,
          deafened: _deafened,
          people: _people.values.toList(),
          video: video,
          alongside: alongside,
        )
        .listen(
          (state) {
            // A previous call's goodbye.
            if (state.roomId != roomId) return;
            // Someone started or stopped speaking, and that's all.
            if (state.speakingOnly && _state?.phase == state.phase) {
              _state = state;
              _speaking.pulse();
              return;
            }
            final earlier = _state;
            final was = earlier?.phase;
            _state = state;
            if (was == CallPhase.connected && state.phase == CallPhase.connected) _soundsFor(earlier!, state);
            // Brought up on stage: the hand that asked comes down.
            if (state.handRaised && (state.stage?.speakers.contains(ownId) ?? false)) {
              unawaited(_backend.setHand(false).catchError((Object e) => debugPrint('hand: $e')));
            }
            // Back in after the connection dropped: what we shared went
            // with it, and goes into the call again. The camera and the
            // screen kept being captured meanwhile, so nothing's picked
            // again.
            if (state.phase == CallPhase.connected && was == CallPhase.reconnecting) unawaited(_shareAgain());
            // Drawing, once we're in.
            if (state.phase == CallPhase.connected && _drawing == null) _startDrawing();
            if (state.phase == CallPhase.connected) _startWatching();
            // Our entrance sound, as we're in, once the others' sound is
            // flowing; not on getting back in after a drop.
            if (state.phase == CallPhase.connected && _entranceDue) {
              _entranceDue = false;
              if (entrance case final clip?) {
                unawaited(
                  Future<void>.delayed(
                    _entranceAfter,
                    () => state.roomId == roomId ? playClip(clip, entrance: true) : null,
                  ),
                );
              }
            }
            // A video call: the camera on as we're in.
            if (state.phase == CallPhase.connected && _videoOnJoin) {
              _videoOnJoin = false;
              unawaited(setCamera(true).whenComplete(() => releaseCamera(#joining)));
            }
            final over = const {CallPhase.ended, CallPhase.failed, CallPhase.moved}.contains(state.phase);
            if (over) {
              _stopDrawing();
              _videoOnJoin = false;
              releaseCamera(#joining);
              // It gave up getting back in.
              if (was == CallPhase.reconnecting && state.phase == CallPhase.ended && state.message == null) {
                _state = _ended(roomId, CallPhase.ended, words.lostTheConnectionToTheCall);
              }
              _forget();
              _cameraOff();
              _screenOff();
              platform?.ended();
            }
            _ringtone();
            notifyListeners();
          },
          onError: (Object e) {
            _forget();
            _stopDrawing();
            _state = _ended(roomId, CallPhase.failed, errorText(e));
            _cameraOff();
            _screenOff();
            platform?.ended();
            notifyListeners();
          },
        );
  }

  bool get _reconnecting => _state?.phase == CallPhase.reconnecting;

  /// Sounds for what happened in the call between [before] and [now], as
  /// Element Call plays them: someone else's hand going up, and every
  /// reaction popping up, ours too. With the chimes, and like them only
  /// for what happens while we're in, not what was already there.
  void _soundsFor(CallState before, CallState now) {
    if (!_prefs.sounds) return;
    final raised = now.hands.any((h) => h.userId != ownId && !before.hands.contains(h));
    final seen = {for (final r in before.reactions) r.id};
    final reacted = now.reactions.where((r) => !seen.contains(r.id)).map((r) => r.name);
    for (final name in {if (raised) null, ...reacted}) {
      unawaited(
        loadCallSound(name).then((sound) {
          if (sound != null && _state?.phase == CallPhase.connected) _backend.playSound(sound.samples, sound.rate);
        }),
      );
    }
  }

  /// Where drawing in calls goes; none, none drawn (as in most tests).
  final InkBackend? ink;
  CallDrawing? _drawing;

  /// Drawing in the call we're in, once we're in.
  CallDrawing? get drawing => _drawing;

  void _startDrawing() {
    final ink = this.ink;
    if (ink == null) return;
    try {
      _drawing = CallDrawing(ink);
    } catch (e) {
      debugPrint('drawing: $e');
    }
  }

  void _stopDrawing() {
    _drawing?.dispose();
    _drawing = null;
    _together?.dispose();
    _together = null;
  }

  /// Where watching together goes, and what plays it here; none, nothing's
  /// watched (as in most tests).
  final WatchBackend? watchBackend;
  final WatchPlayer Function()? watchPlayer;
  WatchTogether? _together;

  /// Watching a video together in the call we're in, once we're in.
  WatchTogether? get together => _together;

  void _startWatching() {
    final backend = watchBackend;
    final player = watchPlayer;
    if (backend == null || player == null || _together != null) return;
    try {
      _together = WatchTogether(backend, player: player)..addListener(_togetherChanged);
    } catch (e) {
      debugPrint('watch together: $e');
    }
  }

  /// Something put on or taken off changes the call's tiles.
  bool _watchingSomething = false;
  void _togetherChanged() {
    final now = _together?.state != null;
    if (now == _watchingSomething) return;
    _watchingSomething = now;
    notifyListeners();
  }

  /// Sends the camera and screen we had on into the call we're back in.
  Future<void> _shareAgain() async {
    if (_cameraOn) {
      try {
        await _backend.setCamera(true);
        if (!_cameraOn) await _backend.setCamera(false);
      } catch (e) {
        _cameraError = _reason(e);
        _cameraOff();
      }
    }
    if (_screenShared) {
      final share = _screens;
      try {
        await _backend.setScreen(true);
        if (share != _screens) return await _unshare();
      } catch (e) {
        if (share != _screens) return;
        _screenError = _reason(e);
        _screenOff();
        return;
      }
      if (_screenSound is! ScreenSound_None) await _sendSound(share, _screenSound);
    }
  }

  /// Asks for the microphone where that's needed, as for the mic test;
  /// whether it may be used.
  Future<bool> askMicrophone() async => await platform?.askMicrophone() ?? true;

  CallState _ended(String roomId, CallPhase phase, [String? message]) => CallState(
    roomId: roomId,
    phase: phase,
    message: message,
    encrypted: false,
    audio: false,
    muted: false,
    deafened: false,
    speaking: false,
    speakingOnly: false,
    participants: const [],
    videos: const [],
    camera: false,
    screen: false,
    hands: const [],
    reactions: const [],
    handRaised: false,
  );

  /// Leaves the call; with [remember], starting again soon joins it again.
  Future<void> leave({bool remember = false}) async {
    final roomId = this.roomId;
    if (roomId == null) return;
    if (remember) {
      _beat?.cancel();
      _beat = null;
    } else {
      _forget();
    }
    _joins++;
    _stateSub?.cancel();
    _stateSub = null;
    _state = null;
    _stopDrawing();
    // Sharing stops first: on Android, asking the call's service to stop
    // sharing after it's gone would start it again.
    _videoOnJoin = false;
    releaseCamera(#joining);
    _cameraOff();
    _screenOff();
    platform?.ended();
    _ringtone();
    notifyListeners();
    await _backend.leave();
  }

  /// Forgets a failed call's message.
  void dismiss() {
    if (roomId != null) return;
    _state = null;
    notifyListeners();
  }

  void setMuted(bool muted) {
    _muted = muted;
    // Unmuting while deafened undeafens, as in Discord.
    if (!muted && _deafened) {
      _deafened = false;
      _backend.setDeafened(false);
      _save((p) => p.setBool(_deafenedKey, false));
    }
    _backend.setMuted(muted);
    _save((p) => p.setBool(_mutedKey, muted));
    notifyListeners();
  }

  void setDeafened(bool deafened) {
    _deafened = deafened;
    _backend.setDeafened(deafened);
    _save((p) => p.setBool(_deafenedKey, deafened));
    notifyListeners();
  }

  /// [userId]'s volume for us, whether we muted them, their screen's
  /// sound's volume, and whether we turned their soundboard off.
  PersonVolume person(String userId) =>
      _people[userId] ?? PersonVolume(userId: userId, volume: 1, muted: false, screenVolume: 1, boardMuted: false);

  void setPerson(String userId, {double? volume, bool? muted, double? screenVolume, bool? boardMuted}) {
    final now = person(userId);
    final next = PersonVolume(
      userId: userId,
      volume: volume ?? now.volume,
      muted: muted ?? now.muted,
      screenVolume: screenVolume ?? now.screenVolume,
      boardMuted: boardMuted ?? now.boardMuted,
    );
    _people[userId] = next;
    _backend.setPerson(next);
    _save(
      (p) => p.setString(
        _peopleKey,
        jsonEncode({
          for (final person in _people.values)
            if (person.volume != 1 || person.muted || person.screenVolume != 1 || person.boardMuted)
              person.userId: {
                'volume': person.volume,
                'muted': person.muted,
                'screen': person.screenVolume,
                'board_muted': person.boardMuted,
              },
        }),
      ),
    );
    notifyListeners();
  }

  Future<void> setPrefs(VoicePrefs prefs) async {
    if (prefs == _prefs) return;
    final otherCamera = prefs.camera != _prefs.camera;
    final otherBackground = prefs.cameraBackground != _prefs.cameraBackground;
    _prefs = prefs;
    if (otherBackground) unawaited(_putBackground());
    if (otherCamera && _cameraUsers.isNotEmpty) unawaited(_film());
    _pushToTalkChanged();
    notifyListeners();
    _save((p) => p.setString(_prefsKey, jsonEncode(prefs.toJson())));
    if (roomId != null) await _backend.setSettings(prefs.settings);
  }

  /// The push-to-talk key is held, or the phone's talk button.
  bool get talking => _talking;

  /// Push-to-talk's key went down or up.
  void talk(bool down) {
    if (down == _talking) return;
    _talking = down;
    _backend.setTalking(down);
    notifyListeners();
  }

  /// The in-window key, while Miscord is focused. It isn't swallowed:
  /// typing it still types.
  bool _onKey(KeyEvent event) {
    final key = _prefs.talkKey;
    if (!_prefs.pushToTalk || key == null || event.logicalKey.keyId != key) return false;
    if (event is KeyDownEvent) talk(true);
    if (event is KeyUpEvent) talk(false);
    return false;
  }

  /// Binds the global shortcut while push-to-talk is on.
  void _pushToTalkChanged() {
    final shortcut = this.shortcut;
    if (!_prefs.pushToTalk) talk(false);
    unawaited(anyAppKey?.listen(_prefs.pushToTalk ? _prefs.talkKey : null, talk));
    if (shortcut == null || _prefs.pushToTalk == _shortcutBound) return;
    _shortcutBound = _prefs.pushToTalk;
    unawaited(_shortcutBound ? shortcut.bind(talk) : shortcut.unbind());
  }

  /// The calls ringing us, other than the one we're in.
  List<IncomingCall> get rings => [
    for (final ring in _rings)
      if (ring.roomId != roomId) ring,
  ];

  /// Rings while a call rings us and we're in none: ringing over a call
  /// would drown it out.
  void _ringtone() {
    final on = rings.isNotEmpty && roomId == null;
    if (on == _ringing) return;
    _ringing = on;
    if (platform case final platform?) {
      platform.ring(on);
    } else {
      _backend.setRinging(on);
    }
  }

  /// Says no to the call ringing in [roomId]; the caller is told.
  Future<void> decline(String roomId) async {
    _rings = [
      for (final ring in _rings)
        if (ring.roomId != roomId) ring,
    ];
    _ringtone();
    notifyListeners();
    try {
      await _backend.decline(roomId);
    } catch (e) {
      debugPrint('declining: $e');
    }
  }

  /// Shows who's speaking in [roomId]'s call while it's on screen, as
  /// Discord's sidebar does for calls we're not in; [unwatchCall] when it
  /// goes.
  void watchCall(String roomId) {
    _watched.update(roomId, (n) => n + 1, ifAbsent: () => 1);
    _relisten();
  }

  void unwatchCall(String roomId) {
    if ((_watched[roomId] ?? 0) <= 1) {
      _watched.remove(roomId);
    } else {
      _watched[roomId] = _watched[roomId]! - 1;
    }
    _relisten();
  }

  /// Listens to the calls on screen that have someone in them, other than
  /// ours, which speaks for itself.
  void _relisten() {
    final ours = roomId;
    final want = _foreground
        ? {
            for (final room in _watched.keys)
              if (room != ours && (_calls[room]?.isNotEmpty ?? false)) room,
          }
        : const <String>{};
    if (want.length == _listening.length && want.containsAll(_listening)) return;
    _listening = want;
    if (want.isEmpty && _speakers.isNotEmpty) _speakers = const {};
    try {
      _backend.listenTo(want.toList()).catchError((Object e) => debugPrint('listening: $e'));
    } catch (e) {
      debugPrint('listening: $e');
    }
  }

  @override
  void notifyListeners() {
    _relisten();
    _showNotice();
    _offerPictureInPicture();
    super.notifyListeners();
  }

  /// Whether the phone may shrink the call into a window over other apps.
  bool _pictureInPicture = false;

  /// While the call has something to watch (someone's screen or camera),
  /// leaving Miscord keeps it playing in a small window, as Discord's app
  /// does; a call of voices alone keeps going in its notification.
  void _offerPictureInPicture() {
    final on = platform != null && (videos.isNotEmpty || _together?.state != null);
    if (on == _pictureInPicture) return;
    _pictureInPicture = on;
    platform!.pictureInPicture(on);
  }

  /// What the call's notification last said.
  CallNotice? _notice;

  /// When we got into the call, for its notification's timer.
  int? _connectedAt;

  void _showNotice() {
    final state = _state;
    if (platform == null || roomId == null || state == null) {
      _notice = null;
      _connectedAt = null;
      return;
    }
    if (state.phase == CallPhase.connected) _connectedAt ??= DateTime.now().millisecondsSinceEpoch;
    final notice = CallNotice(
      muted: _muted,
      deafened: _deafened,
      // People, not devices; each guest one of their own.
      others: {
        for (final p in state.participants)
          if (p.userId != ownId) p.guestName != null ? p.participant : p.userId,
      }.length,
      sharing: _screenShared,
      connectedAtMs: _connectedAt,
    );
    if (notice == _notice) return;
    _notice = notice;
    platform!.show(notice);
  }

  /// Whether [userId] is speaking in [roomId]'s call, ours or one on screen.
  bool speakingIn(String roomId, String userId) =>
      roomId == this.roomId ? speaking(userId) : (_speakers[roomId]?.contains(userId) ?? false);

  /// A guest's name, for a participant from a call link: they have no
  /// Matrix profile.
  String? guestName(String userId) =>
      _state?.participants.where((p) => p.userId == userId && p.guestName != null).firstOrNull?.guestName;

  /// Whether [userId] is speaking in the call we're in.
  bool speaking(String userId) {
    final state = _state;
    if (state == null || state.phase != CallPhase.connected) return false;
    if (userId == ownId) return state.speaking;
    return state.participants.any((p) => p.userId == userId && p.speaking);
  }

  /// The cameras and screens shared in the call we're in.
  /// Raised hands in the call we're in, the first raised first.
  List<RaisedHand> get hands => _state?.phase == CallPhase.connected ? _state!.hands : const [];

  /// Where [userId]'s hand is in line, from 1; null when it's down.
  int? handOf(String userId) {
    final at = hands.indexWhere((h) => h.userId == userId);
    return at < 0 ? null : at + 1;
  }

  /// Whether our hand's up.
  bool get handRaised => _state?.phase == CallPhase.connected && _state!.handRaised;

  /// The reaction [userId] sent that's showing now, if any.
  CallReaction? reactionOf(String userId) =>
      _state?.phase == CallPhase.connected ? _state!.reactions.where((r) => r.userId == userId).firstOrNull : null;

  /// Raises our hand, or lowers it, as Element Call does.
  Future<void> setHand(bool raised) => _backend.setHand(raised);

  /// Sends a reaction to the call; false while our last one still shows.
  Future<bool> react(String emoji, String name) => _backend.react(emoji, name);

  List<CallVideo> get videos => _state?.phase == CallPhase.connected ? _state!.videos : const [];

  Stream<VideoSize> showVideo(BigInt view, String trackSid) => _backend.showVideo(view, trackSid);
  @override
  void hideVideo(BigInt view) => _backend.hideVideo(view);
  @override
  void videoShownAt(BigInt view, int height) => _backend.videoShownAt(view, height);

  /// What's using the camera: the call, the settings' preview. It films
  /// while anything is.
  final Set<Object> _cameraUsers = {};
  bool _cameraOn = false;
  String? _cameraError;

  /// Our camera is on in the call, or being turned on.
  bool get cameraOn => _cameraOn;

  /// Why the camera couldn't be used, such as it being busy or refused.
  @override
  String? get cameraError => _cameraError;

  /// The cameras there are.
  @override
  Future<List<CameraDevice>> cameras() => _backend.cameras();

  /// The pictures that come with Miscord to put behind us on camera, as
  /// the core draws them (camera_backdrop.rs's BUILT_IN).
  static const builtInBackgrounds = ['dusk', 'ocean', 'forest', 'studio'];

  /// A built-in background, small, to pick it by.
  Future<Uint8List?> backgroundPreview(String name) async {
    try {
      return await _backend.backgroundPreview(name);
    } catch (e) {
      debugPrint('background preview: $e');
      return null;
    }
  }

  String? _backgroundError;

  /// Why the camera's background couldn't be put there, as a picture
  /// that's gone.
  String? get backgroundError => _backgroundError;

  Future<void> _putBackground() async {
    final wanted = _prefs.cameraBackground;
    try {
      await _backend.setCameraBackground(_prefs.background);
      if (wanted == _prefs.cameraBackground) _backgroundError = null;
    } catch (e) {
      if (wanted != _prefs.cameraBackground) return;
      _backgroundError = _reason(e);
    }
    notifyListeners();
  }

  /// Films with the chosen camera, or [camera]; false, with [cameraError],
  /// when it can't.
  Future<bool> _film([String? camera]) async {
    try {
      await _backend.startCamera(camera ?? _prefs.camera);
      _cameraError = null;
      return true;
    } catch (e) {
      _cameraError = _reason(e);
      return false;
    }
  }

  static String _reason(Object e) => errorText(e);

  /// Films for [user] until [releaseCamera]; false when the camera can't be
  /// used. With [camera], that one rather than the chosen one, unless
  /// something's filming already.
  @override
  Future<bool> useCamera(Object user, {String? camera}) async {
    final first = _cameraUsers.isEmpty;
    _cameraUsers.add(user);
    if (!first) return true;
    final filming = await _film(camera);
    if (!filming) {
      _cameraUsers.remove(user);
    } else if (_cameraUsers.isEmpty) {
      // Released while it was starting.
      _backend.stopCamera();
    }
    notifyListeners();
    return filming && _cameraUsers.contains(user);
  }

  /// Films with [camera] for now, while [user] is all that's using it: a
  /// scanner turning to the back camera. False when it can't, or isn't
  /// alone.
  @override
  Future<bool> switchCamera(Object user, String camera) async {
    if (_cameraUsers.length != 1 || !_cameraUsers.contains(user)) return false;
    final filming = await _film(camera);
    notifyListeners();
    return filming;
  }

  @override
  void releaseCamera(Object user) {
    if (_cameraUsers.remove(user) && _cameraUsers.isEmpty) _backend.stopCamera();
  }

  /// Turns our camera on in the call or off, as Discord's camera button.
  Future<void> setCamera(bool on) async {
    if (on == _cameraOn || (on && roomId == null)) return;
    _cameraOn = on;
    notifyListeners();
    if (!on) {
      try {
        await _backend.setCamera(false);
      } catch (e) {
        debugPrint('camera: $e');
      }
      _cameraOff();
      return;
    }
    if (!await useCamera(#call) || !_cameraOn) {
      _cameraOff();
      return;
    }
    // Sent once we're back in.
    if (_reconnecting) return;
    try {
      await _backend.setCamera(true);
      // Turned off while it was being sent.
      if (!_cameraOn) await _backend.setCamera(false);
    } catch (e) {
      _cameraError = _reason(e);
      _cameraOff();
    }
  }

  /// The call's done with the camera; one that ends takes it along.
  void _cameraOff() {
    final changed = _cameraOn || _cameraUsers.contains(#call);
    _cameraOn = false;
    releaseCamera(#call);
    if (changed) notifyListeners();
  }

  @override
  Stream<VideoSize> showCamera(BigInt view) => _backend.showCamera(view);

  bool _screenOn = false;
  bool _screenShared = false;
  String? _screenError;
  StreamSubscription<ScreenEvent>? _screenSub;

  /// Counts screen shares started, so an old one's news is ignored.
  int _screens = 0;

  /// Our screen is shared in the call, or being picked.
  bool get screenOn => _screenOn;

  /// Something was picked and is being captured, to show among the tiles.
  bool get screenShared => _screenShared;

  /// Why the screen couldn't be shared.
  String? get screenError => _screenError;

  ScreenSound _screenSound = const ScreenSound.none();
  String? _screenSoundError;

  /// Whose sound goes with our screen.
  ScreenSound get screenSound => _screenSound;

  /// Why its sound couldn't go with it; the screen is shared all the same.
  String? get screenSoundError => _screenSoundError;

  /// Apps whose sound can go with the screen, as it's shared on Linux.
  Future<List<SoundApp>> soundApps() async {
    try {
      return await _backend.soundApps();
    } catch (e) {
      debugPrint('sound apps: $e');
      return const [];
    }
  }

  /// The screens and windows to pick from where Miscord asks which (X11
  /// and Windows); none where the desktop or the phone asks itself.
  Future<List<ShareSource>> shareSources() async {
    try {
      return await _backend.shareSources();
    } catch (e) {
      debugPrint('share sources: $e');
      return const [];
    }
  }

  /// A picture of [source] as it is now, for the picker.
  Future<Uint8List?> shareSourcePicture(ShareSource source) async {
    try {
      return await _backend.shareSourcePicture(source);
    } catch (e) {
      debugPrint('share source picture: $e');
      return null;
    }
  }

  /// Shares our screen in the call or stops, as Discord's Share Your
  /// Screen, with [sound]: [source], from [shareSources], or on Wayland
  /// and Android, with none, what's picked there first; turned down, it's
  /// simply not shared.
  /// Shares the screen, or stops; at [goLive], kept for next time, or as
  /// last shared.
  Future<void> setScreen(
    bool on, {
    ScreenSound sound = const ScreenSound.none(),
    ShareSource? source,
    GoLive? goLive,
  }) async {
    if (on == _screenOn || (on && roomId == null)) return;
    if (!on) {
      _screenOff();
      await _unshare();
      return;
    }
    if (goLive != null && goLive != prefs.goLive) await setPrefs(prefs.copyWith(goLive: goLive));
    // No sharper than the server streams.
    final wanted = goLive ?? prefs.goLive;
    final (height, fps) = streamWithin(wanted.height, wanted.fps, serverLimits.value);
    _backend.setGoLive((height: height, fps: fps));
    _screenOn = true;
    _screenError = null;
    _screenSound = sound;
    _screenSoundError = null;
    final share = ++_screens;
    notifyListeners();
    _screenSub = _backend.captureScreen(source: source).listen((event) async {
      if (share != _screens) return;
      switch (event) {
        case ScreenEvent_Started():
          _screenShared = true;
          notifyListeners();
          // Shared once we're back in.
          if (_reconnecting) return;
          try {
            await _backend.setScreen(true);
            // Stopped while it was being shared.
            if (share != _screens) return await _unshare();
          } catch (e) {
            if (share != _screens) return;
            _screenError = _reason(e);
            _screenOff();
            return;
          }
          if (sound is! ScreenSound_None) await _sendSound(share, sound);
        case ScreenEvent_Ended():
          _screenOff();
          await _unshare();
        case ScreenEvent_Failed(:final reason):
          _screenError = reason;
          _screenOff();
      }
    });
  }

  Future<void> _sendSound(int share, ScreenSound sound) async {
    try {
      await _backend.setScreenSound(sound);
      if (share != _screens) await _unshare();
    } catch (e) {
      if (share != _screens) return;
      _screenSoundError = _reason(e);
      notifyListeners();
    }
  }

  Future<void> _unshare() async {
    try {
      await _backend.setScreen(false);
    } catch (e) {
      debugPrint('screen: $e');
    }
  }

  /// Stops capturing the screen; a call that ends takes it along.
  void _screenOff() {
    final changed = _screenOn;
    _screens++;
    _screenOn = false;
    _screenShared = false;
    _screenSub?.cancel();
    _screenSub = null;
    if (changed) {
      _backend.stopCapturingScreen();
      notifyListeners();
    }
  }

  Stream<VideoSize> showScreen(BigInt view) => _backend.showScreen(view);

  /// Whether [userId]'s microphone is off, as far as our call knows.
  bool micOff(String userId) {
    final state = _state;
    if (state == null || state.phase != CallPhase.connected) return false;
    if (userId == ownId) return _muted || _deafened || inAudience;
    final theirs = state.participants.where((p) => p.userId == userId);
    return theirs.isNotEmpty && theirs.every((p) => p.muted);
  }

  @override
  void dispose() {
    if (_awake) unawaited(keepScreenAwake(false));
    _speaking.dispose();
    AppWindow.beforeQuit.remove(_leaveOnQuit);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _ringsSub?.cancel();
    if (_ringing) {
      _ringing = false;
      platform != null ? platform!.ring(false) : _backend.setRinging(false);
    }
    shortcut?.dispose();
    anyAppKey?.dispose();
    _callsSub?.cancel();
    _statusesSub?.cancel();
    _ownSoundsSub?.cancel();
    _speakersSub?.cancel();
    _screenSub?.cancel();
    _lifecycle?.dispose();
    if (_listening.isNotEmpty) unawaited(_backend.listenTo(const []).catchError((Object _) {}));
    _stateSub?.cancel();
    _beat?.cancel();
    if (roomId != null) {
      // Signed out: not to be joined again.
      _forget();
      unawaited(_backend.leave());
      platform?.ended();
    }
    callInProgress.value = false;
    super.dispose();
  }

  void _tellInProgress() => callInProgress.value = roomId != null;

  /// The screen stays on while there's video in the call, ours or anyone's:
  /// a video call outlasts a phone's screen timeout, and a desktop's.
  bool get keepsScreenOn => roomId != null && (cameraOn || screenOn || videos.isNotEmpty);
  bool _awake = false;

  void _keepAwake() {
    final want = keepsScreenOn;
    if (want == _awake) return;
    _awake = want;
    unawaited(keepScreenAwake(want));
  }

  /// Keeps the screen from going off, or lets it again.
  @visibleForTesting
  static Future<void> Function(bool on) keepScreenAwake = (on) async {
    try {
      await WakelockPlus.toggle(enable: on);
    } catch (e) {
      debugPrint('keep the screen on: $e');
    }
  };
}

/// Hands [Voice] down the tree.
class VoiceScope extends InheritedNotifier<Voice> {
  const VoiceScope({super.key, required Voice voice, required super.child}) : super(notifier: voice);

  /// The voice controller, rebuilding the caller as it changes; null outside one.
  static Voice? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<VoiceScope>()?.notifier;

  /// Without rebuilding the caller.
  static Voice? read(BuildContext context) => context.getInheritedWidgetOfExactType<VoiceScope>()?.notifier;
}
