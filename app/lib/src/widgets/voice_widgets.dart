import 'call_video.dart';

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../profiles.dart';
import '../rust/api/calls.dart';
import '../rust/api/screen.dart' show ScreenSound, ShareSource, SoundApp;
import 'screen_picker.dart';
import '../limits.dart';
import '../theme.dart';
import 'pressable.dart';
import '../voice.dart';
import 'avatar.dart';
import 'call_settings.dart';
import 'notify_menu.dart' show showContextMenu;
import '../errors.dart';
import '../l10n.dart';

/// Height the [VoicePanel] adds to the user panel's card, divider
/// included, for lists to leave room for.
const voicePanelSpace = 57.0;

/// Who's in a voice channel's call, under it in the sidebar: speaking
/// ones ringed, in calls we're not in too, muted ones marked. Right-click
/// (long-press) someone for their volume.
class VoiceChannelMembers extends StatelessWidget {
  const VoiceChannelMembers({super.key, required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context) => WatchCall(
    roomId: roomId,
    child: _VoiceChannelMembers(roomId: roomId),
  );
}

/// Has [Voice] watch who's speaking in [roomId]'s call while this is on screen.
class WatchCall extends StatefulWidget {
  const WatchCall({super.key, required this.roomId, required this.child});

  final String roomId;
  final Widget child;

  @override
  State<WatchCall> createState() => _WatchCallState();
}

class _WatchCallState extends State<WatchCall> {
  Voice? _voice;
  String? _watching;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _watch(VoiceScope.read(context), widget.roomId);
  }

  @override
  void didUpdateWidget(WatchCall old) {
    super.didUpdateWidget(old);
    _watch(_voice, widget.roomId);
  }

  void _watch(Voice? voice, String? roomId) {
    if (voice == _voice && roomId == _watching) return;
    if (_watching != null) _voice?.unwatchCall(_watching!);
    _voice = voice;
    _watching = voice == null ? null : roomId;
    if (_watching != null) voice!.watchCall(_watching!);
  }

  @override
  void dispose() {
    _watch(null, null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _VoiceChannelMembers extends StatelessWidget {
  const _VoiceChannelMembers({required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context) {
    final voice = VoiceScope.maybeOf(context);
    final people = voice?.calls[roomId] ?? const [];
    if (voice == null || people.isEmpty) return const SizedBox.shrink();
    final ours = voice.roomId == roomId;
    final ownId = voice.ownId;
    final status = voice.statusOf(roomId);
    return Padding(
      padding: const EdgeInsets.only(left: 28, bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (status != null || ours)
            VoiceStatusLine(status: status, onEdit: ours ? () => editVoiceStatus(context, voice, roomId) : null),
          for (final userId in people)
            // Its own listener: someone speaking builds their ring again,
            // not the channel list.
            ListenableBuilder(
              listenable: voice.speakingChanged,
              builder: (context, _) => VoiceMemberRow(
                userId: userId,
                speaking: voice.speakingIn(roomId, userId),
                micOff: ours && voice.micOff(userId),
                deafened: userId == ownId && ours && voice.deafened,
                handRaised: ours && voice.handOf(userId) != null,
                mutedForUs: userId != ownId && voice.person(userId).muted,
                onMenu: userId == ownId ? null : (position) => showPersonVolume(context, voice, userId, position),
              ),
            ),
        ],
      ),
    );
  }
}

/// What a voice channel's for right now, over who's in it. In its call,
/// [onEdit] sets it, from the line itself, or one asking for it when
/// there's none.
class VoiceStatusLine extends StatelessWidget {
  const VoiceStatusLine({super.key, required this.status, this.onEdit});

  final String? status;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final status = this.status;
    final line = Padding(
      padding: const EdgeInsets.fromLTRB(8, 1, 8, 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              status ?? context.l.setAChannelStatus,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: status == null ? c.textFaint : c.textMuted, fontSize: 12),
            ),
          ),
          if (onEdit != null) ...[const SizedBox(width: 4), Icon(Icons.edit_rounded, size: 12, color: c.textFaint)],
        ],
      ),
    );
    if (onEdit == null) return Semantics(label: context.l.channelStatus, child: line);
    return Tooltip(
      message: context.l.setAChannelStatus,
      child: Pressable(onTap: onEdit, child: line),
    );
  }
}

