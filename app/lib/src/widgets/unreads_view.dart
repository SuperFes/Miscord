import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../media.dart' show Playing;
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../timeline/message_tile.dart' show formatStamp;
import '../timeline/room_view.dart' show RoomHeader;
import '../timeline/threads.dart' show threadIcon;
import 'avatar.dart';
import 'mentions_inbox.dart' show MentionPlace;
import 'server_tags.dart' show FlairTag;

const unreadsIcon = Icons.mark_chat_unread_rounded;

/// What the unreads view asks of the client.
class UnreadsCalls {
  const UnreadsCalls({required this.load, required this.markRead});

  factory UnreadsCalls.of(MiscordClient client) => UnreadsCalls(
    load: client.unreads,
    markRead: (rooms) => client.markRoomsRead(roomIds: rooms),
  );

  final Future<List<UnreadRoom>> Function() load;
  final Future<void> Function(List<String> rooms) markRead;
}

/// Every unread message across channels and DMs in one scroll, grouped by
/// where it is, the room with the newest first (Slack's Unreads). Each
/// room can be marked read, or all of them.
class UnreadsView extends StatefulWidget {
  const UnreadsView({
    super.key,
    required this.calls,
    required this.place,
    required this.onOpen,
    required this.onOpenRoom,
    this.refreshKey,
    this.onBack,
  });

  final UnreadsCalls calls;
  final MentionPlace Function(UnreadRoom room) place;

  /// A message tapped: open its room there.
  final ValueChanged<MessageNotification> onOpen;

  /// A room's name tapped, or one marked unread with nothing in it.
  final ValueChanged<String> onOpenRoom;

  /// Changes when rooms may have been read or written in.
  final Object? refreshKey;
  final VoidCallback? onBack;

  @override
  State<UnreadsView> createState() => _UnreadsViewState();
}

class _UnreadsViewState extends State<UnreadsView> {
  List<UnreadRoom>? _rooms;
  Object? _error;

  /// Rooms being marked read, hidden meanwhile so the list doesn't wait.
  final _marking = <String>{};
  Timer? _again;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(UnreadsView old) {
    super.didUpdateWidget(old);
    if (old.refreshKey != widget.refreshKey) {
      // Syncs come in bursts; once they settle is enough.
      _again?.cancel();
      _again = Timer(const Duration(milliseconds: 600), _load);
    }
  }

  @override
  void dispose() {
    _again?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rooms = await widget.calls.load();
      if (mounted) {
        setState(() {
          _rooms = rooms;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  List<UnreadRoom> get _shown => [
    for (final r in _rooms ?? const <UnreadRoom>[])
      if (!_marking.contains(r.roomId)) r,
  ];

  Future<void> _markRead(List<String> rooms) async {
    if (rooms.isEmpty) return;
    setState(() => _marking.addAll(rooms));
    try {
      await widget.calls.markRead(rooms);
      if (!mounted) return;
      setState(() {
        _rooms = [...?_rooms]..removeWhere((r) => rooms.contains(r.roomId));
        _marking.removeAll(rooms);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _marking.removeAll(rooms));
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text('Couldn\'t mark read: ${errorText(e)}')));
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
            name: 'Unreads',
            icon: unreadsIcon,
            subtitle: shown.isEmpty
                ? 'Everywhere'
                : '${shown.length} ${shown.length == 1 ? 'conversation' : 'conversations'}',
            onBack: widget.onBack,
            actions: [
              IconButton(
                tooltip: 'Mark all read',
                onPressed: shown.isEmpty ? null : () => _markRead([for (final r in shown) r.roomId]),
                icon: Icon(Icons.done_all_rounded, size: 22, color: c.textMuted),
              ),
            ],
          ),
          Expanded(child: _body(shown)),
        ],
      ),
    );
  }

  Widget _body(List<UnreadRoom> shown) {
    final c = context.colors;
    if (_rooms == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: Text('Couldn\'t load unreads: ${errorText(_error!)}', style: TextStyle(color: c.textMuted)),
            );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          if (shown.isEmpty) const _CaughtUp(),
          for (final r in shown)
            _RoomGroup(
              key: ValueKey(r.roomId),
              room: r,
              place: widget.place(r),
              onOpen: widget.onOpen,
              onOpenRoom: () => widget.onOpenRoom(r.roomId),
              onMarkRead: () => _markRead([r.roomId]),
            ),
        ],
      ),
    );
  }
}

