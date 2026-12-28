import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../profiles.dart';
import '../rust/api/calls.dart';
import '../rust/api/camera.dart';
import '../screens/voice_settings.dart';
import '../soundboard.dart';
import '../theme.dart';
import '../voice.dart';
import 'avatar.dart';
import 'channel_list.dart' show menuItem;
import 'notify_menu.dart' show showContextMenu;
import 'pressable.dart';
import '../errors.dart';
import 'window_root.dart';
import '../l10n.dart';
import '../sailfish.dart' show isSailfish;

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
  bool get _pickDevices => widget.pickDevices ?? ((Platform.isLinux && !isSailfish) || Platform.isWindows);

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
                children: [for (final clip in soundClips) _SoundTile(voice: voice, clip: clip, ready: ready)],
              ),
              const SizedBox(height: 16),
              Text(
                context.l.yourSounds,
                style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final clip in voice.ownClips) _SoundTile(voice: voice, clip: clip, ready: ready),
                  SizedBox(
                    width: 88,
                    height: 72,
                    child: Material(
                      color: Colors.transparent,
                      shape: context.shapes.control(10).copyWith(side: BorderSide(color: c.border)),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => showDialog<void>(
                          context: context,
                          builder: (_) => AddSoundDialog(voice: voice),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.add_rounded, color: c.textMuted),
                            const SizedBox(height: 4),
                            Text(context.l.addASound, style: TextStyle(color: c.textMuted, fontSize: 12)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (voice.entrance case final entrance?) ...[
                const SizedBox(height: 8),
                Text(
                  context.l.entranceSoundIs('${entrance.emoji} ${entrance.name}'),
                  style: TextStyle(color: c.textFaint, fontSize: 12),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// A clip on the soundboard: played at a tap; its menu makes it the
/// entrance sound, or takes one of our own away.
class _SoundTile extends StatelessWidget {
  const _SoundTile({required this.voice, required this.clip, required this.ready});

  final Voice voice;
  final SoundClip clip;
  final bool ready;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final entrance = voice.entrance?.id == clip.id;
    return SizedBox(
      width: 88,
      height: 72,
      child: Pressable(
        label: clip.name,
        shape: context.shapes.control(10),
        onTap: ready ? () => voice.playClip(clip) : null,
        onMenu: (at) => showContextMenu(context, at, [
          menuItem(
            context,
            entrance ? context.l.noEntranceSound : context.l.makeItMyEntranceSound,
            Icons.login_rounded,
            () => _tell(context, voice.setEntrance(entrance ? null : clip)),
          ),
          if (clip.own)
            menuItem(
              context,
              context.l.deleteSound,
              Icons.delete_outline_rounded,
              () => _tell(context, voice.removeOwnSound(clip)),
              danger: true,
            ),
        ]),
        child: Material(
          color: c.panel,
          shape: context.shapes.control(10),
          child: Opacity(
            opacity: ready ? 1 : 0.45,
            child: Stack(
              children: [
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(clip.emoji, style: const TextStyle(fontSize: 24)),
                      const SizedBox(height: 4),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          clip.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.text, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
                if (entrance)
                  Positioned(
                    right: 4,
                    top: 4,
                    child: Tooltip(
                      message: context.l.entranceSound,
                      child: Icon(Icons.login_rounded, size: 14, color: c.accent),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Says so when changing our sounds fails.
void _tell(BuildContext context, Future<void> doing) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final failed = context.l.couldntChangeYourSounds;
  doing.catchError((Object e) {
    messenger?.showSnackBar(SnackBar(content: Text('$failed: ${errorText(e)}')));
  });
}

/// Makes a sound of our own from a sound file: picked, named, with an
/// emoji, cut to five seconds.
class AddSoundDialog extends StatefulWidget {
  const AddSoundDialog({super.key, required this.voice, this.pick});

  final Voice voice;

  /// Picks the file; the system's file picker unless a test says otherwise.
  final Future<XFile?> Function()? pick;

  @override
  State<AddSoundDialog> createState() => _AddSoundDialogState();
}

class _AddSoundDialogState extends State<AddSoundDialog> {
  final _name = TextEditingController();
  final _emoji = TextEditingController();
  XFile? _file;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _emoji.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final file =
        await (widget.pick?.call() ??
            openFile(
              acceptedTypeGroups: [
                XTypeGroup(
                  label: context.l.sounds,
                  extensions: const ['mp3', 'ogg', 'oga', 'flac', 'wav', 'm4a', 'aac'],
                  mimeTypes: const ['audio/*'],
                ),
              ],
            ));
    if (file == null || !mounted) return;
    setState(() {
      _file = file;
      _error = null;
      if (_name.text.trim().isEmpty) {
        final base = file.name.contains('.') ? file.name.substring(0, file.name.lastIndexOf('.')) : file.name;
        _name.text = base.replaceAll(RegExp(r'[_-]+'), ' ').trim();
      }
    });
  }

  Future<void> _save() async {
    final file = _file;
    if (file == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.voice.addOwnSound(_name.text, _emoji.text, await file.readAsBytes(), file.name);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ready = _file != null && _name.text.trim().isNotEmpty && !_saving;
    return AlertDialog(
      backgroundColor: c.sidebar,
      title: Text(context.l.addASound),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OutlinedButton.icon(
              onPressed: _saving ? null : _pick,
              icon: const Icon(Icons.audio_file_rounded),
              label: Text(_file?.name ?? context.l.pickASoundFile, overflow: TextOverflow.ellipsis),
            ),
            const SizedBox(height: 4),
            Text(context.l.pickASoundFileHint, style: TextStyle(color: c.textMuted, fontSize: 12)),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 72,
                  child: TextField(
                    controller: _emoji,
                    maxLength: 8,
                    textAlign: TextAlign.center,
                    decoration: InputDecoration(labelText: context.l.emoji, hintText: '🔊', counterText: ''),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _name,
                    maxLength: 32,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(labelText: context.l.name),
                  ),
                ),
              ],
            ),
            if (_error case final error?) Text(error, style: TextStyle(color: c.mention, fontSize: 13)),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: Text(context.l.cancel)),
        FilledButton(
          onPressed: ready ? _save : null,
          child: _saving
              ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(context.l.save),
        ),
      ],
    );
  }
}
