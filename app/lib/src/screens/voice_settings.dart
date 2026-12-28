import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../rust/api/calls.dart';
import '../widgets/fit_segments.dart';
import '../rust/api/camera.dart' show CameraDevice;
import '../widgets/camera_background_picker.dart';
import '../theme.dart';
import '../widgets/close_settings.dart';
import '../soundboard.dart';
import '../voice.dart';
import '../widgets/call_video.dart';
import '../errors.dart';
import '../l10n.dart';
import '../sailfish.dart' show isSailfish;

/// Listening to the microphone for the meter; a fake in tests.
abstract interface class MicListener {
  Stream<MicLevel> get levels;
  void update(VoiceSettings settings);
  void stop();
}

class _RustMicListener implements MicListener {
  _RustMicListener(VoiceSettings settings, {required bool loopback})
    : _test = MicTest.start(settings: settings, loopback: loopback);

  final MicTest _test;

  @override
  late final Stream<MicLevel> levels = _test.levels().asBroadcastStream();

  @override
  void update(VoiceSettings settings) => _test.setSettings(settings: settings);

  @override
  void stop() => _test.stop();
}

MicListener _listen(VoiceSettings settings, {required bool loopback}) => _RustMicListener(settings, loopback: loopback);

/// The quietest the meter and the threshold go, in dBFS.
const _floor = -80.0;

/// Settings → Voice & Video: devices, volumes, a mic test with a meter,
/// when the microphone counts as speaking, and the filters.
class VoiceSettingsScreen extends StatefulWidget {
  const VoiceSettingsScreen({
    super.key,
    required this.voice,
    this.devices = audioDevices,
    this.listen = _listen,
    this.supported,
    this.textures = const VideoTextures(),
  });

  final Voice voice;

  /// For tests: the devices there are, the microphone, and whether this
  /// device has voice at all.
  final Future<AudioDevices> Function() devices;
  final MicListener Function(VoiceSettings settings, {required bool loopback}) listen;
  final bool? supported;
  final VideoTextures textures;

  @override
  State<VoiceSettingsScreen> createState() => _VoiceSettingsScreenState();
}

class _VoiceSettingsScreenState extends State<VoiceSettingsScreen> {
  AudioDevices? _devices;
  String? _devicesError;

  /// The meter, always on while the page is open; [_loopback] plays it back.
  MicListener? _mic;
  StreamSubscription<MicLevel>? _levelSub;
  // Its own notifier: the meter moves twenty times a second, the page
  // around it shouldn't be built again each time.
  final _level = ValueNotifier(const MicLevel(dbfs: -100, speaking: false));
  bool _loopback = false;

  /// Android's microphone permission, refused.
  bool _micRefused = false;

  bool get _supported =>
      widget.supported ?? (Platform.isLinux || Platform.isAndroid || Platform.isIOS || Platform.isWindows);

  /// The phones route the sound themselves: nothing to pick.
  bool get _pickDevices => widget.supported ?? ((Platform.isLinux && !isSailfish) || Platform.isWindows);

  /// Turning other apps down, through PulseAudio / PipeWire: Linux alone so far.
  bool get _attenuates => widget.supported ?? Platform.isLinux;

  @override
  void initState() {
    super.initState();
    widget.voice.addListener(_changed);
    if (_supported) {
      if (_pickDevices) _loadDevices();
      unawaited(_askThenStartMic());
    }
  }

  Future<void> _askThenStartMic() async {
    final allowed = await widget.voice.askMicrophone();
    if (!mounted) return;
    if (allowed) {
      _startMic();
    } else {
      setState(() => _micRefused = true);
    }
  }

  void _changed() => setState(() {});

  Future<void> _loadDevices() async {
    try {
      final devices = await widget.devices();
      if (mounted) setState(() => _devices = devices);
    } catch (e) {
      if (mounted) setState(() => _devicesError = errorText(e));
    }
  }

  void _startMic() {
    _stopMic();
    try {
      final mic = widget.listen(widget.voice.prefs.settings, loopback: _loopback);
      _mic = mic;
      _levelSub = mic.levels.listen((level) {
        if (mounted) _level.value = level;
      }, onError: (Object e) => debugPrint('mic test: $e'));
    } catch (e) {
      debugPrint('mic test: $e');
    }
  }