/// Asks for a new status for [roomId], whose call we're in, and sets it.
Future<void> editVoiceStatus(BuildContext context, Voice voice, String roomId) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final failed = context.l.couldntSetTheStatus;
  final status = await showDialog<String>(
    context: context,
    builder: (_) => _VoiceStatusDialog(current: voice.statusOf(roomId) ?? ''),
  );
  if (status == null) return;
  try {
    await voice.setStatus(roomId, status);
  } catch (e) {
    messenger?.showSnackBar(SnackBar(content: Text('$failed: ${errorText(e)}')));
  }
}

/// Owns its text field's controller, which the closing animation still uses
/// after the dialog returns.
class _VoiceStatusDialog extends StatefulWidget {
  const _VoiceStatusDialog({required this.current});

  final String current;

  @override
  State<_VoiceStatusDialog> createState() => _VoiceStatusDialogState();
}

class _VoiceStatusDialogState extends State<_VoiceStatusDialog> {
  late final _status = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _status.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: context.colors.sidebar,
    title: Text(context.l.setAChannelStatus),
    content: SizedBox(
      width: 400,
      child: TextField(
        controller: _status,
        autofocus: true,
        maxLength: voiceStatusMaxChars,
        decoration: InputDecoration(hintText: context.l.channelStatusHint, helperText: context.l.channelStatusHelp),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
    ),
    actions: [
      if (widget.current.isNotEmpty)
        TextButton(onPressed: () => Navigator.pop(context, ''), child: Text(context.l.clearStatus)),
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
      FilledButton(onPressed: () => Navigator.pop(context, _status.text), child: Text(context.l.save)),
    ],
  );
}

/// The longest a voice channel's status may be, as the core keeps it.
const voiceStatusMaxChars = 500;

/// One person in a voice channel.
class VoiceMemberRow extends StatelessWidget {
  const VoiceMemberRow({
    super.key,
    required this.userId,
    this.speaking = false,
    this.micOff = false,
    this.deafened = false,
    this.mutedForUs = false,
    this.handRaised = false,
    this.onMenu,
  });

  final String userId;
  final bool speaking;
  final bool micOff;
  final bool deafened;

  /// We muted them for ourselves.
  final bool mutedForUs;

  /// Their hand's up, in the call we're in.
  final bool handRaised;
  final ValueChanged<Offset>? onMenu;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final card = ProfileScope.maybeOf(context)?.of(userId);
    final name = displayName(userId, card?.displayName);
    return Pressable(
      onTap: null,
      onMenu: onMenu,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Row(
          children: [
            Semantics(
              label: speaking ? 'speaking' : null,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                padding: const EdgeInsets.all(2),
                decoration: ShapeDecoration(
                  shape: context.shapes
                      .avatar(28)
                      .copyWith(side: BorderSide(color: speaking ? c.online : Colors.transparent, width: 2)),
                ),
                child: Avatar(userId: userId, name: name, mxc: card?.avatarUrl, size: 22),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: speaking ? c.text : c.textMuted, fontSize: 14, fontWeight: FontWeight.w500),
              ),
            ),
            if (handRaised) ...[
              Tooltip(
                message: context.l.handRaised,
                child: Icon(Icons.back_hand_rounded, size: 16, color: c.warning),
              ),
              const SizedBox(width: 4),
            ],
            if (mutedForUs)
              Tooltip(
                message: context.l.mutedForYou,
                child: Icon(Icons.volume_off_rounded, size: 16, color: c.mention),
              )
            else if (deafened)
              Tooltip(
                message: context.l.deafened,
                child: Icon(Icons.headset_off_rounded, size: 16, color: c.mention),
              )
            else if (micOff)
              Tooltip(
                message: context.l.muted,
                child: Icon(Icons.mic_off_rounded, size: 16, color: c.textFaint),
              ),
          ],
        ),
      ),
    );
  }
}

