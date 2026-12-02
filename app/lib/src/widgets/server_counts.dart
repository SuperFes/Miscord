import 'package:material_ui/material_ui.dart';

import '../presence.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';

/// At most this many of a server's members are followed for its online
/// count, as the core follows no more; past that the count is of those.
const _followedMost = 150;

/// "● 12 online · ● 340 members", as Discord's invites show: how many of a
/// server's members are around, where the homeserver keeps presence, and
/// how many it has.
class ServerCounts extends StatefulWidget {
  const ServerCounts({super.key, required this.client, required this.server, this.color, this.fontSize = 12});

  final MiscordClient client;
  final Server server;

  /// The text's colour; muted text by default.
  final Color? color;
  final double fontSize;

  @override
  State<ServerCounts> createState() => _ServerCountsState();
}

class _ServerCountsState extends State<ServerCounts> {
  List<String> _members = const [];
  PresenceStore? _presence;
  final _key = Object();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final presence = PresenceScope.maybeOf(context);
    if (!identical(presence, _presence)) {
      _presence?.unfollow(_key);
      _presence = presence;
      _follow();
    }
  }

  @override
  void didUpdateWidget(ServerCounts old) {
    super.didUpdateWidget(old);
    if (old.server.spaceId != widget.server.spaceId || old.server.memberCount != widget.server.memberCount) _load();
  }

  Future<void> _load() async {
    final spaceId = widget.server.spaceId;
    try {
      final groups = await widget.client.members(roomId: spaceId, serverId: spaceId);
      if (!mounted || widget.server.spaceId != spaceId) return;
      final ids = <String>{
        for (final g in groups)
          for (final m in g.members) m.userId,
      };
      setState(() => _members = ids.take(_followedMost).toList());
      _follow();
    } catch (e) {
      debugPrint('members of $spaceId: $e');
    }
  }

  void _follow() {
    if (_members.isNotEmpty) _presence?.follow(_key, _members);
  }

  @override
  void dispose() {
    _presence?.unfollow(_key);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final presence = _presence;
    final members = widget.server.memberCount;
    final online = presence == null || !presence.works
        ? null
        : _members.where((id) => (presence.of(id)?.activity ?? Activity.offline) != Activity.offline).length;
    final color = widget.color ?? c.textMuted;
    final style = TextStyle(color: color, fontSize: widget.fontSize, fontWeight: FontWeight.w500);
    Widget dot(Color fill) => Container(
      width: widget.fontSize * 0.65,
      height: widget.fontSize * 0.65,
      margin: const EdgeInsets.only(right: 4),
      decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
    );
    if (members == 0 && online == null) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (online != null) ...[dot(c.online), Text('$online online', style: style), const SizedBox(width: 10)],
        if (members > 0) ...[
          dot(color.withValues(alpha: 0.6)),
          Text('$members ${members == 1 ? 'member' : 'members'}', style: style),
        ],
      ],
    );
  }
}
