import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../profiles.dart';
import '../rust/api/calls.dart';
import '../rust/api/camera.dart';
import '../screens/voice_settings.dart';
import '../soundboard.dart';
import '../theme.dart';
import '../voice.dart';
import 'avatar.dart';
import 'window_root.dart';
import '../l10n.dart';

/// The call's settings at hand: a panel above the controls on desktop, a
/// sheet from the bottom on a phone.
Future<void> showCallSettings(BuildContext context, Voice voice) {
  // The route sits above HomeScreen, outside its profiles.
  final profiles = ProfileScope.maybeOf(context);
  Widget panel(BuildContext route, {ScrollController? scroll}) {
    final child = CallSettingsPanel(
      voice: voice,
      scroll: scroll,
      onMore: () {
        Navigator.pop(route);
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => VoiceSettingsScreen(voice: voice)));
      },
    );
    return profiles == null ? child : ProfileScope(store: profiles, child: child);
  }

  if (MediaQuery.sizeOf(context).width < 600) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.elevated,
      shape: context.shapes.corners(const BorderRadius.vertical(top: Radius.circular(16))),
      builder: (route) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.92,
        builder: (sheet, scroll) => SafeArea(child: panel(route, scroll: scroll)),
      ),
    );
  }
  return showDialog<void>(
    // In the window the call is in, when it's popped out.
    context: windowNavigator(context).context,
    useRootNavigator: false,
    barrierColor: Colors.transparent,
    builder: (route) => Dialog(
      alignment: Alignment.bottomCenter,
      insetPadding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      backgroundColor: context.colors.elevated,
      shape: context.shapes.surface(12).copyWith(side: BorderSide(color: context.colors.border)),
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 400, maxHeight: 560), child: panel(route)),
    ),
  );
}

/// Devices and their volumes, the microphone's filters, and everyone's
/// volume, for while in a call. Settings → Voice & Video keeps the rest.
class CallSettingsPanel extends StatefulWidget {
  const CallSettingsPanel({
    super.key,
    required this.voice,
    this.onMore,
    this.devices = audioDevices,
    this.pickDevices,
    this.scroll,
  });

  final Voice voice;

  /// Opens the full voice settings.
  final VoidCallback? onMore;

  /// For tests: the devices there are, and whether there's any choosing.
  final Future<AudioDevices> Function() devices;
  final bool? pickDevices;

  /// The sheet's scrolling, on a phone.
  final ScrollController? scroll;

  @override
  State<CallSettingsPanel> createState() => _CallSettingsPanelState();
}

class _CallSettingsPanelState extends State<CallSettingsPanel> {
  AudioDevices? _devices;
  List<CameraDevice>? _cameras;

  /// Android routes the sound itself: nothing to pick.
  bool get _pickDevices => widget.pickDevices ?? (Platform.isLinux || Platform.isWindows);

