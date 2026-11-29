import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../rust/api/types.dart';
import '../theme.dart';
import '../timeline/message_tile.dart' show touchPlatform;
import 'avatar.dart';
import 'home_list.dart' show DmAvatar;
import 'server_rail.dart' show MentionBadge;

/// What a quick switcher row opens.
enum SwitchKind { channel, voice, dm, room, server }

/// Somewhere the quick switcher can go.
class SwitchTarget {
  const SwitchTarget({
    required this.id,
    required this.name,
    required this.kind,
    this.server,
    this.avatarUrl,
    this.dm,
    this.unread,
  });

  /// The room's ID, or the space's for a server.
  final String id;
  final String name;
  final SwitchKind kind;

  /// The server a channel is in.
  final String? server;
  final String? avatarUrl;

  /// The DM or room, for its avatar.
  final RoomSummary? dm;
  final Unread? unread;

  int get mentions => unread?.highlights.toInt() ?? 0;
  bool get hasUnread => (unread?.hasUnread ?? false) || mentions > 0;
}

/// Everywhere there is to go: servers, their joined channels, DMs (closed
/// ones too) and rooms outside any server.
List<SwitchTarget> switchTargets(ServerList list) => [
  for (final dm in [...list.directMessages, ...list.closedDirectMessages])
    SwitchTarget(
      id: dm.roomId,
      name: dm.name ?? dm.roomId,
      kind: SwitchKind.dm,
      avatarUrl: dm.avatarUrl,
      dm: dm,
      unread: dm.unread,
    ),
  for (final s in list.servers) ...[
    for (final ch in [...s.channels, ...s.categories.expand((c) => c.channels)])
      if (ch.joined)
        SwitchTarget(
          id: ch.roomId,
          name: ch.name ?? 'channel',
          kind: ch.kind == ChannelKind.voice ? SwitchKind.voice : SwitchKind.channel,
          server: s.name ?? 'Server',
          unread: ch.unread,
        ),
    SwitchTarget(id: s.spaceId, name: s.name ?? 'Server', kind: SwitchKind.server, avatarUrl: s.avatarUrl),
  ],
  for (final r in list.orphans)
    SwitchTarget(
      id: r.roomId,
      name: r.name ?? r.roomId,
      kind: SwitchKind.room,
      avatarUrl: r.avatarUrl,
      unread: r.unread,
    ),
];

/// How many rows the switcher shows.
const _shown = 30;

/// Rows shown with nothing typed: unread places after the recent ones.
const _shownEmpty = 12;

String _fold(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s_\-]+'), '');

/// How well [name] matches [want] (folded): from the start, from the start
/// of a word, anywhere, or by its words' first letters ("hh" for Hacking
/// Hangout). Null for no match.
int? _score(String name, String want) {
  final folded = _fold(name);
  if (folded.startsWith(want)) return 4;
  final words = name.toLowerCase().split(RegExp(r'[\s_\-]+')).where((w) => w.isNotEmpty).toList();
  for (var i = 1; i < words.length; i++) {
    if (words.skip(i).join().startsWith(want)) return 3;
  }
  if (folded.contains(want)) return 2;
  if (words.length > 1 && words.map((w) => w[0]).join().startsWith(want)) return 1;
  return null;
}

/// The rows for [query], best first. A leading `#` keeps to channels, `@`
/// to people and `*` to servers, as in Discord. With nothing typed: the
/// [recent] places (room IDs, newest first), then unread ones.
List<SwitchTarget> rankTargets(String query, List<SwitchTarget> targets, List<String> recent) {
  var q = query.trim();
  bool Function(SwitchTarget) only = _all;
  if (q.isNotEmpty) {
    final kinds = switch (q[0]) {
      '#' => const {SwitchKind.channel, SwitchKind.voice},
      '@' => const {SwitchKind.dm},
      '*' => const {SwitchKind.server},
      _ => null,
    };
    if (kinds != null) {
      q = q.substring(1).trim();
      only = (t) => kinds.contains(t.kind);
    }
  }
  final pool = targets.where(only).toList();
  int recency(SwitchTarget t) {
    final i = recent.indexOf(t.id);
    return i < 0 ? recent.length : i;
  }

  final want = _fold(q);
  if (want.isEmpty) {
    final open = {for (final t in pool) t.id: t};
    final shown = [for (final id in recent) ?open[id]];
    final unread = pool.where((t) => t.hasUnread && !shown.contains(t)).toList()
      ..sort((a, b) => b.mentions.compareTo(a.mentions));
    // With a filter typed (`#`), show everything it keeps.
    final rest = only == _all ? const <SwitchTarget>[] : pool.where((t) => !shown.contains(t) && !unread.contains(t));
    return [...shown, ...unread, ...rest].take(_shownEmpty).toList();
  }
  final scored = [
    for (final t in pool)
      if (_score(t.name, want) case final s?) (t, s),
  ];
  scored.sort((a, b) {
    final by = b.$2.compareTo(a.$2);
    if (by != 0) return by;
    final r = recency(a.$1).compareTo(recency(b.$1));
    if (r != 0) return r;
    final m = b.$1.mentions.compareTo(a.$1.mentions);
    if (m != 0) return m;
    return a.$1.name.length.compareTo(b.$1.name.length);
  });
  return [for (final (t, _) in scored.take(_shown)) t];
}

