import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../sailfish.dart';
import '../streamer_mode.dart';
import '../theme.dart';

/// Settings → Streamer mode: on or off, what turns it on by itself, and
/// what it hides.
class StreamerModeSettings extends StatelessWidget {
  StreamerModeSettings({super.key, StreamerMode? mode}) : mode = mode ?? StreamerMode.instance;

  final StreamerMode mode;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Text title(String text) => Text(
      text,
      style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
    );
    Text detail(String text) => Text(text, style: TextStyle(color: c.textMuted, height: 1.3));
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 4),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(color: c.textFaint, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
      ),
    );
    // Only computers have streaming apps to find.
    final computer = (Platform.isLinux || Platform.isWindows || Platform.isMacOS) && !isSailfish;
    return ListenableBuilder(
      listenable: mode,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.l.streamerModeExplained, style: TextStyle(color: c.textMuted, height: 1.3)),
          const SizedBox(height: 8),
          SwitchListTile(
            key: const ValueKey('streamer-on'),
            contentPadding: EdgeInsets.zero,
            value: mode.on,
            onChanged: mode.set,
            title: title(context.l.streamerMode),
          ),
          heading(context.l.turnOnByItself),
          SwitchListTile(
            key: const ValueKey('streamer-when-sharing'),
            contentPadding: EdgeInsets.zero,
            value: mode.triggers.contains(StreamerTrigger.screenShare),
            onChanged: (on) => mode.setTrigger(StreamerTrigger.screenShare, on),
            title: title(context.l.whenYouShareYourScreen),
          ),
          if (computer)
            SwitchListTile(
              key: const ValueKey('streamer-when-app'),
              contentPadding: EdgeInsets.zero,
              value: mode.triggers.contains(StreamerTrigger.streamingApp),
              onChanged: (on) => mode.setTrigger(StreamerTrigger.streamingApp, on),
              title: title(context.l.whenAStreamingAppIsRunning),
              subtitle: detail(switch (mode.streamingApp) {
                final app? => context.l.streamingAppFound(app),
                null => context.l.streamingAppsLookedFor,
              }),
            ),
          SwitchListTile(
            key: const ValueKey('streamer-ask'),
            contentPadding: EdgeInsets.zero,
            value: mode.askFirst,
            onChanged: mode.triggers.isEmpty ? null : mode.setAskFirst,
            title: title(context.l.askFirst),
            subtitle: detail(context.l.askFirstExplained),
          ),
          heading(context.l.whileItsOnHide),
          for (final (what, name, explained) in [
            (StreamerHides.personal, context.l.hidePersonalInformation, context.l.hidePersonalInformationExplained),
            (StreamerHides.links, context.l.hideLinks, context.l.hideLinksExplained),
            (StreamerHides.messages, context.l.hideMessagePreviews, context.l.hideMessagePreviewsExplained),
          ])
            SwitchListTile(
              key: ValueKey('streamer-hide-${what.name}'),
              contentPadding: EdgeInsets.zero,
              value: mode.hides.contains(what),
              onChanged: (on) => mode.setHides(what, on),
              title: title(name),
              subtitle: detail(explained),
            ),
          SwitchListTile(
            key: const ValueKey('streamer-quiet'),
            contentPadding: EdgeInsets.zero,
            value: mode.quiet,
            onChanged: mode.setQuiet,
            title: title(context.l.noNotifications),
            subtitle: detail(context.l.noNotificationsExplained),
          ),
        ],
      ),
    );
  }
}
