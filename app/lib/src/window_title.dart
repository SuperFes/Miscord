/// What the window's title says, as chosen in Settings → Appearance: seen
/// in Alt-Tab, the taskbar and window lists. Each part is left out when
/// there's nothing to say, and "Miscord" always ends it.
enum TitlePart {
  /// "(3)" in front, while something wants you.
  unread('unread'),

  /// The channel, DM or page open.
  channel('channel'),

  /// The server it's in.
  server('server'),

  /// The call you're in, "🔊 Werk".
  call('call'),

  /// Which of your accounts this is, where you've more than one.
  account('account');

  const TitlePart(this.key);

  final String key;

  static const standard = {TitlePart.unread, TitlePart.channel, TitlePart.server, TitlePart.call};

  /// As saved: the keys, comma separated; unknown ones are skipped.
  static Set<TitlePart> decode(String? saved) {
    if (saved == null) return standard;
    final byKey = {for (final p in values) p.key: p};
    return {for (final key in saved.split(',')) ?byKey[key.trim()]};
  }

  static String encode(Set<TitlePart> parts) => [
    for (final p in values)
      if (parts.contains(p)) p.key,
  ].join(',');
}

/// The title from what's going on, with only the [parts] chosen:
/// "(3) #general · Game Night · 🔊 Werk – Miscord".
String windowTitle(
  Set<TitlePart> parts, {
  int unread = 0,
  String? channel,
  String? server,
  String? call,
  String? account,
}) {
  bool has(String? s) => s != null && s.trim().isNotEmpty;
  // In the call's own channel, the call says it.
  final inCallsChannel = parts.contains(TitlePart.call) && has(call) && call == channel;
  final words = [
    if (parts.contains(TitlePart.channel) && has(channel) && !inCallsChannel) channel!.trim(),
    if (parts.contains(TitlePart.server) && has(server)) server!.trim(),
    if (parts.contains(TitlePart.call) && has(call)) '🔊 ${call!.trim()}',
    if (parts.contains(TitlePart.account) && has(account)) account!.trim(),
  ];
  final count = parts.contains(TitlePart.unread) && unread > 0 ? '($unread) ' : '';
  return words.isEmpty ? '${count}Miscord' : '$count${words.join(' · ')} – Miscord';
}