class _CaughtUp extends StatelessWidget {
  const _CaughtUp();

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
            child: Icon(Icons.done_all_rounded, size: 36, color: c.textFaint),
          ),
          const SizedBox(height: 16),
          Text(
            'You\'re all caught up',
            style: TextStyle(color: c.text, fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            'New messages in your channels and DMs show up here until you\'ve read them. Muted ones stay out.',
            textAlign: TextAlign.center,
            style: TextStyle(color: c.textMuted, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

/// One room's unread messages under its name, oldest first.
class _RoomGroup extends StatelessWidget {
  const _RoomGroup({
    super.key,
    required this.room,
    required this.place,
    required this.onOpen,
    required this.onOpenRoom,
    required this.onMarkRead,
  });

  final UnreadRoom room;
  final MentionPlace place;
  final ValueChanged<MessageNotification> onOpen;
  final VoidCallback onOpenRoom;
  final VoidCallback onMarkRead;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final messages = room.messages;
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
            onTap: messages.isEmpty ? onOpenRoom : () => onOpen(messages.first),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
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
                        if (place.server case final server?) ...[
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
                  TextButton.icon(
                    onPressed: onMarkRead,
                    style: TextButton.styleFrom(
                      foregroundColor: c.textMuted,
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.done_rounded, size: 16),
                    label: const Text(
                      'Mark read',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: c.border),
          if (messages.isEmpty)
            InkWell(
              onTap: onOpenRoom,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text('Marked unread', style: TextStyle(color: c.textMuted, fontSize: 13.5)),
              ),
            ),
          if (room.more && messages.isNotEmpty)
            InkWell(
              onTap: () => onOpen(messages.first),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Text(
                  'Earlier unread messages are in the channel',
                  style: TextStyle(color: c.textMuted, fontSize: 12.5, fontStyle: FontStyle.italic),
                ),
              ),
            ),
          for (final (i, m) in messages.indexed)
            _MessageRow(
              key: ValueKey(m.eventId ?? m.timestamp),
              message: m,
              // Consecutive messages from one person share their name.
              grouped:
                  i > 0 &&
                  messages[i - 1].senderId == m.senderId &&
                  (m.timestamp - messages[i - 1].timestamp).toInt() < 7 * 60 * 1000,
              onOpen: () => onOpen(m),
            ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

class _MessageRow extends StatefulWidget {
  const _MessageRow({super.key, required this.message, required this.grouped, required this.onOpen});

  final MessageNotification message;
  final bool grouped;
  final VoidCallback onOpen;

  @override
  State<_MessageRow> createState() => _MessageRowState();
}

class _MessageRowState extends State<_MessageRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final m = widget.message;
    final body = Text(
      m.body,
      maxLines: 6,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: c.text, fontSize: 15, height: 1.35),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: InkWell(
        onTap: widget.onOpen,
        child: Container(
          color: _hover ? c.hover : null,
          padding: EdgeInsets.fromLTRB(12, widget.grouped ? 2 : 8, 12, 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 36,
                child: widget.grouped
                    ? null
                    : Playing(
                        play: _hover,
                        child: Avatar(userId: m.senderId, name: m.senderName, mxc: m.senderAvatar, size: 36),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: widget.grouped
                    ? body
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  m.senderName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: userColor(m.senderId),
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              FlairTag(userId: m.senderId, size: 10),
                              const SizedBox(width: 8),
                              Text(
                                formatStamp(context, m.timestamp),
                                style: TextStyle(color: c.textFaint, fontSize: 12),
                              ),
                              if (m.threadRoot != null) ...[
                                const SizedBox(width: 8),
                                Icon(threadIcon, size: 14, color: c.textFaint),
                                const SizedBox(width: 3),
                                Text('in a thread', style: TextStyle(color: c.textFaint, fontSize: 12)),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          body,
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
