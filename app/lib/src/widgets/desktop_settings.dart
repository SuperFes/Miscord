/// Settings → Desktop: Miscord with the rest of the computer, both ways.
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../desktop.dart';
import '../theme.dart';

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
            tooltip: 'Copy',
            iconSize: 16,
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.copy_rounded, color: c.textMuted),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: command));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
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
          title: 'Let programs here control Miscord',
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
      ],
    );
  }
}