  @override
  void initState() {
    super.initState();
    if (_pickDevices) {
      Future.sync(widget.devices).then((d) {
        if (mounted) setState(() => _devices = d);
      }, onError: (Object e) => debugPrint('devices: $e'));
    }
    unawaited(
      Future.sync(widget.voice.cameras).then((list) {
        if (mounted) setState(() => _cameras = list);
      }, onError: (Object e) => debugPrint('cameras: $e')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final voice = widget.voice;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(0, 16, 0, 4),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(color: c.textFaint, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
      ),
    );
    Widget toggle(String title, String subtitle, bool value, ValueChanged<bool>? onChanged) => SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(title, style: TextStyle(color: c.text, fontSize: 14)),
      subtitle: Text(subtitle, style: TextStyle(color: c.textMuted, fontSize: 12)),
      value: value,
      onChanged: onChanged,
    );
    return ListenableBuilder(
      listenable: voice,
      builder: (context, _) {
        final prefs = voice.prefs;
        void set(VoicePrefs p) => unawaited(voice.setPrefs(p));
        final devices = _devices;
        final cameras = _cameras;
        final others = [
          for (final id in {for (final p in voice.state?.participants ?? const <CallParticipant>[]) p.userId})
            if (id != voice.ownId) id,
        ];
        final profiles = ProfileScope.maybeOf(context);
        return ListView(
          controller: widget.scroll,
          shrinkWrap: widget.scroll == null,
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                context.l.callSettings,
                style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 16),
              ),
            ),
            if (voice.state?.phase == CallPhase.connected)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(40)),
                  onPressed: () {
                    Navigator.pop(context);
                    showSoundboard(context, voice);
                  },
                  icon: const Icon(Icons.campaign_rounded, size: 18),
                  label: Text(context.l.soundboard),
                ),
              ),
            heading('Microphone'),
            if (_pickDevices)
              DevicePicker(
                width: null,
                label: context.l.inputDevice,
                devices: devices?.inputs.map((d) => (id: d.id, name: d.name)).toList(),
                systemDefault: devices?.defaultInput,
                value: prefs.inputDevice,
                onChanged: (id) => set(prefs.copyWith(inputDevice: () => id)),
              ),
            VolumeSlider(
              label: context.l.volume,
              labelWidth: 72,
              value: prefs.inputVolume,
              onChanged: (v) => set(prefs.copyWith(inputVolume: v)),
            ),
            heading(_pickDevices ? context.l.speakers : context.l.sound),
            if (_pickDevices)
              DevicePicker(
                width: null,
                label: context.l.outputDevice,
                devices: devices?.outputs.map((d) => (id: d.id, name: d.name)).toList(),
                systemDefault: devices?.defaultOutput,
                value: prefs.outputDevice,
                onChanged: (id) => set(prefs.copyWith(outputDevice: () => id)),
              ),
            VolumeSlider(
              label: context.l.volume,
              labelWidth: 72,
              value: prefs.outputVolume,
              onChanged: (v) => set(prefs.copyWith(outputVolume: v)),
            ),
            if (cameras != null && cameras.isNotEmpty) ...[
              heading('Camera'),
              DevicePicker(
                width: null,
                label: context.l.camera,
                devices: cameras.map((d) => (id: d.id, name: d.name)).toList(),
                systemDefault: cameras.first.id,
                value: prefs.camera,
                onChanged: (id) => set(prefs.copyWith(camera: () => id)),
              ),
            ],
            heading(context.l.voiceProcessing),
            toggle(
              context.l.musicMode,
              context.l.musicModeHint,
              prefs.musicMode,
              (on) => set(prefs.copyWith(musicMode: on)),
            ),
            toggle(
              context.l.noiseSuppression,
              context.l.takesOutFansKeyboardsAndHum,
              prefs.noiseSuppression,
              prefs.musicMode ? null : (on) => set(prefs.copyWith(noiseSuppression: on)),
            ),
            toggle(
              context.l.reduceRumbleAndPops,
              context.l.deskKnocksAndBreathingOnThe,
              prefs.highPass,
              prefs.musicMode ? null : (on) => set(prefs.copyWith(highPass: on)),
            ),
            // Phones cancel echo themselves.
            if (!Platform.isAndroid)
              toggle(
                context.l.echoCancellation,
                context.l.othersDontHearThemselvesThroughYour,
                prefs.echoCancellation,
                prefs.musicMode ? null : (on) => set(prefs.copyWith(echoCancellation: on)),
              ),
            toggle(
              context.l.automaticGain,
              context.l.evensOutAQuietOrLoud,
              prefs.autoGain,
              prefs.musicMode ? null : (on) => set(prefs.copyWith(autoGain: on)),
            ),
            if (others.isNotEmpty) ...[
              heading('People'),
              for (final id in others)
                _PersonRow(
                  voice: voice,
                  userId: id,
                  name: displayName(id, profiles?.of(id)?.displayName),
                  avatarUrl: profiles?.of(id)?.avatarUrl,
                ),
            ],
            if (widget.onMore case final more?) ...[
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: more,
                  icon: const Icon(Icons.settings_rounded, size: 18),
                  label: Text(context.l.allVoiceVideoSettings),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Someone in the call: their volume for us alone, and muting them.
class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.voice, required this.userId, required this.name, this.avatarUrl});

  final Voice voice;
  final String userId;
  final String name;
  final String? avatarUrl;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final person = voice.person(userId);
    return Row(
      children: [
        Avatar(userId: userId, name: name, mxc: avatarUrl, size: 28),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: person.muted ? c.textFaint : c.text, fontWeight: FontWeight.w500),
                    ),
                  ),
                  Text(
                    person.muted ? context.l.muted : '${(person.volume * 100).round()}%',
                    style: TextStyle(color: c.textMuted, fontSize: 12),
                  ),
                ],
              ),
              Slider(
                padding: const EdgeInsets.symmetric(vertical: 8),
                value: person.volume.clamp(0, 2),
                max: 2,
                divisions: 40,
                label: '${(person.volume * 100).round()}%',
                semanticFormatterCallback: (v) => '$name ${(v * 100).round()}%',
                onChanged: person.muted ? null : (v) => voice.setPerson(userId, volume: v),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: person.muted ? context.l.unmute(name) : context.l.muteForYou(name),
          onPressed: () => voice.setPerson(userId, muted: !person.muted),
          icon: Icon(
            person.muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            color: person.muted ? c.mention : c.textMuted,
          ),
        ),
      ],
    );
  }
}

