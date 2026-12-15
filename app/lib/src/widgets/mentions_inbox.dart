import 'package:material_ui/material_ui.dart';

import '../media.dart' show Playing;
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../timeline/message_tile.dart' show formatStamp;
import '../timeline/room_view.dart' show RoomHeader;
import '../timeline/threads.dart' show threadIcon;
import 'avatar.dart';
import 'swipe_dismiss.dart';
import '../l10n.dart';

const mentionsIcon = Icons.alternate_email_rounded;

/// Where a mention was: the channel or DM, and its server.
typedef MentionPlace = ({String name, String? server, bool direct});

/// Every message that mentioned you, newest first, grouped by channel like
/// Discord's inbox. Tapping one opens it; each can be dismissed.
class MentionsInbox extends StatefulWidget {
  const MentionsInbox({
    super.key,
    required this.client,
    required this.place,
    required this.onOpen,
    this.rooms,
    this.scope,
    this.refreshKey = 0,
    this.onBack,
  });

  final MiscordClient client;
  final MentionPlace Function(Mention mention) place;
  final ValueChanged<Mention> onOpen;

  /// Only mentions in these rooms (a server's); all of them when null.
  final Set<String>? rooms;

  /// What the inbox covers, for the header: a server's name.
  final String? scope;

  /// Changes when mentions may have come in or been read.
  final int refreshKey;
  final VoidCallback? onBack;

  @override
  State<MentionsInbox> createState() => _MentionsInboxState();
}

class _MentionsInboxState extends State<MentionsInbox> {
  List<Mention>? _all;
  Object? _error;
  bool _more = true;
  bool _loadingMore = false;
  bool _unreadOnly = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(MentionsInbox old) {
    super.didUpdateWidget(old);
    if (old.refreshKey != widget.refreshKey) _load();
  }

