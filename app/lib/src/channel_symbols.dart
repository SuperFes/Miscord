import 'package:material_ui/material_ui.dart';

import 'rust/api/types.dart' show ChannelKind;

/// A symbol a channel can be shown with in place of `#` or the speaker,
/// as `com.miscord.symbol` names it in its server's link to it. Drawn as
/// the app's own icons, in the theme's colours, unlike an uploaded icon.
class ChannelSymbol {
  const ChannelSymbol(this.name, this.label, this.icon);

  /// How it's stored: a short word, as `announcement`.
  final String name;
  final String label;
  final IconData icon;
}

/// Every symbol there is, in the order they're offered. Names, once used,
/// stay: other Miscords show the ones they know and `#` for the rest.
const channelSymbols = [
  ChannelSymbol('announcement', 'Announcements', Icons.campaign_rounded),
  ChannelSymbol('rules', 'Rules', Icons.gavel_rounded),
  ChannelSymbol('info', 'Information', Icons.info_outline_rounded),
  ChannelSymbol('welcome', 'Welcome', Icons.waving_hand_rounded),
  ChannelSymbol('chat', 'Chat', Icons.forum_rounded),
  ChannelSymbol('help', 'Help', Icons.help_outline_rounded),
  ChannelSymbol('events', 'Events', Icons.event_rounded),
  ChannelSymbol('media', 'Media', Icons.photo_library_rounded),
  ChannelSymbol('links', 'Links', Icons.link_rounded),
  ChannelSymbol('music', 'Music', Icons.music_note_rounded),
  ChannelSymbol('games', 'Games', Icons.sports_esports_rounded),
  ChannelSymbol('stream', 'Streams', Icons.live_tv_rounded),
  ChannelSymbol('art', 'Art', Icons.palette_outlined),
  ChannelSymbol('code', 'Code', Icons.code_rounded),
  ChannelSymbol('bot', 'Bots', Icons.smart_toy_outlined),
  ChannelSymbol('star', 'Highlights', Icons.star_outline_rounded),
  ChannelSymbol('stage', 'Stage', Icons.podcasts_rounded),
  ChannelSymbol('lounge', 'Lounge', Icons.weekend_outlined),
];

/// The symbol named [name], if this Miscord knows it.
ChannelSymbol? channelSymbol(String? name) {
  if (name == null) return null;
  for (final s in channelSymbols) {
    if (s.name == name) return s;
  }
  return null;
}

/// What a channel is shown with: its symbol, or its kind's own.
IconData channelGlyph(ChannelKind kind, String? symbol) =>
    channelSymbol(symbol)?.icon ??
    switch (kind) {
      ChannelKind.voice => Icons.volume_up_rounded,
      ChannelKind.forum => Icons.forum_outlined,
      ChannelKind.docs => Icons.description_outlined,
      ChannelKind.text => Icons.tag_rounded,
    };
