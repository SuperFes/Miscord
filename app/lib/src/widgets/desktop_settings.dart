/// Settings → Desktop: Miscord with the rest of the computer, both ways.
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../desktop.dart';
import '../theme.dart';
import '../l10n.dart';

Widget _heading(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.only(bottom: 8),
  child: Text(
    text.toUpperCase(),
    style: TextStyle(color: context.colors.textFaint, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
  ),
);

/// A switch kept in a [DevicePref].
class _PrefSwitch extends StatelessWidget {
  const _PrefSwitch({required this.pref, required this.title, required this.detail});

  final DevicePref<bool> pref;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ValueListenableBuilder(
      valueListenable: pref,
      builder: (context, on, _) => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: on,
        onChanged: pref.set,
        title: Text(
          title,
          style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
        ),
        subtitle: Text(detail, style: TextStyle(color: c.textMuted, height: 1.3)),
      ),
    );
  }
}

/// A command to copy, as a script would run it.
class _Example extends StatelessWidget {
  const _Example(this.command, this.what);

  final String command;
  final String what;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: command,
                    style: TextStyle(color: c.text, fontFamily: 'monospace', fontSize: 13),
                  ),
                  TextSpan(
                    text: '  $what',
                    style: TextStyle(color: c.textMuted),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            tooltip: context.l.copy,
            iconSize: 16,
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.copy_rounded, color: c.textMuted),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: command));
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l.copied)));
            },
          ),
        ],
      ),
    );
  }
}

/// How `miscord-ctl` is reached here: beside Miscord, or through the
/// AppImage.
String ctlCommand() {
  final appImage = Platform.environment['APPIMAGE'];
  if (appImage != null && appImage.isNotEmpty) return '${appImage.split('/').last} ctl';
  return Platform.isWindows ? 'miscord-ctl.exe' : 'miscord-ctl';
}

class DesktopSection extends StatelessWidget {
  const DesktopSection({super.key, this.ctl});

  /// How `miscord-ctl` is run; for tests.
  final String? ctl;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ctl = this.ctl ?? ctlCommand();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(context, 'Scripts and shortcuts'),
        _PrefSwitch(
          pref: DesktopPrefs.api,
          title: context.l.letProgramsHereControlMiscord,
          detail:
              'Your own programs on this computer can mute and deafen, push to talk, leave the call, set your '
              'status and what you\'re playing, and open rooms; and see unread counts and whether you\'re in a '
              'call. Never your messages. For desktop shortcuts, Stream Deck and scripts.',
        ),
        const SizedBox(height: 8),
        ValueListenableBuilder(
          valueListenable: DesktopPrefs.api,
          builder: (context, on, _) => !on
              ? const SizedBox.shrink()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      Platform.isWindows
                          ? 'miscord-ctl.exe is beside Miscord.exe. Programs can also use the pipe '
                                r'\\.\pipe\miscord-api.'
                          : 'Programs can also use D-Bus: app.miscord.miscord.Api on the session bus.',
                      style: TextStyle(color: c.textMuted, height: 1.3),
                    ),
                    const SizedBox(height: 8),
                    _Example('$ctl mute toggle', 'mute or unmute'),
                    _Example('$ctl talk on', 'push-to-talk, then talk off'),
                    _Example('$ctl status dnd', 'Do Not Disturb'),
                    _Example('$ctl state', 'unread, mentions, the call'),
                    _Example('$ctl watch', 'events, one a line'),
                  ],
                ),
        ),
        if (Platform.isLinux)
          _PrefSwitch(
            pref: DesktopPrefs.runner,
            title: context.l.findRoomsFromPlasmasSearch,
            detail: 'Your channels, DMs and rooms come up in KRunner by name, and open here when picked.',
          ),
        const SizedBox(height: 20),
        _heading(context, 'Calls'),
        _PrefSwitch(
          pref: DesktopPrefs.awake,
          title: context.l.stayAwakeDuringCalls,
          detail: 'The screen doesn\'t dim, lock or sleep while you\'re in a call.',
        ),
        if (Platform.isLinux) ...[
          const SizedBox(height: 20),
          _heading(context, 'Your phone\'s calls'),
          Text(context.l.withKdeConnectMiscordHearsWhen, style: TextStyle(color: c.textMuted, height: 1.3)),
          const SizedBox(height: 4),
          ValueListenableBuilder(
            valueListenable: DesktopPrefs.phone,
            builder: (context, chosen, _) => RadioGroup<PhoneAction>(
              groupValue: chosen,
              onChanged: (v) {
                if (v != null) DesktopPrefs.phone.set(v);
              },
              child: Column(
                children: [
                  for (final (action, label) in const [
                    (PhoneAction.mute, 'Mute me in a voice call'),
                    (PhoneAction.muteAndDeafen, 'Mute and deafen me in a voice call'),
                    (PhoneAction.status, 'Say "On the phone" as my status'),
                    (PhoneAction.nothing, 'Nothing'),
                  ])
                    RadioListTile<PhoneAction>(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: action,
                      title: Text(label, style: TextStyle(color: c.text)),
                    ),
                ],
              ),
            ),
          ),
          Text(context.l.itsPutBackWhenTheCalls, style: TextStyle(color: c.textFaint, height: 1.3)),
        ],
        if (Platform.isLinux)
          _PrefSwitch(
            pref: DesktopPrefs.mediaControls,
            title: context.l.showInTheMediaControls,
            detail:
                'Voice messages and videos playing here answer media keys and the desktop\'s media controls. So '
                'does your call: pausing it deafens you, playing it hears again, and KDE Connect pauses it while '
                'your phone rings.',
          ),
        const SizedBox(height: 20),
        _heading(context, 'Do Not Disturb'),
        _PrefSwitch(
          pref: DesktopPrefs.followQuiet,
          title: Platform.isWindows ? 'Follow Windows\' quiet times' : 'Follow the desktop\'s Do Not Disturb',
          detail: Platform.isWindows
              ? 'Your status turns to Do Not Disturb while you present, or in Windows\' quiet hours, and back after.'
              : 'Your status turns to Do Not Disturb while Plasma\'s or GNOME\'s is on, and back after.',
        ),
        if (Platform.isLinux)
          _PrefSwitch(
            pref: DesktopPrefs.shareQuiet,
            title: context.l.putPlasmasOnWithOurs,
            detail: 'While you\'re on Do Not Disturb in Miscord, Plasma keeps its notifications quiet too.',
          ),
        _PrefSwitch(
          pref: DesktopPrefs.idleOnLock,
          title: context.l.idleWhenTheScreenLocks,
          detail: 'Others see you as idle as soon as you lock the screen, not ten minutes later.',
        ),
      ],
    );
  }
}