  Future<void> _load() async {
    try {
      final all = await widget.client.mentions();
      if (mounted) {
        setState(() {
          _all = all;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _loadMore() async {
    setState(() => _loadingMore = true);
    var more = false;
    try {
      more = await widget.client.olderMentions();
    } catch (_) {}
    await _load();
    if (mounted) {
      setState(() {
        _more = more;
        _loadingMore = false;
      });
    }
  }

  List<Mention> get _shown => [
    for (final m in _all ?? const <Mention>[])
      if ((widget.rooms?.contains(m.message.roomId) ?? true) && !(_unreadOnly && m.read)) m,
  ];

  Future<void> _dismiss(Mention m) async {
    final id = m.message.eventId;
    if (id == null) return;
    setState(() => _all = [...?_all]..remove(m));
    await widget.client.dismissMention(eventId: id);
  }

  Future<void> _clearAll() async {
    final count = _shown.length;
    final c = context.colors;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: c.sidebar,
        title: Text(count == 1 ? 'Clear 1 mention?' : 'Clear $count mentions?'),
        content: Text(context.l.theyLeaveYourInboxForGood),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.l.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l.clear),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final rooms = widget.rooms;
    final shown = _shown.toSet();
    setState(() => _all = [...?_all]..removeWhere(shown.contains));
    if (_unreadOnly) {
      // Only the unread ones were showing; leave the rest.
      for (final m in shown) {
        if (m.message.eventId case final id?) await widget.client.dismissMention(eventId: id);
      }
    } else {
      await widget.client.dismissMentions(roomIds: rooms?.toList() ?? const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shown = _shown;
    return Container(
      color: c.chatFill,
      child: Column(
        children: [
          RoomHeader(
            name: 'Mentions',
            icon: mentionsIcon,
            subtitle: widget.scope ?? 'Everywhere',
            onBack: widget.onBack,
            actions: [
              IconButton(
                tooltip: _unreadOnly ? 'Show all mentions' : 'Show unread only',
                onPressed: () => setState(() => _unreadOnly = !_unreadOnly),
                icon: Icon(
                  _unreadOnly ? Icons.mark_chat_unread_rounded : Icons.mark_chat_unread_outlined,
                  size: 22,
                  color: _unreadOnly ? c.text : c.textMuted,
                ),
              ),
              IconButton(
                tooltip: context.l.clearAll,
                onPressed: shown.isEmpty ? null : _clearAll,
                icon: Icon(Icons.done_all_rounded, size: 22, color: c.textMuted),
              ),
            ],
          ),
          Expanded(child: _body(shown)),
        ],
      ),
    );
  }

  Widget _body(List<Mention> shown) {
    final c = context.colors;
    if (_all == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: Text('Couldn\'t load mentions: $_error', style: TextStyle(color: c.textMuted)),
            );
    }
    final groups = <List<Mention>>[];
    for (final m in shown) {
      if (groups.isNotEmpty && groups.last.first.message.roomId == m.message.roomId) {
        groups.last.add(m);
      } else {
        groups.add([m]);
      }
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          if (groups.isEmpty) _Empty(unreadOnly: _unreadOnly),
          for (final g in groups)
            _MentionGroup(
              place: widget.place(g.first),
              mentions: g,
              onOpen: widget.onOpen,
              onDismiss: _dismiss,
              showServer: widget.rooms == null,
            ),
          if (_more)
            Center(
              child: _loadingMore
                  ? const Padding(
                      padding: EdgeInsets.all(8),
                      child: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2.5)),
                    )
                  : TextButton(onPressed: _loadMore, child: Text(context.l.loadOlderMentions)),
            ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.unreadOnly});

  final bool unreadOnly;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 64, horizontal: 16),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: c.panel, shape: BoxShape.circle),
            child: Icon(unreadOnly ? Icons.done_all_rounded : mentionsIcon, size: 36, color: c.textFaint),
          ),
          const SizedBox(height: 16),
          Text(
            unreadOnly ? 'You\'re all caught up' : 'No mentions yet',
            style: TextStyle(color: c.text, fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            unreadOnly
                ? 'Every mention here has been read.'
                : 'When someone @mentions you, it shows up here, even in encrypted channels.',
            textAlign: TextAlign.center,
            style: TextStyle(color: c.textMuted, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

/// Consecutive mentions in one channel, under its name.
class _MentionGroup extends StatelessWidget {
  const _MentionGroup({
    required this.place,
    required this.mentions,
    required this.onOpen,
    required this.onDismiss,
    required this.showServer,
  });

  final MentionPlace place;

  /// Off inside a server's own inbox, where it goes without saying.
  final bool showServer;
  final List<Mention> mentions;
  final ValueChanged<Mention> onOpen;
  final ValueChanged<Mention> onDismiss;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: ShapeDecoration(
        color: c.panel,
        shape: context.shapes.surface().copyWith(side: BorderSide(color: c.border)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => onOpen(mentions.first),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
              child: Row(
                children: [
                  Icon(place.direct ? Icons.alternate_email_rounded : Icons.tag_rounded, size: 18, color: c.textFaint),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          flex: 3,
                          child: Text(
                            place.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 14.5),
                          ),
                        ),
                        if (place.server case final server? when showServer) ...[
                          Text('  ·  ', style: TextStyle(color: c.textFaint, fontSize: 13)),
                          Flexible(
                            flex: 2,
                            child: Text(
                              server,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: c.textMuted, fontSize: 13),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    context.l.jump,
                    style: TextStyle(color: c.textMuted, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  Icon(Icons.chevron_right_rounded, size: 18, color: c.textMuted),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: c.border),
          for (final m in mentions) _MentionRow(mention: m, onOpen: () => onOpen(m), onDismiss: () => onDismiss(m)),
        ],
      ),
    );
  }
}

class _MentionRow extends StatefulWidget {
  const _MentionRow({required this.mention, required this.onOpen, required this.onDismiss});

  final Mention mention;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;

  @override
  State<_MentionRow> createState() => _MentionRowState();
}

class _MentionRowState extends State<_MentionRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final m = widget.mention.message;
    final unread = !widget.mention.read;
    final row = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: InkWell(
        onTap: widget.onOpen,
        child: Container(
          decoration: BoxDecoration(
            color: unread ? c.mention.withValues(alpha: 0.07) : null,
            border: Border(left: BorderSide(color: unread ? c.mention : Colors.transparent, width: 3)),
          ),
          padding: const EdgeInsets.fromLTRB(9, 10, 8, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Playing(
                play: _hover,
                child: Avatar(userId: m.senderId, name: m.senderName, mxc: m.senderAvatar, size: 36),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            m.senderName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: userColor(m.senderId), fontWeight: FontWeight.w600, fontSize: 15),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(formatStamp(context, m.timestamp), style: TextStyle(color: c.textFaint, fontSize: 12)),
                        if (m.threadRoot != null) ...[
                          const SizedBox(width: 8),
                          Icon(threadIcon, size: 14, color: c.textFaint),
                          const SizedBox(width: 3),
                          Text(context.l.inAThread, style: TextStyle(color: c.textFaint, fontSize: 12)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      m.body,
                      maxLines: 6,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.text, fontSize: 15, height: 1.35),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: 32,
                child: AnimatedOpacity(
                  opacity: _hover ? 1 : 0,
                  duration: const Duration(milliseconds: 120),
                  child: IconButton(
                    tooltip: context.l.dismiss,
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    onPressed: widget.onDismiss,
                    icon: Icon(Icons.close_rounded, color: c.textMuted),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // On a phone, swipe it away instead.
    return SwipeToDismiss(
      key: ValueKey(m.eventId ?? m.timestamp),
      onDismissed: widget.onDismiss,
      background: Container(
        color: c.mention.withValues(alpha: 0.25),
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Icon(Icons.done_rounded, color: c.text),
      ),
      child: row,
    );
  }
}
