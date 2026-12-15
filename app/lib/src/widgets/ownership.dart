/// What only a server's owners may do, from its settings: hand it on, and
/// delete it.
library;

import 'package:material_ui/material_ui.dart';

import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'avatar.dart';
import 'roles.dart' show matchesMember;
import 'server_setup.dart' show SetupDialog;

/// Asks before deleting [name], which needs its name typed, as Discord
/// asks. True to go ahead.
Future<bool> confirmServerDeletion(BuildContext context, {required String name}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _DeleteServerDialog(name: name),
    ) ??
    false;

class _DeleteServerDialog extends StatefulWidget {
  const _DeleteServerDialog({required this.name});

  final String name;

  @override
  State<_DeleteServerDialog> createState() => _DeleteServerDialogState();
}

class _DeleteServerDialogState extends State<_DeleteServerDialog> {
  final _typed = TextEditingController();

  @override
  void initState() {
    super.initState();
    _typed.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  bool get _matches => _typed.text.trim() == widget.name.trim();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SetupDialog(
      title: 'Delete \'${widget.name}\'?',
      subtitle:
          'Everyone is taken out of the server and all its channels, which close for good. Matrix keeps what '
          'was said on each member\'s homeserver, but nobody can get back in. This can\'t be undone.',
      body: TextField(
        controller: _typed,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'Type the server\'s name to confirm'),
        onSubmitted: (_) {
          if (_matches) Navigator.pop(context, true);
        },
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: c.mentionFill, minimumSize: const Size(88, 40)),
          onPressed: _matches ? () => Navigator.pop(context, true) : null,
          child: const Text('Delete server'),
        ),
      ],
    );
  }
}

/// Who to hand [server] on to, and whether to step down: picked from its
/// members, then confirmed. Null when they think better of it.
Future<({String userId, bool stepDown})?> pickNewOwner(
  BuildContext context,
  MiscordClient client, {
  required String serverId,
  required String server,
  required bool creator,
}) => showDialog<({String userId, bool stepDown})>(
  context: context,
  builder: (_) => _HandOverDialog(client: client, serverId: serverId, server: server, creator: creator),
);

class _HandOverDialog extends StatefulWidget {
  const _HandOverDialog({required this.client, required this.serverId, required this.server, required this.creator});

  final MiscordClient client;
  final String serverId;
  final String server;

  /// We created it, and Matrix keeps us above everyone: no stepping down.
  final bool creator;

  @override
  State<_HandOverDialog> createState() => _HandOverDialogState();
}

class _HandOverDialogState extends State<_HandOverDialog> {
  final _search = TextEditingController();
  List<Member>? _members;
  Object? _error;
  Member? _chosen;
  bool _stepDown = true;

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final groups = await widget.client.members(roomId: widget.serverId, serverId: widget.serverId);
      final me = widget.client.userId();
      final members = {
        for (final m in groups.expand((g) => g.members))
          if (m.userId != me) m.userId: m,
      }.values.toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      if (mounted) setState(() => _members = members);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final chosen = _chosen;
    if (chosen != null) {
      return SetupDialog(
        title: 'Hand ${widget.server} to ${chosen.name}?',
        subtitle: widget.creator
            ? '${chosen.name} becomes an owner, with every power over the server, its channels and roles. You '
                  'created it, so Matrix keeps you an owner too.'
            : '${chosen.name} becomes an owner, with every power over the server, its channels and roles, '
                  'including deleting it.',
        body: widget.creator
            ? const SizedBox.shrink()
            : CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _stepDown,
                onChanged: (v) => setState(() => _stepDown = v ?? true),
                title: Text('Step down', style: TextStyle(color: c.text)),
                subtitle: Text(
                  'Keep only what your roles give you. Unticked, you\'re both owners.',
                  style: TextStyle(color: c.textMuted, fontSize: 12),
                ),
              ),
        actions: [
          TextButton(onPressed: () => setState(() => _chosen = null), child: const Text('Back')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c.mentionFill, minimumSize: const Size(88, 40)),
            onPressed: () => Navigator.pop(context, (userId: chosen.userId, stepDown: !widget.creator && _stepDown)),
            child: const Text('Transfer ownership'),
          ),
        ],
      );
    }
    final query = _search.text.trim().toLowerCase();
    final members = _members;
    final found = [...?members?.where((m) => matchesMember(m, query))];
    return SetupDialog(
      title: 'Transfer ownership',
      subtitle: 'Who should own ${widget.server}? They need to be in it.',
      error: _error == null ? null : 'Couldn\'t load the members: $_error',
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _search,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Search members',
              prefixIcon: Icon(Icons.search_rounded, size: 18),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 280,
            child: switch (members) {
              null when _error == null => const Center(child: CircularProgressIndicator()),
              _ when found.isEmpty => Center(
                child: Text(
                  members?.isEmpty ?? true ? 'Nobody else is in the server yet.' : 'Nobody matches.',
                  style: TextStyle(color: c.textMuted),
                ),
              ),
              _ => ListView(
                children: [
                  for (final m in found)
                    ListTile(
                      dense: true,
                      shape: context.shapes.control(),
                      hoverColor: c.hover,
                      leading: Avatar(userId: m.userId, name: m.name, mxc: m.avatarUrl, size: 32),
                      title: Text(m.name, style: TextStyle(color: c.text)),
                      subtitle: Text(m.userId, style: TextStyle(color: c.textMuted, fontSize: 12)),
                      onTap: () => setState(() => _chosen = m),
                    ),
                ],
              ),
            },
          ),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))],
    );
  }
}
