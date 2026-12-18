import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../l10n.dart';
import '../rust/api/types.dart';
import '../theme.dart';

/// Where another server's announcement channel is followed into, as
/// Discord's "Follow": one of the servers we run and a channel there. Each
/// new announcement is reposted there by the server's Workflows bot.
class FollowChannelDialog extends StatefulWidget {
  const FollowChannelDialog({super.key, required this.source, required this.servers, required this.onFollow});

  /// The followed channel, as its reposts will name it: "Game Night #news".
  final String source;

  /// Servers we may manage, the followed channel's own left out.
  final List<Server> servers;

  final Future<void> Function(String serverId, String roomId) onFollow;

  @override
  State<FollowChannelDialog> createState() => _FollowChannelDialogState();
}

/// The text channels of [server] we're in, which a follow can post in.
List<Channel> followTargets(Server server) => [
  for (final ch in [...server.channels, ...server.categories.expand((c) => c.channels)])
    if (ch.joined && ch.kind == ChannelKind.text) ch,
];

class _FollowChannelDialogState extends State<FollowChannelDialog> {
  late Server? _server = widget.servers.firstOrNull;
  late String? _room = _first(_server);
  bool _busy = false;
  String? _error;

  String? _first(Server? s) {
    if (s == null) return null;
    final targets = followTargets(s);
    // Its own announcements channel is the likeliest home for others'.
    return (targets.where((c) => c.announcement).firstOrNull ?? targets.firstOrNull)?.roomId;
  }

  Future<void> _follow() async {
    final server = _server, room = _room;
    if (server == null || room == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onFollow(server.spaceId, room);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
      }
    }
  }

  InputDecoration _box(String label) => InputDecoration(
    labelText: label,
    filled: true,
    fillColor: context.colors.panel,
    isDense: true,
    border: const OutlineInputBorder(),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final targets = _server == null ? const <Channel>[] : followTargets(_server!);
    return AlertDialog(
      backgroundColor: c.sidebar,
      title: Text(context.l.followChannelTitle(widget.source)),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.l.followChannelExplained, style: TextStyle(color: c.textMuted)),
            const SizedBox(height: 16),
            if (widget.servers.isEmpty)
              Text(context.l.followChannelNoServers, style: TextStyle(color: c.textMuted))
            else ...[
              DropdownButtonFormField<String>(
                key: const ValueKey('follow-server'),
                initialValue: _server?.spaceId,
                isExpanded: true,
                dropdownColor: c.elevated,
                decoration: _box(context.l.followChannelServer),
                items: [
                  for (final s in widget.servers)
                    DropdownMenuItem(
                      value: s.spaceId,
                      child: Text(s.name ?? s.spaceId, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: _busy
                    ? null
                    : (id) => setState(() {
                        _server = widget.servers.firstWhere((s) => s.spaceId == id);
                        _room = _first(_server);
                      }),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                // A new list for each server: the old pick isn't in it.
                key: ValueKey('follow-channel-${_server?.spaceId}'),
                initialValue: _room,
                isExpanded: true,
                dropdownColor: c.elevated,
                decoration: _box(context.l.followChannelPostIn),
                items: [
                  for (final ch in targets)
                    DropdownMenuItem(
                      value: ch.roomId,
                      child: Text('#${ch.name ?? 'channel'}', overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: _busy ? null : (id) => setState(() => _room = id),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: c.mention, fontSize: 13)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(context.l.cancel)),
        FilledButton(
          key: const ValueKey('follow-confirm'),
          onPressed: _busy || _room == null ? null : _follow,
          child: Text(context.l.follow),
        ),
      ],
    );
  }
}