/// Someone's volume for us, 0–200%, and muting them, at [position]; with
/// their screen's sound's volume while they share one.
void showPersonVolume(BuildContext context, Voice voice, String userId, Offset position) =>
    showContextMenu(context, position, [PersonVolumeMenu(voice: voice, userId: userId)]);

/// Just the volume of [userId]'s screen's sound, as Discord's stream volume
/// on a stream: from their screen's tile.
void showStreamVolume(BuildContext context, Voice voice, String userId, Offset position) =>
    showContextMenu(context, position, [PersonVolumeMenu(voice: voice, userId: userId, streamOnly: true)]);

/// The volume sliders and mute, as a menu's contents.
class PersonVolumeMenu extends StatelessWidget {
  const PersonVolumeMenu({super.key, required this.voice, required this.userId, this.streamOnly = false});

  final Voice voice;
  final String userId;

  /// Only their screen's sound's volume.
  final bool streamOnly;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListenableBuilder(
      listenable: voice,
      builder: (context, _) {
        final person = voice.person(userId);
        final sharing = voice.videos.any((v) => v.screen && v.userId == userId);
        Widget slider(String title, double value, ValueChanged<double> onChanged) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    '${(value * 100).round()}%',
                    style: TextStyle(color: c.text, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            Slider(
              value: value,
              max: 2,
              divisions: 40,
              label: '${(value * 100).round()}%',
              semanticFormatterCallback: (v) => '$title ${(v * 100).round()}%',
              onChanged: onChanged,
            ),
          ],
        );
        Widget item(String label, VoidCallback onPressed, {Widget? trailing}) => MenuItemButton(
          closeOnActivate: false,
          onPressed: onPressed,
          trailingIcon: trailing,
          style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
          child: Text(
            label,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
          ),
        );
        final stream = slider(
          context.l.streamVolume,
          person.screenVolume,
          (v) => voice.setPerson(userId, screenVolume: v),
        );
        return SizedBox(
          width: 240,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!streamOnly) ...[
                slider(context.l.userVolume, person.volume, (v) => voice.setPerson(userId, volume: v)),
                item(
                  'Mute',
                  () => voice.setPerson(userId, muted: !person.muted),
                  trailing: Icon(
                    person.muted ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                    size: 18,
                    color: person.muted ? c.accent : c.textMuted,
                  ),
                ),
                item(
                  context.l.muteSoundboard,
                  () => voice.setPerson(userId, boardMuted: !person.boardMuted),
                  trailing: Icon(
                    person.boardMuted ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                    size: 18,
                    color: person.boardMuted ? c.accent : c.textMuted,
                  ),
                ),
                if (person.volume != 1) item(context.l.resetVolume, () => voice.setPerson(userId, volume: 1)),
              ],
              if (streamOnly || sharing) stream,
              if ((streamOnly || sharing) && person.screenVolume != 1)
                item(context.l.resetStreamVolume, () => voice.setPerson(userId, screenVolume: 1)),
            ],
          ),
        );
      },
    );
  }
}

/// Above the user panel while in a call: how the connection is, which
/// channel, and hanging up.
class VoicePanel extends StatelessWidget {
  const VoicePanel({
    super.key,
    required this.voice,
    required this.channelName,
    this.onOpen,
    this.framed = true,
    this.actions = const [],
  });

  final Voice voice;

  /// The call's channel and server, e.g. "General / My Server".
  final String channelName;

  /// Opens the call's channel.
  final VoidCallback? onOpen;

  /// In a card of its own; false inside the user panel's.
  final bool framed;

