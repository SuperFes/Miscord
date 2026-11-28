import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../links.dart';
import '../rust/api/timeline_types.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'message_tile.dart';
import 'timeline_controller.dart';

class MessageList extends StatefulWidget {
  const MessageList({
    super.key,
    required this.controller,
    required this.roomName,
    required this.onError,
    required this.resolveRoom,
    this.memberOf,
    this.onMatrixLink,
  });

  final TimelineController controller;
  final String roomName;
  final ValueChanged<String> onError;
  final String? Function(String roomId) resolveRoom;
  final Member? Function(String userId)? memberOf;
  final bool Function(MatrixLink link)? onMatrixLink;

  @override
  State<MessageList> createState() => _MessageListState();
}

class _MessageListState extends State<MessageList> {
  final _scroll = ScrollController();
  Timer? _readTimer;

  TimelineController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _c.addListener(_onChange);
    _onChange();
  }

  @override
  void didUpdateWidget(MessageList old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onChange);
      widget.controller.addListener(_onChange);
      _onChange();
    }
  }

  @override
  void dispose() {
    _readTimer?.cancel();
    _c.removeListener(_onChange);
    _scroll.dispose();
    super.dispose();
  }

  bool get _atBottom => !_scroll.hasClients || _scroll.offset < 48;

  void _onScroll() {
    // The list is reversed: the oldest messages sit at the max extent.
    if (_scroll.position.extentAfter < 600) _guard(_c.loadOlder);
    if (_atBottom) _scheduleRead();
  }

  void _onChange() {
    // Not enough history to fill the screen yet: keep loading.
    if (_c.entries.length < 30 && !_c.reachedStart && !_c.paginationFailed) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _guard(_c.loadOlder));
    }
    if (_atBottom) _scheduleRead();
  }

  void _scheduleRead() {
    _readTimer?.cancel();
    _readTimer = Timer(const Duration(milliseconds: 800), () => _guard(_c.timeline.markRead));
  }

  Future<void> _guard(Future<Object?> Function() f) async {
    try {
      await f();
    } catch (e) {
      widget.onError('$e');
    }
  }

  MessageActions get _actions => MessageActions(
    onReact: (e, key) => _guard(() => _c.timeline.toggleReaction(item: e.id, key: key)),
    onReply: _c.replyTo,
    onEdit: _c.edit,
    onDelete: (e) => _guard(() => _c.timeline.redact(item: e.id)),
    onNeedReply: (id) => _guard(() => _c.timeline.fetchReply(eventId: id)),
    roomName: widget.resolveRoom,
    memberOf: widget.memberOf,
    onMatrixLink: widget.onMatrixLink,
    linkPreviews: _c.previewsAllowed,
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final entries = _c.entries;
        return ListView.builder(
          controller: _scroll,
          reverse: true,
          padding: const EdgeInsets.only(bottom: 16),
          itemCount: entries.length + 1,
          itemBuilder: (context, i) {
            if (i == entries.length) {
              return _c.reachedStart
                  ? const SizedBox(height: 8)
                  : Padding(
                      padding: const EdgeInsets.all(16),
                      child: Center(
                        child: SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: c.textFaint),
                        ),
                      ),
                    );
            }
            final index = entries.length - 1 - i;
            final entry = entries[index];
            final previous = index > 0 ? entries[index - 1] : null;
            return switch (entry) {
              TimelineEntry_Event(:final field0) => MessageTile(
                key: ValueKey(field0.id),
                event: field0,
                grouped: continuesGroup(previous, entry),
                actions: _actions,
              ),
              TimelineEntry_DateDivider(:final timestampMs) => _DateDivider(timestampMs: timestampMs),
              TimelineEntry_ReadMarker() => const _NewMarker(),
              TimelineEntry_TimelineStart() => _RoomStart(name: widget.roomName),
              TimelineEntry_Other() => const SizedBox.shrink(),
            };
          },
        );
      },
    );
  }
}

class _DateDivider extends StatelessWidget {
  const _DateDivider({required this.timestampMs});

  final BigInt timestampMs;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final date = DateTime.fromMillisecondsSinceEpoch(timestampMs.toInt());
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Row(
        children: [
          Expanded(child: Divider(color: c.elevated, height: 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              MaterialLocalizations.of(context).formatFullDate(date),
              style: TextStyle(color: c.textFaint, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(child: Divider(color: c.elevated, height: 1)),
        ],
      ),
    );
  }
}

/// Discord's red "NEW" line at the first unread message.
class _NewMarker extends StatelessWidget {
  const _NewMarker();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          Expanded(child: Divider(color: c.mention, height: 1)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(color: c.mention, borderRadius: BorderRadius.circular(4)),
            child: const Text(
              'NEW',
              style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoomStart extends StatelessWidget {
  const _RoomStart({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 32, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: c.elevated, shape: BoxShape.circle),
            child: Icon(Icons.tag_rounded, size: 40, color: c.text),
          ),
          const SizedBox(height: 12),
          Text(
            'Welcome to #$name!',
            style: TextStyle(color: c.text, fontSize: 28, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text('This is the start of the #$name channel.', style: TextStyle(color: c.textMuted)),
        ],
      ),
    );
  }
}
