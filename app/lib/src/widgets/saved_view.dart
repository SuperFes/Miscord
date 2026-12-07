import 'package:material_ui/material_ui.dart';

import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../saved.dart';
import '../theme.dart';
import '../timeline/message_tile.dart' show formatStamp;
import '../timeline/room_view.dart' show RoomHeader;
import '../timeline/send_later.dart' show formatSendAt, pickSendTime;
import 'avatar.dart';
import '../errors.dart';

const savedIcon = Icons.bookmark_rounded;

/// Messages saved for later, newest saved first, with their reminders:
/// tapping one opens it where it was.
class SavedView extends StatefulWidget {
  const SavedView({
    super.key,
    required this.client,
    required this.saved,
    required this.placeName,
    required this.onOpen,
    this.onBack,
  });

  final MiscordClient client;
  final SavedMessages saved;

  /// Where a message is, for its line: "#general · Server", or a DM's name.
  final String Function(String roomId, MessageNotification? message) placeName;
  final ValueChanged<MessageNotification> onOpen;
  final VoidCallback? onBack;

  @override
  State<SavedView> createState() => _SavedViewState();
}

class _SavedViewState extends State<SavedView> {
  /// What each saved message says, by event ID; null for one that can't
  /// be found or read.
  final Map<String, MessageNotification?> _messages = {};
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    widget.saved.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.saved.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final missing = [
      for (final i in widget.saved.items)
        if (!_messages.containsKey(i.eventId)) i,
    ];
    if (missing.isEmpty) {
      if (mounted) setState(() {});
      return;
    }
    setState(() => _loading = true);
    final found = await widget.client.describeMessages(
      ids: [for (final i in missing) MessageRef(roomId: i.roomId, eventId: i.eventId)],
    );
    if (!mounted) return;
    setState(() {
      for (var n = 0; n < missing.length; n++) {
        _messages[missing[n].eventId] = found[n];
      }
      _loading = false;
    });
  }

  Future<void> _remind(SavedItem item) async {
    final at = await pickSendTime(context, title: 'Remind me', initial: item.remindAt);
    if (at == null) return;
    await _guard(() => widget.saved.setReminder(item.roomId, item.eventId, at));
  }

  Future<void> _guard(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text('Couldn\'t save that: ${errorText(e)}')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final items = widget.saved.items;
    return Container(
      color: c.chatFill,
      child: Column(
        children: [
          RoomHeader(name: 'Saved', icon: savedIcon, subtitle: 'On all your devices', onBack: widget.onBack),
          Expanded(
            child: items.isEmpty
                ? const _Empty()
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final item = items[i];
                      final m = _messages[item.eventId];
                      return _SavedRow(
                        item: item,
                        message: m,
                        loading: _loading && !_messages.containsKey(item.eventId),
                        place: widget.placeName(item.roomId, m),
                        onOpen: m == null ? null : () => widget.onOpen(m),
                        onRemind: () => _remind(item),
                        onClearReminder: () => _guard(() => widget.saved.setReminder(item.roomId, item.eventId, null)),
                        onRemove: () => _guard(() => widget.saved.unsave(item.eventId)),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: c.panel, shape: BoxShape.circle),
              child: Icon(Icons.bookmark_border_rounded, size: 36, color: c.textFaint),
            ),
            const SizedBox(height: 16),
            Text(
              'Nothing saved yet',
              style: TextStyle(color: c.text, fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'Save a message from its menu to find it here on any of your devices, '
              'or have Miscord remind you of it later.',
              textAlign: TextAlign.center,
              style: TextStyle(color: c.textMuted, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}

class _SavedRow extends StatelessWidget {
  const _SavedRow({
    required this.item,
    required this.message,
    required this.loading,
    required this.place,
    required this.onOpen,
    required this.onRemind,
    required this.onClearReminder,
    required this.onRemove,
  });

  final SavedItem item;
  final MessageNotification? message;
  final bool loading;
  final String place;
  final VoidCallback? onOpen;
  final VoidCallback onRemind;
  final VoidCallback onClearReminder;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final m = message;
    return Material(
      color: c.panel,
      shape: context.shapes.surface().copyWith(side: BorderSide(color: c.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (m != null)
                Avatar(userId: m.senderId, name: m.senderName, mxc: m.senderAvatar, size: 36)
              else
                SizedBox.square(dimension: 36, child: Icon(Icons.bookmark_rounded, color: c.textFaint)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place,
                      style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    if (m != null)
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
                        ],
                      ),
                    Text(
                      m?.body ??
                          (loading ? 'Loading…' : 'This message can\'t be found: deleted, or in a room you left.'),
                      maxLines: 6,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: m == null ? c.textFaint : c.text,
                        fontStyle: m == null ? FontStyle.italic : null,
                        fontSize: 15,
                        height: 1.35,
                      ),
                    ),
                    if (item.remindAt case final at?)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: InputChip(
                          avatar: Icon(Icons.alarm_rounded, size: 16, color: c.accent),
                          label: Text('Reminds you ${formatSendAt(context, at)}'),
                          labelStyle: TextStyle(color: c.text, fontSize: 12.5),
                          backgroundColor: c.elevated,
                          side: BorderSide.none,
                          onPressed: onRemind,
                          onDeleted: onClearReminder,
                          deleteButtonTooltipMessage: 'No reminder',
                          deleteIconColor: c.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
              Column(
                children: [
                  IconButton(
                    tooltip: item.remindAt == null ? 'Remind me' : 'Change the reminder',
                    visualDensity: VisualDensity.compact,
                    onPressed: onRemind,
                    icon: Icon(Icons.alarm_add_rounded, size: 20, color: c.textMuted),
                  ),
                  IconButton(
                    tooltip: 'Remove from saved',
                    visualDensity: VisualDensity.compact,
                    onPressed: onRemove,
                    icon: Icon(Icons.bookmark_remove_rounded, size: 20, color: c.textMuted),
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