  void _stopMic() {
    _levelSub?.cancel();
    _levelSub = null;
    _mic?.stop();
    _mic = null;
    _level.value = const MicLevel(dbfs: -100, speaking: false);
  }

  Future<void> _set(VoicePrefs prefs, {bool restartMic = false}) async {
    await widget.voice.setPrefs(prefs);
    if (restartMic) {
      _startMic();
    } else {
      _mic?.update(prefs.settings);
    }
  }

  @override
  void dispose() {
    widget.voice.removeListener(_changed);
    _stopMic();
    _level.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final prefs = widget.voice.prefs;
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(
        backgroundColor: c.sidebar,
        foregroundColor: c.text,
        title: Text(context.l.voiceVideo),
        actions: const [CloseSettingsButton()],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
            children: !_supported
                ? [Text(context.l.voiceOnThisDeviceIsStill, style: TextStyle(color: c.textMuted, height: 1.4))]
                : [
                    _heading(context, 'Devices', small: true),
                    if (!_pickDevices)
                      Text(context.l.yourPhonePicksTheMicrophoneAnd, style: TextStyle(color: c.textMuted, height: 1.4))
                    else if (_devicesError case final error?)
                      Text(context.l.couldntListDevices(errorText(error)), style: TextStyle(color: c.mention))
                    else
                      Wrap(
                        spacing: 16,
                        runSpacing: 16,
                        children: [
                          DevicePicker(
                            label: context.l.inputDevice,
                            devices: _devices?.inputs.map((d) => (id: d.id, name: d.name)).toList(),
                            systemDefault: _devices?.defaultInput,
                            value: prefs.inputDevice,
                            onChanged: (id) => _set(prefs.copyWith(inputDevice: () => id), restartMic: true),
                          ),
                          DevicePicker(
                            label: context.l.outputDevice,
                            devices: _devices?.outputs.map((d) => (id: d.id, name: d.name)).toList(),
                            systemDefault: _devices?.defaultOutput,
                            value: prefs.outputDevice,
                            onChanged: (id) => _set(prefs.copyWith(outputDevice: () => id), restartMic: true),
                          ),
                        ],
                      ),
                    const SizedBox(height: 20),
                    VolumeSlider(
                      label: context.l.inputVolume,
                      value: prefs.inputVolume,
                      onChanged: (v) => _set(prefs.copyWith(inputVolume: v)),
                    ),
                    VolumeSlider(
                      label: context.l.outputVolume,
                      value: prefs.outputVolume,
                      onChanged: (v) => _set(prefs.copyWith(outputVolume: v)),
                    ),
                    const SizedBox(height: 24),
                    _heading(context, context.l.micTest, small: true),
                    Text(
                      _micRefused
                          ? context.l.miscordIsntAllowedToUseThe
                          : _loopback
                          ? context.l.youreHearingYourselfAsOthersWill
                          : context.l.saySomethingTheBarLightsUp,
                      style: TextStyle(color: _micRefused ? c.mention : c.textMuted, height: 1.4),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        FilledButton.tonal(
                          // The theme's buttons fill the width; this sits beside the meter.
                          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                          onPressed: () {
                            setState(() => _loopback = !_loopback);
                            _startMic();
                          },
                          child: Text(_loopback ? context.l.stopHearingMyself : context.l.hearMyself),
                        ),
                        const SizedBox(width: 16),
                        Expanded(child: _Meter(_level)),
                      ],
                    ),
                    const SizedBox(height: 24),
                    _heading(context, context.l.inputMode, small: true),
                    FitSegments<bool>(
                      segments: [
                        (value: false, label: context.l.voiceActivity, icon: null),
                        (value: true, label: context.l.pushToTalk, icon: null),
                      ],
                      selected: prefs.pushToTalk,
                      onChanged: (ptt) => _set(prefs.copyWith(pushToTalk: ptt)),
                    ),
                    const SizedBox(height: 16),
                    if (prefs.pushToTalk)
                      _PushToTalkSettings(voice: widget.voice, phone: !_pickDevices)
                    else ...[
                      _heading(context, context.l.inputSensitivity, small: true),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(context.l.decideAutomatically, style: TextStyle(color: c.text)),
                        subtitle: Text(
                          context.l.voiceDetectionTellsYourSpeechFrom,
                          style: TextStyle(color: c.textMuted),
                        ),
                        value: prefs.autoSensitivity,
                        onChanged: (on) => _set(prefs.copyWith(autoSensitivity: on)),
                      ),
                      if (!prefs.autoSensitivity) ...[
                        Text(context.l.youreHeardWhenTheMeterPasses, style: TextStyle(color: c.textMuted, height: 1.4)),
                        const SizedBox(height: 12),
                        _Meter(_level, threshold: prefs.threshold),
                        // Lined up with the meter, so the line follows the thumb.
                        Slider(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          value: prefs.threshold.clamp(_floor, 0),
                          min: _floor,
                          max: 0,
                          divisions: 80,
                          label: context.l.db(prefs.threshold.round()),
                          semanticFormatterCallback: (v) => '${v.round()} decibels',
                          onChanged: (v) => _set(prefs.copyWith(threshold: v)),
                        ),
                      ],
                    ],
                    const SizedBox(height: 24),
                    _heading(context, context.l.voiceProcessing, small: true),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.l.musicMode, style: TextStyle(color: c.text)),
                      subtitle: Text(context.l.musicModeHint, style: TextStyle(color: c.textMuted)),
                      value: prefs.musicMode,
                      onChanged: (on) => _set(prefs.copyWith(musicMode: on)),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.l.noiseSuppression, style: TextStyle(color: c.text)),
                      subtitle: Text(
                        context.l.takesOutFansKeyboardsAndBackground,
                        style: TextStyle(color: c.textMuted),
                      ),
                      value: prefs.noiseSuppression,
                      onChanged: prefs.musicMode ? null : (on) => _set(prefs.copyWith(noiseSuppression: on)),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.l.reduceRumbleAndPops, style: TextStyle(color: c.text)),
                      subtitle: Text(context.l.filtersOutTheLowThumpsOf, style: TextStyle(color: c.textMuted)),
                      value: prefs.highPass,
                      onChanged: prefs.musicMode ? null : (on) => _set(prefs.copyWith(highPass: on)),
                    ),
                    // Phones cancel echo themselves, in the voice call they record as.
                    if (!Platform.isAndroid)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(context.l.echoCancellation, style: TextStyle(color: c.text)),
                        subtitle: Text(
                          context.l.keepsTheOthersFromHearingThemselves,
                          style: TextStyle(color: c.textMuted),
                        ),
                        value: prefs.echoCancellation,
                        onChanged: prefs.musicMode ? null : (on) => _set(prefs.copyWith(echoCancellation: on)),
                      ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.l.automaticGainControl, style: TextStyle(color: c.text)),
                      subtitle: Text(context.l.evensOutYourVolumeWhenYoure, style: TextStyle(color: c.textMuted)),
                      value: prefs.autoGain,
                      onChanged: prefs.musicMode ? null : (on) => _set(prefs.copyWith(autoGain: on)),
                    ),
                    // PulseAudio and PipeWire let other apps be turned down; phones duck for calls themselves.
                    if (_attenuates) ...[
                      const SizedBox(height: 24),
                      _heading(context, 'Attenuation', small: true),
                      Text(context.l.turnsOtherAppsDownWhileThe, style: TextStyle(color: c.textMuted, height: 1.4)),
                      const SizedBox(height: 8),
                      VolumeSlider(
                        label: context.l.turnDownBy,
                        value: prefs.attenuation,
                        max: 1,
                        onChanged: (v) => _set(prefs.copyWith(attenuation: v)),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(context.l.whenOthersSpeak, style: TextStyle(color: c.text)),
                        value: prefs.attenuateOthers,
                        onChanged: prefs.attenuation > 0 ? (on) => _set(prefs.copyWith(attenuateOthers: on)) : null,
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(context.l.whenISpeak, style: TextStyle(color: c.text)),
                        value: prefs.attenuateMe,
                        onChanged: prefs.attenuation > 0 ? (on) => _set(prefs.copyWith(attenuateMe: on)) : null,
                      ),
                    ],
                    const SizedBox(height: 24),
                    _heading(context, 'Video', small: true),
                    _VideoSettings(voice: widget.voice, textures: widget.textures),
                    const SizedBox(height: 24),
                    _heading(context, context.l.joining, small: true),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.l.joinWhenIOpenAVoiceChannel, style: TextStyle(color: c.text)),
                      subtitle: Text(context.l.otherwiseItsJoinButtonDoes, style: TextStyle(color: c.textMuted)),
                      value: prefs.joinOnOpen,
                      onChanged: (on) => _set(prefs.copyWith(joinOnOpen: on)),
                    ),
                    const SizedBox(height: 24),
                    _heading(context, 'Sounds', small: true),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.l.callSounds, style: TextStyle(color: c.text)),
                      subtitle: Text(context.l.aChimeWhenSomeoneJoinsOr, style: TextStyle(color: c.textMuted)),
                      value: prefs.sounds,
                      onChanged: (on) => _set(prefs.copyWith(sounds: on)),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.l.hearSoundboards, style: TextStyle(color: c.text)),
                      subtitle: Text(context.l.hearSoundboardsHint, style: TextStyle(color: c.textMuted)),
                      value: prefs.soundboards,
                      onChanged: (on) => _set(prefs.copyWith(soundboards: on)),
                    ),
                    SwitchListTile(
                      key: const ValueKey('clips'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.l.keepClips, style: TextStyle(color: c.text)),
                      subtitle: Text(context.l.keepClipsHint, style: TextStyle(color: c.textMuted)),
                      value: prefs.clips,
                      onChanged: (on) => _set(prefs.copyWith(clips: on)),
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.l.entranceSound, style: TextStyle(color: c.text)),
                      subtitle: Text(context.l.entranceSoundHint, style: TextStyle(color: c.textMuted)),
                      trailing: DropdownButton<String>(
                        value: widget.voice.entrance?.id ?? '',
                        onChanged: (id) {
                          final clips = [...widget.voice.ownClips, ...soundClips];
                          unawaited(
                            widget.voice
                                .setEntrance(clips.where((clip) => clip.id == id).firstOrNull)
                                .catchError((Object e) => debugPrint('entrance sound: $e')),
                          );
                        },
                        items: [
                          DropdownMenuItem(value: '', child: Text(context.l.none)),
                          for (final clip in [...widget.voice.ownClips, ...soundClips])
                            DropdownMenuItem(value: clip.id, child: Text('${clip.emoji} ${clip.name}')),
                        ],
                      ),
                    ),
                  ],
          ),
        ),
      ),
    );
  }
}

