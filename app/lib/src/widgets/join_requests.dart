import 'package:material_ui/material_ui.dart';

import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'avatar.dart';
import 'new_message_dialog.dart' show PersonRow;
import 'server_setup.dart' show SetupDialog;
import '../errors.dart';
import '../l10n.dart';

/// People asking to join [server], each let in or turned away.
Future<void> showJoinRequestsDialog(BuildContext context, MiscordClient client, Server server) => showDialog<void>(
  context: context,
  builder: (_) => JoinRequestsDialog(client: client, server: server),
);

class JoinRequestsDialog extends StatefulWidget {
  const JoinRequestsDialog({super.key, required this.client, required this.server});

  final MiscordClient client;
  final Server server;

  @override
  State<JoinRequestsDialog> createState() => _JoinRequestsDialogState();
}

class _JoinRequestsDialogState extends State<JoinRequestsDialog> {
  List<JoinRequest>? _requests;
  Object? _error;

  /// Requests being answered, and those that couldn't be, with why.
  final _answering = <String>{};
  final _failed = <String, String>{};

  @override
  void initState() {
    super.initState();
    widget.client
        .joinRequests(serverId: widget.server.spaceId)
        .then(
          (r) {
            if (mounted) setState(() => _requests = r);
          },
          onError: (Object e) {
            if (mounted) setState(() => _error = e);
          },
        );
  }

  Future<void> _answer(JoinRequest r, bool accept) async {
    setState(() {
      _answering.add(r.userId);
      _failed.remove(r.userId);
    });
    try {
      await widget.client.answerJoinRequest(serverId: widget.server.spaceId, userId: r.userId, accept: accept);
      if (mounted) setState(() => _requests?.remove(r));
    } catch (e) {
      if (mounted) setState(() => _failed[r.userId] = errorText(e));
    } finally {
      if (mounted) setState(() => _answering.remove(r.userId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final requests = _requests;
    final Widget body;
    if (_error != null) {
      body = Text('Couldn\'t load the requests: $_error', style: TextStyle(color: c.textMuted));
    } else if (requests == null) {
      body = const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (requests.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          context.l.nobodyIsAskingToJoinRight,
          textAlign: TextAlign.center,
          style: TextStyle(color: c.textFaint, fontSize: 13),
        ),
      );
    } else {
      body = ListView(shrinkWrap: true, children: [for (final r in requests) _row(c, r)]);
    }
    return SetupDialog(
      title: 'Requests to join ${widget.server.name ?? 'the server'}',
      body: body,
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.done))],
    );
  }

  Widget _row(MiscordColors c, JoinRequest r) {
    final failed = _failed[r.userId];
    final Widget buttons = _answering.contains(r.userId)
        ? const SizedBox(
            width: 80,
            child: Center(child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: context.l.turnAway,
                onPressed: () => _answer(r, false),
                icon: Icon(Icons.close_rounded, color: c.mention),
              ),
              IconButton(
                tooltip: context.l.letIn,
                onPressed: () => _answer(r, true),
                icon: Icon(Icons.check_rounded, color: c.online),
              ),
            ],
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PersonRow(
          profile: Profile(userId: r.userId, displayName: r.name, avatarUrl: r.avatarUrl),
          name: displayName(r.userId, r.name),
          trailing: failed == null ? buttons : Tooltip(message: failed, child: buttons),
        ),
        if (r.reason case final reason? when reason.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(50, 0, 8, 8),
            child: Text(
              '“${reason.trim()}”',
              style: TextStyle(color: c.textMuted, fontStyle: FontStyle.italic),
            ),
          ),
      ],
    );
  }
}