  /// Before hanging up, such as mute and deafen in the phone's call bar.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = voice.state;
    if (state == null) return const SizedBox.shrink();
    final (label, color) = switch (state.phase) {
      CallPhase.connecting => (context.l.connecting, c.warning),
      CallPhase.connected when state.message != null && state.audio => (context.l.connectedNoMicrophone, c.warning),
      CallPhase.connected when state.message != null => (context.l.connectedNoSound, c.warning),
      CallPhase.connected => (context.l.voiceConnected, c.online),
      CallPhase.reconnecting => (context.l.reconnecting, c.warning),
      CallPhase.failed => (context.l.couldntConnect, c.mention),
      CallPhase.ended => (state.message ?? context.l.disconnected, c.textMuted),
      CallPhase.moved => (context.l.callMovedToOtherDevice, c.textMuted),
    };
    final live = voice.roomId != null;
    return Container(
      height: 56,
      padding: const EdgeInsets.only(left: 12, right: 4),
      decoration: framed
          ? ShapeDecoration(
              color: c.panel,
              shape: context.shapes.surface(12).copyWith(side: BorderSide(color: c.border)),
              shadows: const [BoxShadow(color: Color(0x40000000), blurRadius: 16, offset: Offset(0, 4))],
            )
          : null,
      child: Row(
        children: [
          Expanded(
            child: Tooltip(
              message: state.message ?? '',
              child: InkWell(
                onTap: onOpen,
                customBorder: context.shapes.control(),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.graphic_eq_rounded, size: 16, color: color),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13.5),
                          ),
                        ),
                        if (state.encrypted) ...[
                          const SizedBox(width: 4),
                          Tooltip(
                            message: context.l.endToEndEncrypted,
                            child: Icon(Icons.lock_rounded, size: 12, color: c.textMuted),
                          ),
                        ],
                      ],
                    ),
                    Text(
                      channelName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (live && state.phase == CallPhase.connected) ...[
            CameraButton(voice: voice),
            ScreenButton(voice: voice),
            IconButton(
              tooltip: context.l.callSettings,
              visualDensity: VisualDensity.compact,
              onPressed: () => showCallSettings(context, voice),
              icon: Icon(Icons.tune_rounded, size: 20, color: c.textMuted),
            ),
          ],
          ...actions,
          if (live)
            IconButton(
              tooltip: context.l.disconnect,
              onPressed: voice.leave,
              icon: Icon(Icons.call_end_rounded, size: 20, color: c.mention),
            )
          else
            IconButton(
              tooltip: context.l.dismiss,
              onPressed: voice.dismiss,
              icon: Icon(Icons.close_rounded, size: 20, color: c.textMuted),
            ),
        ],
      ),
    );
  }
}

/// Turns our camera on in the call or off, as Discord's Video button;
/// says why when it couldn't.
class CameraButton extends StatelessWidget {
  const CameraButton({super.key, required this.voice});

  final Voice voice;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final on = voice.cameraOn;
    final error = voice.cameraError;
    return IconButton(
      tooltip: on
          ? context.l.turnOffCamera
          : error != null
          ? context.l.couldntUseTheCamera(errorText(error))
          : context.l.turnOnCamera,
      visualDensity: VisualDensity.compact,
      isSelected: on,
      onPressed: () => voice.setCamera(!on),
      icon: Icon(
        on ? Icons.videocam_rounded : Icons.videocam_off_rounded,
        size: 20,
        color: on
            ? c.online
            : error != null
            ? c.warning
            : c.textMuted,
      ),
    );
  }
}

/// Shares our screen in the call or stops, as Discord's Share Your Screen;
/// says why when it couldn't. Where an app's sound can go with it, as on
/// Linux, it first asks whose: none, everything's but ours, or one app's.
class ScreenButton extends StatefulWidget {
  const ScreenButton({super.key, required this.voice});

  final Voice voice;

  @override
  State<ScreenButton> createState() => _ScreenButtonState();
}

class _ScreenButtonState extends State<ScreenButton> {
  final _menu = MenuController();
  List<SoundApp> _apps = const [];
  GoLive _goLive = goLivePresets[1];