Widget _heading(BuildContext context, String text, {bool small = false}) => Padding(
  padding: const EdgeInsets.only(bottom: 8),
  child: Text(
    small ? text.toUpperCase() : text,
    style: small
        ? TextStyle(color: context.colors.textFaint, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4)
        : TextStyle(color: context.colors.text, fontSize: 20, fontWeight: FontWeight.w700),
  ),
);

/// Push-to-talk's keys: the desktop's shortcut, which works anywhere, and
/// one for while Miscord is focused; on a phone, the call bar's button.
class _PushToTalkSettings extends StatefulWidget {
  const _PushToTalkSettings({required this.voice, required this.phone});

  final Voice voice;
  final bool phone;

  @override
  State<_PushToTalkSettings> createState() => _PushToTalkSettingsState();
}

class _PushToTalkSettingsState extends State<_PushToTalkSettings> {
  /// Waiting for the key to use.
  bool _recording = false;
  final _focus = FocusNode(debugLabel: 'push-to-talk key');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _record() {
    setState(() => _recording = true);
    _focus.requestFocus();
  }

  KeyEventResult _picked(FocusNode _, KeyEvent event) {
    if (!_recording || event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    setState(() => _recording = false);
    _focus.unfocus();
    if (key != LogicalKeyboardKey.escape) {
      final voice = widget.voice;
      unawaited(voice.setPrefs(voice.prefs.copyWith(talkKey: () => key.keyId)));
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final voice = widget.voice;
    if (widget.phone) {
      return Text(context.l.holdTalkInTheCallBar, style: TextStyle(color: c.textMuted, height: 1.4));
    }
    final key = switch (voice.prefs.talkKey) {
      final id? => LogicalKeyboardKey.findKeyByKeyId(id),
      null => null,
    };
    final keyName = key == null ? null : (key.keyLabel.trim().isEmpty ? key.debugName : key.keyLabel);
    Widget row(String title, String subtitle, List<Widget> actions) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(color: c.text, fontSize: 16)),
                const SizedBox(height: 2),
                Text(subtitle, style: TextStyle(color: c.textMuted)),
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (voice.shortcut case final shortcut?)
          ListenableBuilder(
            listenable: shortcut,
            builder: (context, _) => row(
              context.l.shortcutAnywhere,
              shortcut.trigger ?? shortcut.error ?? context.l.notSetYourDesktopAsksFor,
              [
                if (shortcut.configurable)
                  TextButton(
                    onPressed: shortcut.configure,
                    child: Text(shortcut.trigger == null ? context.l.setLabel : context.l.change2),
                  ),
              ],
            ),
          ),
        Focus(
          focusNode: _focus,
          onKeyEvent: _picked,
          onFocusChange: (focused) {
            if (!focused && _recording) setState(() => _recording = false);
          },
          child: row(
            voice.anyAppKey != null ? context.l.keyInAnyApp : context.l.keyWhileMiscordIsFocused,
            _recording ? context.l.pressAKeyEscToCancel : keyName ?? context.l.none,
            [
              if (keyName != null && !_recording)
                IconButton(
                  tooltip: context.l.clear,
                  onPressed: () => voice.setPrefs(voice.prefs.copyWith(talkKey: () => null)),
                  icon: Icon(Icons.close_rounded, size: 18, color: c.textMuted),
                ),
              TextButton(
                onPressed: _recording ? null : _record,
                child: Text(keyName == null ? context.l.setLabel : context.l.change2),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The camera to film with, and seeing what it films, as Discord's Test
/// Video.
class _VideoSettings extends StatefulWidget {
  const _VideoSettings({required this.voice, required this.textures});

  final Voice voice;
  final VideoTextures textures;

  @override
  State<_VideoSettings> createState() => _VideoSettingsState();
}

class _VideoSettingsState extends State<_VideoSettings> {
  List<CameraDevice>? _cameras;
  String? _camerasError;

  /// Seeing ourselves.
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final cameras = await widget.voice.cameras();
      if (mounted) setState(() => _cameras = cameras);
    } catch (e) {
      if (mounted) setState(() => _camerasError = errorText(e));
    }
  }

  Future<void> _test(bool on) async {
    setState(() => _testing = on);
    if (!on) {
      widget.voice.releaseCamera(this);
      return;
    }
    final filming = await widget.voice.useCamera(this);
    if (!filming && mounted) setState(() => _testing = false);
  }

  @override
  void dispose() {
    if (_testing) widget.voice.releaseCamera(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final voice = widget.voice;
    final cameras = _cameras;
    final error = voice.cameraError;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_camerasError case final error?)
          Text(context.l.couldntListCameras(errorText(error)), style: TextStyle(color: c.mention))
        else if (cameras != null && cameras.isEmpty)
          Text(context.l.theresNoCameraToUse, style: TextStyle(color: c.textMuted, height: 1.4))
        else
          DevicePicker(
            label: context.l.camera,
            devices: cameras?.map((d) => (id: d.id, name: d.name)).toList(),
            systemDefault: cameras?.firstOrNull?.id,
            value: voice.prefs.camera,
            onChanged: (id) => voice.setPrefs(voice.prefs.copyWith(camera: () => id)),
          ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: ShapeDecoration(color: c.sidebar, shape: context.shapes.surface()),
              child: _testing
                  ? CallVideoView.own(voice: voice, textures: widget.textures)
                  : Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          error != null
                              ? context.l.couldntUseTheCamera(errorText(error))
                              : context.l.seeHowYouLookBeforeYou,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: error != null ? c.mention : c.textMuted, height: 1.4),
                        ),
                      ),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.tonal(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: cameras == null || cameras.isEmpty ? null : () => _test(!_testing),
          child: Text(_testing ? context.l.stopVideoTest : context.l.testVideo),
        ),
        const SizedBox(height: 20),
        CameraBackgroundPicker(voice: voice),
      ],
    );
  }
}

/// A device to pick from a list, or the system's default.
class DevicePicker extends StatelessWidget {
  const DevicePicker({
    super.key,
    this.width = 312,
    required this.label,
    required this.devices,
    required this.systemDefault,
    required this.value,
    required this.onChanged,
  });

