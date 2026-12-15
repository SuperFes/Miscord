import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../links.dart';
import '../rust/api/client.dart';
import '../rust/api/timeline.dart';
import '../rust/api/timeline_types.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'message_tile.dart';
import 'threads.dart';
import 'timeline_controller.dart';
import '../l10n.dart';

const pinIcon = Icons.push_pin_outlined;

/// Shown on a message that's pinned, to unpin it.
const unpinIcon = Icons.push_pin;

/// A room's pinned messages, as far as the message menu cares.
class PinActions {
  const PinActions({required this.pinned, this.onPin});

  final Set<String> pinned;

  /// Pins a message, or with false unpins it; null when we may not.
  final void Function(String eventId, bool pin)? onPin;
}

/// The pinned messages of a room, most recently pinned first.
class PinnedPanel extends StatefulWidget {
  const PinnedPanel({
    super.key,
    required this.client,
    required this.roomId,
    required this.roomName,
    required this.kind,
    required this.pins,
    required this.onJump,
    required this.onClose,
    required this.resolveRoom,
    required this.onError,
    this.onUnpin,
    this.memberOf,
    this.onMatrixLink,
    this.onShowProfile,
    this.packs = const [],
  });

  final MiscordClient client;
  final String roomId;
  final String roomName;
  final TimelineKind kind;

  /// The pinned event IDs, in the order they were pinned.
  final List<String> pins;

  /// Shows a message in the channel.
  final ValueChanged<String> onJump;
  final VoidCallback onClose;
  final String? Function(String roomId) resolveRoom;
  final ValueChanged<String> onError;

  /// Unpins a message; null when we may not.
  final ValueChanged<String>? onUnpin;
  final Member? Function(String userId)? memberOf;
  final bool Function(MatrixLink link)? onMatrixLink;
  final void Function(String userId, Offset at)? onShowProfile;
  final List<ImagePack> packs;

  @override
  State<PinnedPanel> createState() => _PinnedPanelState();
}

class _PinnedPanelState extends State<PinnedPanel> {
  RoomTimeline? _timeline;
  StreamSubscription<List<TimelineDiff>>? _sub;
  final List<TimelineEntry> _entries = [];
  Object? _error;

  /// The pinned messages are fetched one by one; this stops the spinner
  /// if some never arrive (deleted, or from before we joined).
  bool _settled = false;
  Timer? _settle;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void didUpdateWidget(PinnedPanel old) {
    super.didUpdateWidget(old);
    if (old.roomId != widget.roomId) _open();
  }

  @override
  void dispose() {
    _close();
    super.dispose();
  }

  void _close() {
    _settle?.cancel();
    _sub?.cancel();
    _timeline?.dispose();
    _sub = null;
    _timeline = null;
  }

  Future<void> _open() async {
    final roomId = widget.roomId;
    _close();
    setState(() {
      _entries.clear();
      _error = null;
      _settled = false;
    });
    _settle = Timer(const Duration(seconds: 8), () {
      if (mounted) setState(() => _settled = true);
    });
    try {
      final timeline = await widget.client.openPinnedTimeline(roomId: roomId, kind: widget.kind);
      if (!mounted || widget.roomId != roomId) {
        timeline.dispose();
        return;
      }
      _timeline = timeline;
      _sub = timeline.watch().listen((diffs) {
        if (!mounted) return;
        setState(() {
          applyDiffs(_entries, diffs);
          if (_events.length >= widget.pins.length) _settled = true;
        });
      });
    } catch (e) {
      if (mounted && widget.roomId == roomId) setState(() => _error = e);
    }
  }

  List<EventEntry> get _events => [
    for (final e in _entries)
      if (e case TimelineEntry_Event(:final field0)) field0,
  ];

  String? _idOf(EventEntry e) => switch (e.id) {
    ItemId_Event(:final field0) => field0,
    ItemId_Transaction() => null,
  };

  Future<void> _guard(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      // Run for a timeline closed meanwhile, as the room reopened: the new
      // one does it again.
      if (isClosedHandle(e)) return debugPrint('on a closed timeline: $e');
      widget.onError(errorText(e));
    }
  }

  MessageActions _actions(RoomTimeline timeline) => MessageActions(
    onReact: (e, key) => _guard(() => timeline.toggleReaction(item: e.id, key: key)),
    onReply: (_) {},
    onEdit: (_) {},
    onDelete: (_) {},
    onNeedReply: (id) => _guard(() => timeline.fetchReply(eventId: id)),
    roomName: widget.resolveRoom,
    memberOf: widget.memberOf,
    onMatrixLink: widget.onMatrixLink,
    onShowEvent: widget.onJump,
    onShowProfile: widget.onShowProfile,
    packs: widget.packs,
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // Pinned since this opened, or unpinned: only what's pinned now, newest pin first.
    final order = {for (final (i, id) in widget.pins.indexed) id: i};
    final events = _events.where((e) => order.containsKey(_idOf(e))).toList()
      ..sort((a, b) => order[_idOf(b)]!.compareTo(order[_idOf(a)]!));
    final timeline = _timeline;
    final Widget body;
    if (widget.pins.isEmpty) {
      body = _Empty(icon: pinIcon, title: context.l.noPinnedMessages, text: context.l.pinAMessageFromItsMenu);
    } else if (_error != null && events.isEmpty) {
      body = _Empty(icon: Icons.error_outline_rounded, title: context.l.couldntLoadPinnedMessages, text: '$_error');
    } else if (events.isEmpty && !_settled || timeline == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (events.isEmpty) {
      body = _Empty(
        icon: pinIcon,
        title: context.l.pinnedMessagesUnavailable,
        text: context.l.theyMayHaveBeenDeletedOr,
      );
    } else {
      final actions = _actions(timeline);
      body = ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: events.length,
        itemBuilder: (context, i) {
          final e = events[i];
          final id = _idOf(e)!;
          return _PinnedCard(
            key: ValueKey(id),
            event: e,
            actions: actions,
            onJump: () => widget.onJump(id),
            onUnpin: switch (widget.onUnpin) {
              final unpin? => () => unpin(id),
              null => null,
            },
          );
        },
      );
    }
    return Container(
      color: c.chatFill,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelHeader(
            title: context.l.pinnedMessages,
            subtitle: '#${widget.roomName}',
            icon: pinIcon,
            onClose: widget.onClose,
          ),
          Expanded(child: body),
        ],
      ),
    );
  }
}

class _PinnedCard extends StatelessWidget {
  const _PinnedCard({super.key, required this.event, required this.actions, required this.onJump, this.onUnpin});

  final EventEntry event;
  final MessageActions actions;
  final VoidCallback onJump;
  final VoidCallback? onUnpin;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Material(
        color: c.panel,
        shape: context.shapes.control(),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: MessageTile(event: event, grouped: false, actions: actions, menu: false),
            ),
            Container(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: c.border)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  if (onUnpin != null)
                    TextButton.icon(
                      onPressed: onUnpin,
                      icon: Icon(unpinIcon, size: 16, color: c.textMuted),
                      label: Text(context.l.unpin, style: TextStyle(color: c.textMuted)),
                    ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: onJump,
                    iconAlignment: IconAlignment.end,
                    icon: Icon(Icons.chevron_right_rounded, size: 18, color: c.textMuted),
                    label: Text(context.l.jump, style: TextStyle(color: c.textMuted)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.title, required this.text});

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: c.textFaint),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 16),
            ),
            const SizedBox(height: 4),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
