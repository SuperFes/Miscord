import 'package:material_ui/material_ui.dart';

import '../links.dart';
import '../rust/api/client.dart';
import '../rust/api/timeline_types.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../widgets/roles.dart';
import 'composer.dart';
import 'message_list.dart';
import 'timeline_controller.dart';
import 'typing.dart';
import 'uploads.dart';

/// Below this width the member list opens as a sheet instead of a column.
const _memberColumnMinWidth = 900.0;

/// A room's conversation: header, messages, composer and member list.
class RoomView extends StatefulWidget {
  const RoomView({
    super.key,
    required this.client,
    required this.roomId,
    required this.name,
    required this.voice,
    required this.kind,
    required this.resolveRoom,
    this.topic,
    this.serverId,
    this.channels = const [],
    this.onMatrixLink,
    this.onBack,
    this.onMessage,
    this.direct = false,
    this.group = false,
  });

  final MiscordClient client;
  final String roomId;
  final String name;
  final String? topic;
  final bool voice;
  final TimelineKind kind;

  /// The server this room belongs to, whose roles name the member groups.
  final String? serverId;
  final String? Function(String roomId) resolveRoom;

  /// The server's channels, for `#` suggestions.
  final List<Channel> channels;

  /// Opens a room a message links to; false if it isn't one we know.
  final bool Function(MatrixLink link)? onMatrixLink;
  final VoidCallback? onBack;

  /// Opens a DM with someone from the member list.
  final ValueChanged<Member>? onMessage;

  /// A DM, and whether it's a group one.
  final bool direct;
  final bool group;

  /// One-to-one DMs start without the member list; there's only the two of you.
  bool get _oneToOne => direct && !group;

  bool get _activity => kind == TimelineKind.serverActivity;

  @override
  State<RoomView> createState() => _RoomViewState();
}

class _RoomViewState extends State<RoomView> {
  TimelineController? _controller;
  Object? _error;
  List<MemberGroup>? _members;
  Map<String, Member> _memberById = const {};
  bool _membersInRooms = true;
  bool _membersInDms = false;

  bool get _showMembers => widget._oneToOne ? _membersInDms : _membersInRooms;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void didUpdateWidget(RoomView old) {
    super.didUpdateWidget(old);
    if (old.roomId != widget.roomId || old.kind != widget.kind) _open();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final roomId = widget.roomId;
    _controller?.dispose();
    setState(() {
      _controller = null;
      _error = null;
      _members = null;
      _memberById = const {};
    });
    _loadMembers(roomId);
    try {
      final timeline = await widget.client.openTimeline(roomId: roomId, kind: widget.kind);
      // The user switched rooms while this one was opening.
      if (!mounted || widget.roomId != roomId) {
        timeline.dispose();
        return;
      }
      setState(() => _controller = TimelineController(timeline));
    } catch (e) {
      if (mounted && widget.roomId == roomId) setState(() => _error = e);
    }
  }