/// The soundboard: a clip to play to everyone in the call, from a panel
/// above the controls on desktop or a sheet on a phone.
Future<void> showSoundboard(BuildContext context, Voice voice) {
  if (MediaQuery.sizeOf(context).width < 600) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.colors.elevated,
      shape: context.shapes.corners(const BorderRadius.vertical(top: Radius.circular(16))),
      builder: (route) => SafeArea(child: Soundboard(voice: voice)),
    );
  }
  return showDialog<void>(
    // In the window the call is in, when it's popped out.
    context: windowNavigator(context).context,
    useRootNavigator: false,
    barrierColor: Colors.transparent,
    builder: (route) => Dialog(
      alignment: Alignment.bottomCenter,
      insetPadding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      backgroundColor: context.colors.elevated,
      shape: context.shapes.surface(12).copyWith(side: BorderSide(color: context.colors.border)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Soundboard(voice: voice),
      ),
    ),
  );
}

/// Miscord's clips as buttons, each played to everyone in the call at a
/// tap; while muted or deafened they wait, as the others wouldn't hear.
class Soundboard extends StatelessWidget {
  const Soundboard({super.key, required this.voice});

  final Voice voice;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListenableBuilder(
      listenable: voice,
      builder: (context, _) {
        final ready = voice.canPlayClips;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.l.soundboard,
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: ready ? voice.stopClips : null,
                    icon: const Icon(Icons.stop_rounded, size: 18),
                    label: Text(context.l.stop),
                  ),
                ],
              ),
              Text(
                ready
                    ? context.l.everyoneInTheCallHearsIt
                    : voice.deafened
                    ? context.l.undeafenToPlaySounds
                    : voice.muted
                    ? context.l.unmuteToPlaySoundsTheOthers
                    : context.l.joinACallToPlaySounds,
                style: TextStyle(color: c.textMuted, fontSize: 13),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final clip in soundClips)
                    SizedBox(
                      width: 88,
                      height: 72,
                      child: Material(
                        color: c.panel,
                        shape: context.shapes.control(10),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: ready ? () => voice.playClip(clip) : null,
                          child: Opacity(
                            opacity: ready ? 1 : 0.45,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(clip.emoji, style: const TextStyle(fontSize: 24)),
                                const SizedBox(height: 4),
                                Text(
                                  clip.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: c.text, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