  Future<void> _pressed() async {
    final voice = widget.voice;
    if (voice.screenOn) return voice.setScreen(false);
    // On X11 and Windows we ask which screen or window; on Wayland and
    // Android the desktop or the phone does.
    final sources = Platform.isAndroid ? const <ShareSource>[] : await voice.shareSources();
    if (!mounted) return;
    if (sources.isNotEmpty) {
      final apps = Platform.isLinux ? await voice.soundApps() : null;
      if (!mounted) return;
      final pick = await pickScreen(
        context,
        sources: sources,
        picture: voice.shareSourcePicture,
        soundApps: apps,
        goLive: voice.prefs.goLive,
      );
      if (pick != null) await voice.setScreen(true, sound: pick.sound, source: pick.source, goLive: pick.goLive);
      return;
    }
    if (!(Platform.isLinux || Platform.isAndroid)) return voice.setScreen(true);
    if (_menu.isOpen) return _menu.close();
    // A phone shares all its sound or none.
    final apps = Platform.isAndroid ? const <SoundApp>[] : await voice.soundApps();
    if (!mounted) return;
    setState(() {
      _apps = apps;
      _goLive = allowedGoLive(voice.prefs.goLive, serverLimits.value);
    });
    _menu.open();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final voice = widget.voice;
    final on = voice.screenOn;
    final error = voice.screenError;
    final soundError = voice.screenSoundError;
    Widget item(IconData icon, String label, ScreenSound sound) => MenuItemButton(
      leadingIcon: Icon(icon, size: 18, color: c.textMuted),
      style: MenuItemButton.styleFrom(minimumSize: const Size(220, 36)),
      onPressed: () => voice.setScreen(true, sound: sound, goLive: _goLive),
      child: Text(
        label,
        style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
      ),
    );
    return MenuAnchor(
      controller: _menu,
      alignmentOffset: const Offset(0, 4),
      menuChildren: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
          child: Text(
            context.l.shareYourScreen,
            style: TextStyle(color: c.textMuted, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.4),
          ),
        ),
        // Picked first, as the share goes as soon as the sound is.
        SubmenuButton(
          leadingIcon: Icon(Icons.high_quality_rounded, size: 18, color: c.textMuted),
          menuChildren: [
            for (final preset in goLivePresets)
              MenuItemButton(
                closeOnActivate: false,
                // Sharper than the server streams: shown, as its limit.
                leadingIcon: Icon(
                  preset == _goLive ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded,
                  size: 18,
                  color: preset == _goLive ? c.accent : c.textMuted,
                ),
                onPressed: streamAllowed(preset.height, preset.fps, serverLimits.value)
                    ? () => setState(() => _goLive = preset)
                    : null,
                child: Text(
                  goLiveName(context, preset),
                  style: streamAllowed(preset.height, preset.fps, serverLimits.value) ? TextStyle(color: c.text) : null,
                ),
              ),
            if (goLiveLimitNote(context, serverLimits.value) case final note?)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
                child: Text(note, style: TextStyle(color: c.textMuted, fontSize: 12)),
              ),
          ],
          child: Text(
            context.l.goLiveQualityIs(goLiveName(context, _goLive)),
            style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
          ),
        ),
        const Divider(height: 8),
        item(Icons.volume_off_rounded, context.l.withoutSound, const ScreenSound.none()),
        item(
          Icons.volume_up_rounded,
          Platform.isAndroid ? context.l.withThePhonesSound : context.l.withAllSound,
          const ScreenSound.everything(),
        ),
        if (_apps.isNotEmpty) const Divider(height: 8),
        for (final app in _apps)
          item(Icons.music_note_rounded, context.l.shareWithApp(app.name), ScreenSound.app(name: app.name)),
      ],
      child: IconButton(
        tooltip: on
            ? soundError != null
                  ? context.l.stopSharingYourScreenItsSound(soundError)
                  : context.l.stopSharingYourScreen
            : error != null
            ? context.l.couldntShareYourScreen(errorText(error))
            : context.l.shareYourScreen2,
        visualDensity: VisualDensity.compact,
        isSelected: on,
        onPressed: _pressed,
        icon: Icon(
          on ? Icons.stop_screen_share_rounded : Icons.screen_share_rounded,
          size: 20,
          color: on
              ? soundError != null
                    ? c.warning
                    : c.online
              : error != null
              ? c.warning
              : c.textMuted,
        ),
      ),
    );
  }
}

/// Push-to-talk's button: heard while it's held.
class TalkButton extends StatelessWidget {
  const TalkButton({super.key, required this.voice});