bool _all(SwitchTarget _) => true;

/// Opens the quick switcher (Ctrl+K): type part of a name to jump to a
/// channel, DM or server. [onPick] gets the choice; [onNewMessage], when
/// given, adds a way to start a conversation instead.
Future<void> showQuickSwitcher(
  BuildContext context, {
  required List<SwitchTarget> targets,
  required List<String> recent,
  required ValueChanged<SwitchTarget> onPick,
  VoidCallback? onNewMessage,
}) async {
  final picked = await showDialog<Object>(
    context: context,
    builder: (_) => QuickSwitcher(targets: targets, recent: recent, newMessage: onNewMessage != null),
  );
  switch (picked) {
    case SwitchTarget t:
      onPick(t);
    case QuickSwitcher.startNew:
      onNewMessage?.call();
  }
}

class QuickSwitcher extends StatefulWidget {
  const QuickSwitcher({super.key, required this.targets, required this.recent, this.newMessage = false});

  /// What the dialog returns for "New message".
  static const startNew = #newMessage;

  final List<SwitchTarget> targets;
  final List<String> recent;
  final bool newMessage;

  @override
  State<QuickSwitcher> createState() => _QuickSwitcherState();
}

class _QuickSwitcherState extends State<QuickSwitcher> {
  final _field = TextEditingController();
  late final _focus = FocusNode(onKeyEvent: _key);
  final _scroll = ScrollController();
  late var _rows = rankTargets('', widget.targets, widget.recent);
  var _selected = 0;

  /// Row height, for keeping the selected one in view.
  static const _rowHeight = 44.0;

  @override
  void dispose() {
    _field.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _changed(String text) => setState(() {
    _rows = rankTargets(text, widget.targets, widget.recent);
    _selected = 0;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  });

  /// Up and Down move through the rows from the box.
  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || _rows.isEmpty) return KeyEventResult.ignored;
    final step = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowUp => -1,
      _ => null,
    };
    if (step == null) return KeyEventResult.ignored;
    setState(() => _selected = (_selected + step) % _rows.length);
    if (_scroll.hasClients) {
      final top = _selected * _rowHeight;
      final view = _scroll.position.viewportDimension;
      if (top < _scroll.offset) {
        _scroll.jumpTo(top);
      } else if (top + _rowHeight > _scroll.offset + view) {
        _scroll.jumpTo(top + _rowHeight - view);
      }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final empty = _field.text.trim().isEmpty;
    return Dialog(
      backgroundColor: c.sidebar,
      alignment: touchPlatform(context) ? Alignment.topCenter : Alignment.center,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 480),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _field,
                focusNode: _focus,
                autofocus: true,
                onChanged: _changed,
                textInputAction: TextInputAction.go,
                onSubmitted: (_) {
                  if (_rows.isNotEmpty) Navigator.pop(context, _rows[_selected]);
                },
                style: TextStyle(color: c.text, fontSize: 16),
                decoration: InputDecoration(
                  hintText: 'Where would you like to go?',
                  prefixIcon: Icon(Icons.search_rounded, color: c.textFaint, size: 20),
                ),
              ),
              const SizedBox(height: 8),
              if (empty && _rows.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                  child: Text(
                    widget.recent.isEmpty ? 'UNREAD' : 'RECENT',
                    style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              Flexible(
                child: _rows.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          empty ? 'Type part of a channel, person or server name.' : 'Nowhere called that.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: c.textMuted, fontSize: 13),
                        ),
                      )
                    : ListView.builder(
                        controller: _scroll,
                        shrinkWrap: true,
                        itemExtent: _rowHeight,
                        itemCount: _rows.length,
                        itemBuilder: (context, i) => _Row(
                          target: _rows[i],
                          selected: i == _selected,
                          onTap: () => Navigator.pop(context, _rows[i]),
                        ),
                      ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Start with # for channels, @ for people, * for servers',
                      maxLines: 2,
                      style: TextStyle(color: c.textFaint, fontSize: 12),
                    ),
                  ),
                  if (widget.newMessage)
                    TextButton.icon(
                      onPressed: () => Navigator.pop(context, QuickSwitcher.startNew),
                      icon: const Icon(Icons.edit_square, size: 16),
                      label: const Text('New message'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.target, required this.selected, required this.onTap});

  final SwitchTarget target;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = target;
    final strong = selected || t.hasUnread;
    final icon = switch (t.kind) {
      SwitchKind.channel => Icon(Icons.tag_rounded, size: 22, color: c.textMuted),
      SwitchKind.voice => Icon(Icons.volume_up_rounded, size: 22, color: c.textMuted),
      SwitchKind.dm when t.dm != null => DmAvatar(room: t.dm!, size: 24),
      _ => Avatar(userId: t.id, name: t.name, mxc: t.avatarUrl, size: 24),
    };
    return Material(
      color: selected ? c.selected : Colors.transparent,
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              SizedBox.square(dimension: 24, child: Center(child: icon)),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  t.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: strong ? c.text : c.textMuted,
                    fontSize: 15,
                    fontWeight: t.hasUnread ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              if (t.server case final server?) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    server.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.textFaint, fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
              const Spacer(),
              if (t.mentions > 0)
                MentionBadge(count: t.mentions)
              else if (t.hasUnread)
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: c.text, shape: BoxShape.circle),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