  /// Null fills the width it's given.
  final double? width;
  final String label;
  final List<({String id, String name})>? devices;
  final String? systemDefault;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final list = devices ?? const [];
    final defaultName = list.where((d) => d.id == systemDefault).firstOrNull?.name;
    // A device that's gone (unplugged) is still the choice, shown as such.
    final known = value == null || list.any((d) => d.id == value);
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(color: c.textMuted, fontSize: 13, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          DropdownButton<String?>(
            isExpanded: true,
            value: value,
            onChanged: devices == null ? null : onChanged,
            items: [
              DropdownMenuItem(
                value: null,
                child: Text(
                  defaultName == null ? context.l.defaultLabel : 'Default ($defaultName)',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              for (final d in list)
                DropdownMenuItem(
                  value: d.id,
                  child: Text(d.name, overflow: TextOverflow.ellipsis),
                ),
              if (!known)
                DropdownMenuItem(
                  value: value,
                  child: Text(context.l.notConnected, overflow: TextOverflow.ellipsis),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A volume from silent to [max] (200%), labelled, with its percentage.
class VolumeSlider extends StatelessWidget {
  const VolumeSlider({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.max = 2,
    this.labelWidth = 120,
  });

  final double labelWidth;

  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final double max;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      children: [
        SizedBox(
          width: labelWidth,
          child: Text(label, style: TextStyle(color: c.text)),
        ),
        Expanded(
          child: Slider(
            value: value.clamp(0, max),
            max: max,
            divisions: (max * 20).round(),
            label: '${(value * 100).round()}%',
            semanticFormatterCallback: (v) => '${(v * 100).round()}%',
            onChanged: onChanged,
          ),
        ),
        SizedBox(
          width: 48,
          child: Text(
            '${(value * 100).round()}%',
            textAlign: TextAlign.end,
            style: TextStyle(color: c.textMuted),
          ),
        ),
      ],
    );
  }
}

/// [MicMeter] following [level].
class _Meter extends StatelessWidget {
  const _Meter(this.level, {this.threshold});

  final ValueListenable<MicLevel> level;
  final double? threshold;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: level,
    builder: (context, level, _) => MicMeter(level: level, threshold: threshold),
  );
}

/// The microphone's level as a bar, green while it would be heard, with
/// the sensitivity threshold drawn on it when there is one.
class MicMeter extends StatelessWidget {
  const MicMeter({super.key, required this.level, this.threshold});

  final MicLevel level;
  final double? threshold;

  static double _at(double dbfs) => ((dbfs - _floor) / -_floor).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: level.speaking ? context.l.microphoneSpeaking : context.l.microphoneQuiet,
      child: SizedBox(
        height: 12,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return Stack(
              children: [
                Container(
                  decoration: ShapeDecoration(color: c.hover, shape: context.shapes.control(6)),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 60),
                  width: width * _at(level.dbfs),
                  decoration: ShapeDecoration(
                    color: level.speaking ? c.online : c.textFaint,
                    shape: context.shapes.control(6),
                  ),
                ),
                if (threshold case final t?)
                  Positioned(
                    left: (width * _at(t) - 1).clamp(0, width - 2),
                    top: 0,
                    bottom: 0,
                    child: Container(width: 2, color: c.text),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
