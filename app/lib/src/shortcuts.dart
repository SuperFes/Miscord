import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'rust/api/types.dart';
import 'server_folders.dart';
import 'theme.dart';
import 'widgets/channel_list.dart' show isUnread;
import 'l10n.dart';

/// Whether the platform's primary modifier is held: ⌘ on a Mac, Ctrl
/// elsewhere.
bool get primaryModifierPressed {
  final keys = HardwareKeyboard.instance;
  return defaultTargetPlatform == TargetPlatform.macOS ? keys.isMetaPressed : keys.isControlPressed;
}

/// The name of the primary modifier, as the shortcut list shows it.
String get primaryModifierName => defaultTargetPlatform == TargetPlatform.macOS ? '⌘' : words.ctrl;

/// One place Alt+↑/↓ goes through: a channel, or a DM or room on Home.
class NavPlace {
  const NavPlace(this.id, {required this.unread, required this.mentioned});

  final String id;

  /// Has messages we haven't read, and isn't muted.
  final bool unread;

  /// Has messages that mention us.
  final bool mentioned;
}

NavPlace _place(String id, bool joined, Unread unread, NotifyLevel notify) =>
    NavPlace(id, unread: isUnread(joined, unread, notify), mentioned: joined && unread.highlights > BigInt.zero);

/// A server's text channels as its list shows them, top to bottom, leaving
/// out those we haven't joined (going to one would join it) and voice
/// channels (which would connect), as Discord does.
List<NavPlace> serverPlaces(Server server) => [
  for (final ch in [...server.channels, ...server.categories.expand((c) => c.channels)])
    if (ch.joined && ch.kind != ChannelKind.voice) _place(ch.roomId, ch.joined, ch.unread, ch.notify),
];

/// Home's DMs and rooms, as its list shows them.
List<NavPlace> homePlaces(ServerList list) => [
  for (final r in [...list.directMessages, ...list.orphans]) _place(r.roomId, true, r.unread, r.notify),
];

/// The place [step] places from [current] in [places] (1 down, -1 up) that
/// [where] accepts, going round past the ends, as Discord does; null when
/// none other is. From nowhere, down starts at the top and up at the bottom.
String? stepPlace(List<NavPlace> places, String? current, int step, {bool Function(NavPlace p)? where}) {
  if (places.isEmpty) return null;
  final n = places.length;
  final at = places.indexWhere((p) => p.id == current);
  for (var i = 1; i <= n; i++) {
    final index = at < 0 ? (step > 0 ? i - 1 : n - i) : (at + step * i) % n;
    final p = places[(index + n) % n];
    if (p.id == current) continue;
    if (where == null || where(p)) return p.id;
  }
  return null;
}

/// The rail top to bottom as Ctrl+Alt+↑/↓ goes through it: Home (null),
/// then each server, those in a folder in the folder's order.
List<String?> railOrder(List<Server> servers, List<ServerFolder> folders) => [
  null,
  for (final item in railItems(servers, folders))
    ...switch (item) {
      RailServer(:final server) => [server.spaceId],
      RailFolder(:final servers) => [for (final s in servers) s.spaceId],
    },
];

/// The server (or Home, null) [step] along the rail from [current], going
/// round past the ends.
String? stepServer(List<String?> order, String? current, int step) {
  final at = order.indexOf(current);
  if (order.length < 2) return current;
  return order[((at < 0 ? 0 : at) + step) % order.length];
}

/// Whether the focus is somewhere text is typed.
bool get typingInText {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return false;
  return context.widget is EditableText || context.findAncestorStateOfType<EditableTextState>() != null;
}

/// A shortcut, as the list shows it: its keys, each a keycap, and what it does.
typedef ShortcutEntry = ({List<String> keys, String label});

/// Miscord's shortcuts by section, as the list shows them; Discord's,
/// wherever Miscord has the same thing.
List<(String, List<ShortcutEntry>)> shortcutSections() {
  final mod = primaryModifierName;
  final alt = defaultTargetPlatform == TargetPlatform.macOS ? '⌥' : words.alt2;
  return [
    (
      words.gettingAround,
      [
        (keys: [mod, 'K'], label: words.findOrStartAConversation),
        (keys: [alt, '↑ / ↓'], label: words.previousOrNextChannel),
        (keys: [alt, 'Shift', '↑ / ↓'], label: words.previousOrNextUnreadChannel),
        (keys: [mod, alt, 'Shift', '↑ / ↓'], label: words.previousOrNextChannelWithA),
        (keys: [mod, alt, '↑ / ↓'], label: words.previousOrNextServer),
        (keys: [mod, '/'], label: words.showTheseShortcuts),
      ],
    ),
    (
      'Messages',
      [
        (keys: ['Esc'], label: words.markTheChannelRead),
        (keys: ['Shift', 'Esc'], label: words.markTheServerRead),
        (keys: ['Ctrl', 'F'], label: 'Search'),
        (keys: ['Ctrl', 'P'], label: words.pinnedMessages),
        (keys: [mod, 'Shift', 'U'], label: words.uploadAFile),
        (keys: ['↑'], label: words.editYourLastMessageInAn),
        (keys: ['Shift', 'Enter'], label: words.newLine),
        (keys: ['Esc'], label: words.stopReplyingOrEditing),
        (keys: [words.anyLetter], label: words.startTypingAMessage),
      ],
    ),
    (
      'Formatting',
      [
        (keys: ['Ctrl', 'B'], label: 'Bold'),
        (keys: ['Ctrl', 'I'], label: 'Italic'),
        (keys: ['Ctrl', 'U'], label: 'Underline'),
        (keys: ['Ctrl', 'Shift', 'X'], label: 'Strikethrough'),
        (keys: ['Ctrl', 'E'], label: 'Code'),
        (keys: ['Ctrl', 'Shift', 'S'], label: 'Spoiler'),
      ],
    ),
    (
      'Voice',
      [
        (keys: [mod, 'Shift', 'M'], label: words.muteOrUnmute),
        (keys: [mod, 'Shift', 'D'], label: words.deafenOrUndeafen),
      ],
    ),
  ];
}

/// Discord's Ctrl+/: every shortcut, by section.
Future<void> showShortcutsDialog(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const ShortcutsDialog());

class ShortcutsDialog extends StatelessWidget {
  const ShortcutsDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Dialog(
      backgroundColor: c.sidebar,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      context.l.keyboardShortcuts,
                      style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: context.l.close,
                    icon: Icon(Icons.close_rounded, color: c.textMuted),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
                children: [
                  for (final (title, entries) in shortcutSections()) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 16, bottom: 6),
                      child: Text(
                        title.toUpperCase(),
                        style: TextStyle(
                          color: c.textMuted,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                    for (final e in entries)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(e.label, style: TextStyle(color: c.text)),
                            ),
                            for (final (i, key) in e.keys.indexed) ...[
                              if (i > 0) const SizedBox(width: 4),
                              _Keycap(key),
                            ],
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Keycap extends StatelessWidget {
  const _Keycap(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: c.panel,
        borderRadius: BorderRadius.circular(4),
        border: Border(bottom: BorderSide(color: c.border, width: 2)),
      ),
      child: Text(
        label,
        style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}