  Future<void> _loadMembers(String roomId) async {
    try {
      final groups = await widget.client.members(roomId: roomId, serverId: widget.serverId);
      if (!mounted || widget.roomId != roomId) return;
      setState(() {
        _members = groups;
        _memberById = {
          for (final g in groups)
            for (final m in g.members) m.userId: m,
        };
      });
    } catch (e) {
      debugPrint('members of $roomId: $e');
      if (mounted && widget.roomId == roomId) setState(() => _members = const []);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _toggleMembers(bool column) {
    if (column) {
      setState(() {
        if (widget._oneToOne) {
          _membersInDms = !_membersInDms;
        } else {
          _membersInRooms = !_membersInRooms;
        }
      });
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: MemberList(
          groups: _members,
          fill: true,
          me: widget.client.userId(),
          onMessage: widget.onMessage == null
              ? null
              : (m) {
                  Navigator.pop(context);
                  widget.onMessage!(m);
                },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final controller = _controller;
    return LayoutBuilder(
      builder: (context, constraints) {
        final column = constraints.maxWidth >= _memberColumnMinWidth;
        final membersOpen = column && _showMembers;
        return Container(
          color: c.chat,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              RoomHeader(
                name: widget.name,
                icon: widget._activity
                    ? Icons.notifications_none_rounded
                    : widget.voice
                    ? Icons.volume_up_rounded
                    : widget.group
                    ? Icons.group_rounded
                    : widget.direct
                    ? Icons.alternate_email_rounded
                    : null,
                subtitle: widget._activity
                    ? 'Joins, renames and server changes, once instead of in every channel'
                    : widget.topic,
                membersOpen: membersOpen,
                onToggleMembers: () => _toggleMembers(column),
                onBack: widget.onBack,
              ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: UploadDropTarget(
                        roomName: widget.name,
                        enabled: controller != null && !widget._activity,
                        onFiles: (files) => controller?.attach(files),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: switch ((controller, _error)) {
                                (_, final Object error) => Center(
                                  child: Text('Couldn\'t open this room: $error', style: TextStyle(color: c.textMuted)),
                                ),
                                (null, _) => const Center(child: CircularProgressIndicator()),
                                (final TimelineController controller, _) => MessageList(
                                  key: ValueKey((widget.roomId, widget.kind)),
                                  controller: controller,
                                  roomName: widget.name,
                                  onError: _toast,
                                  resolveRoom: widget.resolveRoom,
                                  memberOf: (userId) => _memberById[userId],
                                  onMatrixLink: widget.onMatrixLink,
                                  memoryKey: '${widget.roomId}/${widget.kind.name}',
                                ),
                              },
                            ),
                            if (controller != null && !widget._activity) ...[
                              Composer(
                                key: ValueKey(widget.roomId),
                                controller: controller,
                                roomName: widget.name,
                                roomPrefix: widget.direct ? (widget.group ? '' : '@') : '#',
                                onError: _toast,
                                members: _memberById.values.toList(),
                                channels: widget.channels,
                              ),
                              TypingIndicator(controller: controller, memberOf: (userId) => _memberById[userId]),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (membersOpen)
                      MemberList(groups: _members, me: widget.client.userId(), onMessage: widget.onMessage),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class RoomHeader extends StatelessWidget {
  const RoomHeader({
    super.key,
    required this.name,
    this.icon,
    this.subtitle,
    this.onBack,
    this.membersOpen = false,
    this.onToggleMembers,
  });

  final String? name;

  /// Defaults to the text-channel hash.
  final IconData? icon;

  /// The channel topic, or a description of the view.
  final String? subtitle;
  final VoidCallback? onBack;
  final bool membersOpen;
  final VoidCallback? onToggleMembers;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final name = this.name;
    final subtitle = this.subtitle?.replaceAll('\n', ' ').trim();
    return Container(
      height: 48,
      padding: EdgeInsets.only(left: onBack == null ? 16 : 4, right: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          if (onBack != null)
            IconButton(
              onPressed: onBack,
              icon: Icon(Icons.arrow_back_rounded, color: c.textMuted),
            ),
          if (name != null) ...[
            Icon(icon ?? Icons.tag_rounded, color: c.textFaint, size: 22),
            const SizedBox(width: 6),
            Flexible(
              flex: 0,
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 16),
              ),
            ),
            if (subtitle != null && subtitle.isNotEmpty) ...[
              Container(
                width: 4,
                height: 4,
                margin: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(color: c.textFaint, shape: BoxShape.circle),
              ),
              Expanded(
                child: Tooltip(
                  message: subtitle,
                  waitDuration: const Duration(milliseconds: 600),
                  child: Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.textMuted, fontSize: 14),
                  ),
                ),
              ),
            ] else
              const Spacer(),
            if (onToggleMembers != null)
              IconButton(
                tooltip: membersOpen ? 'Hide member list' : 'Show member list',
                onPressed: onToggleMembers,
                icon: Icon(Icons.people_alt_rounded, size: 22, color: membersOpen ? c.text : c.textMuted),
              ),
          ],
        ],
      ),
    );
  }
}