  final Voice voice;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final held = voice.talking;
    return Semantics(
      button: true,
      label: context.l.holdToTalk,
      child: Listener(
        onPointerDown: (_) => voice.talk(true),
        onPointerUp: (_) => voice.talk(false),
        onPointerCancel: (_) => voice.talk(false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          margin: const EdgeInsets.symmetric(horizontal: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: ShapeDecoration(color: held ? c.online : c.hover, shape: const StadiumBorder()),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.mic_rounded, size: 18, color: held ? Colors.white : c.text),
              const SizedBox(width: 4),
              Text(
                context.l.talk,
                style: TextStyle(color: held ? Colors.white : c.text, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mute and deafen, for the user panel.
class VoiceButtons extends StatelessWidget {
  const VoiceButtons({super.key, required this.voice});

  final Voice voice;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget button({
      required bool on,
      required String tooltip,
      required IconData icon,
      required IconData off,
      required VoidCallback onPressed,
    }) => IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      isSelected: on,
      onPressed: onPressed,
      icon: Icon(on ? off : icon, size: 20, color: on ? c.mention : c.textMuted),
    );
    return ListenableBuilder(
      listenable: voice,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(
            on: voice.muted || voice.deafened,
            tooltip: voice.muted || voice.deafened ? context.l.unmute2 : context.l.mute,
            icon: Icons.mic_rounded,
            off: Icons.mic_off_rounded,
            onPressed: () => voice.setMuted(!(voice.muted || voice.deafened)),
          ),
          button(
            on: voice.deafened,
            tooltip: voice.deafened ? context.l.undeafen : context.l.deafen,
            icon: Icons.headset_rounded,
            off: Icons.headset_off_rounded,
            onPressed: () => voice.setDeafened(!voice.deafened),
          ),
        ],
      ),
    );
  }
}

/// Across the top of a conversation on a phone while in a call, where the
/// sidebar's voice panel is out of sight: how it's going, the channel
/// (tap to open it), mute, deafen and hanging up.
class CallBar extends StatelessWidget {
  const CallBar({super.key, required this.voice, required this.place, this.onOpen});

  final Voice voice;

  /// A call's channel and server, e.g. "General / My Server".
  final String Function(String roomId) place;

  /// Opens a call's channel.
  final ValueChanged<String>? onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListenableBuilder(
      listenable: voice,
      builder: (context, _) {
        final state = voice.state;
        if (state == null) return const SizedBox.shrink();
        return Material(
          color: c.panel,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            child: VoicePanel(
              voice: voice,
              channelName: place(state.roomId),
              onOpen: onOpen == null ? null : () => onOpen!(state.roomId),
              framed: false,
              actions: [
                if (voice.roomId != null && voice.prefs.pushToTalk) TalkButton(voice: voice),
                if (voice.roomId != null) VoiceButtons(voice: voice),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// At the top of a voice channel's chat: who's in its call, speaking ones
/// ringed, and joining, moving here or leaving.
class VoiceChannelCard extends StatelessWidget {
  const VoiceChannelCard({
    super.key,
    required this.roomId,
    required this.name,
    this.dm = false,
    this.canConnect = true,
  });

  final String roomId;

  /// We have a role with Connect; without, the card says so instead of offering to join.
  final bool canConnect;

  /// A DM's call: shown only while there is one, and called a call.
  final bool dm;

  /// The channel's name, for the phone's notification.
  final String name;

  /// Faces shown before "+N".
  static const _faces = 8;

  @override
  Widget build(BuildContext context) => WatchCall(
    roomId: roomId,
    child: Builder(builder: _build),
  );

  Widget _build(BuildContext context) {
    final voice = VoiceScope.maybeOf(context);
    if (voice == null) return const SizedBox.shrink();
    final c = context.colors;
    final people = voice.calls[roomId] ?? const <String>[];
    final ours = voice.roomId == roomId;
    final connecting = ours && voice.state?.phase != CallPhase.connected;
    final elsewhere = voice.roomId != null && !ours;
    // In it on the phone, or another computer: joining here moves it.
    final onOtherDevice = !ours && people.contains(voice.ownId);
    final profiles = ProfileScope.maybeOf(context);
    if (dm && people.isEmpty && !ours) return const SizedBox.shrink();
    final title = switch (people.length) {
      _ when connecting => 'Connecting…',
      _ when onOtherDevice => context.l.inCallOnAnotherDevice,
      _ when ours && dm => context.l.youreInTheCall,
      _ when ours => context.l.youreInVoice,
      _ when dm => context.l.inACall,
      0 => context.l.noOnesInVoice,
      1 => '1 person in voice',
      final n => '$n people in voice',
    };
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 10, 12, 2),
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: ShapeDecoration(
        color: c.panel,
        shape: context.shapes.surface(12).copyWith(side: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          Icon(Icons.graphic_eq_rounded, size: 20, color: ours ? c.online : c.textMuted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: TextStyle(color: ours ? c.online : c.text, fontWeight: FontWeight.w700),
                ),
                if (!canConnect && !ours) ...[
                  const SizedBox(height: 4),
                  Text(context.l.youNeedARoleWithThe, style: TextStyle(color: c.textMuted, fontSize: 13)),
                ],
                if (people.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final userId in people.take(_faces))
                        Tooltip(
                          message: displayName(userId, profiles?.of(userId)?.displayName),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 120),
                            padding: const EdgeInsets.all(2),
                            decoration: ShapeDecoration(
                              shape: context.shapes
                                  .avatar(32)
                                  .copyWith(
                                    side: BorderSide(
                                      color: voice.speakingIn(roomId, userId) ? c.online : Colors.transparent,
                                      width: 2,
                                    ),
                                  ),
                            ),
                            child: Avatar(
                              userId: userId,
                              name: displayName(userId, profiles?.of(userId)?.displayName),
                              mxc: profiles?.of(userId)?.avatarUrl,
                              size: 26,
                            ),
                          ),
                        ),
                      if (people.length > _faces)
                        Padding(
                          padding: const EdgeInsets.only(left: 4, top: 7),
                          child: Text('+${people.length - _faces}', style: TextStyle(color: c.textMuted)),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (ours)
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 40),
                foregroundColor: c.mention,
                side: BorderSide(color: c.mention),
              ),
              onPressed: voice.leave,
              child: Text(context.l.leave4),
            )
          else if (!canConnect)
            Tooltip(
              message: context.l.needsTheConnectPermission,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                onPressed: null,
                icon: const Icon(Icons.lock_rounded, size: 16),
                label: Text(context.l.joinVoice),
              ),
            )
          else ...[
            // In it on another of our devices: this one can come in beside
            // it too (to share a screen from), muted, rather than take it.
            if (onOtherDevice) ...[
              OutlinedButton(
                key: const ValueKey('join-alongside'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                onPressed: () => voice.join(roomId, place: name, alongside: true),
                child: Tooltip(message: context.l.joinAlongsideHelp, child: Text(context.l.joinHereToo)),
              ),
              const SizedBox(width: 8),
            ],
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
              onPressed: () => voice.join(roomId, place: name),
              child: Text(
                onOtherDevice
                    ? context.l.moveCallHere
                    : elsewhere
                    ? context.l.switchHere
                    : dm
                    ? context.l.joinCall
                    : context.l.joinVoice,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// A DM's call button, in its header: starts the call, ringing the others,
/// or joins the one going.
class DmCallButton extends StatelessWidget {
  const DmCallButton({super.key, required this.roomId, required this.name});

  final String roomId;

  /// The DM's name, for the phone's notification.
  final String name;

  @override
  Widget build(BuildContext context) {
    final voice = VoiceScope.maybeOf(context);
    if (voice == null) return const SizedBox.shrink();
    final c = context.colors;
    final ours = voice.roomId == roomId;
    final going = voice.calls[roomId]?.isNotEmpty ?? false;
    final onOtherDevice = !ours && (voice.calls[roomId]?.contains(voice.ownId) ?? false);
    final color = ours || going ? c.online : c.textMuted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: ours
              ? context.l.inThisCall
              : onOtherDevice
              ? context.l.moveTheCallHere
              : going
              ? context.l.joinTheCall
              : context.l.startACall,
          onPressed: ours ? null : () => voice.join(roomId, place: name),
          icon: Icon(Icons.call_rounded, size: 22, color: color),
        ),
        // In the call already, the call's own camera button turns it on.
        if (!ours)
          IconButton(
            tooltip: going ? context.l.joinWithVideo : context.l.startAVideoCall,
            onPressed: () => voice.join(roomId, place: name, video: true),
            icon: Icon(Icons.videocam_rounded, size: 22, color: color),
          ),
      ],
    );
  }
}

/// Someone calling us: who, and answering or declining. Over every screen
/// while it rings.
class IncomingCallCard extends StatelessWidget {
  const IncomingCallCard({super.key, required this.voice, required this.place, required this.onAnswer});

  final Voice voice;

  /// A call's DM, by name.
  final String Function(String roomId) place;

  /// Answered, with the camera on or not: joins and opens the call's DM.
  final void Function(String roomId, {bool video}) onAnswer;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: voice,
      builder: (context, _) {
        final ring = voice.rings.firstOrNull;
        if (ring == null) return const SizedBox.shrink();
        final c = context.colors;
        final profile = ProfileScope.maybeOf(context)?.of(ring.caller);
        final name = displayName(ring.caller, profile?.displayName);
        final where = place(ring.roomId);
        return Material(
          color: c.panel,
          child: Container(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.border)),
            ),
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
            child: Row(
              children: [
                Avatar(userId: ring.caller, name: name, mxc: profile?.avatarUrl, size: 36),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.text, fontWeight: FontWeight.w700),
                      ),
                      Text(
                        switch ((where == name, ring.video)) {
                          (true, false) => context.l.incomingCall,
                          (true, true) => context.l.incomingVideoCall,
                          (false, false) => context.l.incomingCallIn(where),
                          (false, true) => context.l.incomingVideoCallIn(where),
                        },
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.textMuted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: context.l.decline,
                  style: IconButton.styleFrom(backgroundColor: c.mentionFill, foregroundColor: Colors.white),
                  onPressed: () => voice.decline(ring.roomId),
                  icon: const Icon(Icons.call_end_rounded),
                ),
                const SizedBox(width: 8),
                // A video call: how we'd look, before answering with it.
                if (ring.video) ...[
                  _RingPreview(key: ValueKey(ring.roomId), voice: voice),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: context.l.acceptWithoutVideo,
                    style: IconButton.styleFrom(backgroundColor: c.online, foregroundColor: Colors.white),
                    onPressed: () => onAnswer(ring.roomId),
                    icon: const Icon(Icons.call_rounded),
                  ),
                  const SizedBox(width: 8),
                ],
                IconButton.filled(
                  tooltip: ring.video ? context.l.acceptWithVideo : context.l.accept,
                  style: IconButton.styleFrom(backgroundColor: c.online, foregroundColor: Colors.white),
                  onPressed: () => onAnswer(ring.roomId, video: ring.video),
                  icon: Icon(ring.video ? Icons.videocam_rounded : Icons.call_rounded),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Our camera, small, while a video call rings: how we'd look answering
/// with it. Filming only while it shows; answering with video takes the
/// camera on from here.
class _RingPreview extends StatefulWidget {
  const _RingPreview({super.key, required this.voice});

  final Voice voice;

  @override
  State<_RingPreview> createState() => _RingPreviewState();
}

class _RingPreviewState extends State<_RingPreview> {
  bool _filming = false;

  @override
  void initState() {
    super.initState();
    widget.voice.useCamera(this).then((ok) {
      if (mounted) setState(() => _filming = ok);
    });
  }

  @override
  void dispose() {
    widget.voice.releaseCamera(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 64,
        height: 48,
        color: c.sidebar,
        child: _filming
            ? CallVideoView.own(voice: widget.voice)
            : Icon(Icons.videocam_off_outlined, size: 20, color: c.textMuted),
      ),
    );
  }
}
