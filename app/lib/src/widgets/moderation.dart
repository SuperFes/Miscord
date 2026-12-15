import 'package:material_ui/material_ui.dart';

import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'avatar.dart';
import 'new_message_dialog.dart' show PersonRow;
import 'server_setup.dart' show SetupDialog;
import '../errors.dart';

/// A kick or ban, confirmed: why ('' for no reason), and how many hours of
/// their messages to delete (0 for none).
typedef Removal = ({String reason, int purgeHours});

/// How far back a kick or ban can delete someone's messages, as Discord
/// offers: hours, and what to call it.
const purgeChoices = [
  (0, 'Don\'t delete any'),
  (1, 'The last hour'),
  (24, 'The last 24 hours'),
  (168, 'The last 7 days'),
];

/// Asks before kicking or banning [name] from [server], with a reason to
/// give and their recent messages to delete. Null when they think better
/// of it.
Future<Removal?> confirmRemoval(
  BuildContext context, {
  required String name,
  required String server,
  required bool ban,
}) => showDialog<Removal>(
  context: context,
  builder: (_) => _RemovalDialog(name: name, server: server, ban: ban),
);

class _RemovalDialog extends StatefulWidget {
  const _RemovalDialog({required this.name, required this.server, required this.ban});

  final String name;
  final String server;
  final bool ban;

  @override
  State<_RemovalDialog> createState() => _RemovalDialogState();
}

class _RemovalDialogState extends State<_RemovalDialog> {
  final _reason = TextEditingController();
  int _purgeHours = 0;

  void _done() => Navigator.pop(context, (reason: _reason.text, purgeHours: _purgeHours));

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ban = widget.ban;
    return SetupDialog(
      title: '${ban ? 'Ban' : 'Kick'} ${widget.name}?',
      subtitle: ban
          ? 'They\'re taken out of ${widget.server} and every channel in it, and can\'t come back until the ban '
                'is lifted.'
          : 'They\'re taken out of ${widget.server} and every channel in it. They can come back if invited, or by '
                'its link.',
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _reason,
            autofocus: true,
            maxLength: 200,
            decoration: const InputDecoration(labelText: 'Reason (optional)', helperText: 'They and the server see it'),
            onSubmitted: (_) => _done(),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _purgeHours,
            dropdownColor: c.panel,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Delete their messages'),
            items: [
              for (final (hours, label) in purgeChoices)
                DropdownMenuItem(
                  value: hours,
                  child: Text(label, style: TextStyle(color: c.text)),
                ),
            ],
            onChanged: (v) => setState(() => _purgeHours = v ?? 0),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: c.mentionFill, minimumSize: const Size(88, 40)),
          onPressed: _done,
          child: Text(ban ? 'Ban' : 'Kick'),
        ),
      ],
    );
  }
}

/// How long a timeout can be, as Discord offers: minutes, and what to call it.
const timeoutChoices = [
  (1, '60 seconds'),
  (5, '5 minutes'),
  (10, '10 minutes'),
  (60, '1 hour'),
  (1440, '1 day'),
  (10080, '1 week'),
];

/// A timeout, confirmed: for how long, and why ('' for no reason).
typedef TimeoutChoice = ({int minutes, String reason});

/// Asks how long to time [name] out for, and why. Null when they think
/// better of it.
Future<TimeoutChoice?> confirmTimeout(BuildContext context, {required String name}) => showDialog<TimeoutChoice>(
  context: context,
  builder: (_) => _TimeoutDialog(name: name),
);

class _TimeoutDialog extends StatefulWidget {
  const _TimeoutDialog({required this.name});

  final String name;

  @override
  State<_TimeoutDialog> createState() => _TimeoutDialogState();
}

class _TimeoutDialogState extends State<_TimeoutDialog> {
  final _reason = TextEditingController();
  int _minutes = 10;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _done() => Navigator.pop(context, (minutes: _minutes, reason: _reason.text));

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SetupDialog(
      title: 'Timeout ${widget.name}?',
      subtitle:
          'They can read but can\'t post, react or join voice anywhere in the server until it ends. It ends by '
          'itself once someone who can manage roles has Miscord open.',
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (minutes, label) in timeoutChoices)
                ChoiceChip(
                  label: Text(label),
                  selected: _minutes == minutes,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _minutes = minutes),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _reason,
            maxLength: 200,
            decoration: const InputDecoration(labelText: 'Reason (optional)', helperText: 'The audit log keeps it'),
            onSubmitted: (_) => _done(),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: c.mentionFill, minimumSize: const Size(88, 40)),
          onPressed: _done,
          child: const Text('Timeout'),
        ),
      ],
    );
  }
}

/// Asks before deleting a message [name] sent, with a reason to give. The
/// reason ('' for none), or null when they think better of it.
Future<String?> confirmMessageDeletion(BuildContext context, {required String name}) => showDialog<String>(
  context: context,
  builder: (_) => _ReasonDialog(
    title: 'Delete message?',
    subtitle: 'This deletes $name\'s message for everyone. It can\'t be undone.',
    action: 'Delete',
  ),
);

/// Asks before reporting a message [name] sent to the homeserver's admins,
/// with a reason for them. The reason ('' for none), or null.
Future<String?> confirmReport(BuildContext context, {required String name}) => showDialog<String>(
  context: context,
  builder: (_) => _ReasonDialog(
    title: 'Report message?',
    subtitle: 'Your homeserver\'s admins get the message and your reason. $name isn\'t told who reported it.',
    action: 'Report',
    helper: 'Only the admins see it',
  ),
);

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.subtitle,
    required this.action,
    this.helper = 'They and the room see it',
  });

  final String title;
  final String subtitle;
  final String action;
  final String helper;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SetupDialog(
    title: widget.title,
    subtitle: widget.subtitle,
    body: TextField(
      controller: _reason,
      autofocus: true,
      maxLength: 200,
      decoration: InputDecoration(labelText: 'Reason (optional)', helperText: widget.helper),
      onSubmitted: (_) => Navigator.pop(context, _reason.text),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: context.colors.mention, minimumSize: const Size(88, 40)),
        onPressed: () => Navigator.pop(context, _reason.text),
        child: Text(widget.action),
      ),
    ],
  );
}

/// The people banned from a server, each ban to lift.
class BansDialog extends StatefulWidget {
  const BansDialog({super.key, required this.client, required this.serverId, required this.serverName});

  final MiscordClient client;
  final String serverId;
  final String serverName;

  @override
  State<BansDialog> createState() => _BansDialogState();
}

class _BansDialogState extends State<BansDialog> {
  List<Ban>? _bans;
  Object? _error;
  final _lifting = <String>{};
  final _failed = <String, String>{};

  @override
  void initState() {
    super.initState();
    widget.client
        .bans(serverId: widget.serverId)
        .then(
          (b) {
            if (mounted) setState(() => _bans = b);
          },
          onError: (Object e) {
            if (mounted) setState(() => _error = e);
          },
        );
  }

  Future<void> _unban(Ban b) async {
    setState(() {
      _lifting.add(b.userId);
      _failed.remove(b.userId);
    });
    try {
      await widget.client.unbanMember(serverId: widget.serverId, userId: b.userId);
      if (mounted) setState(() => _bans?.remove(b));
    } catch (e) {
      if (mounted) setState(() => _failed[b.userId] = errorText(e));
    } finally {
      if (mounted) setState(() => _lifting.remove(b.userId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bans = _bans;
    final Widget body;
    if (_error != null) {
      body = Text('Couldn\'t load the bans: $_error', style: TextStyle(color: c.textMuted));
    } else if (bans == null) {
      body = const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (bans.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          'Nobody is banned.',
          textAlign: TextAlign.center,
          style: TextStyle(color: c.textFaint, fontSize: 13),
        ),
      );
    } else {
      body = ListView(shrinkWrap: true, children: [for (final b in bans) _row(c, b)]);
    }
    return SetupDialog(
      title: 'Bans',
      subtitle: 'People banned from ${widget.serverName}. Lifting a ban lets them back in by an invite or the link.',
      body: body,
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
    );
  }

  Widget _row(MiscordColors c, Ban b) {
    final failed = _failed[b.userId];
    final Widget button = _lifting.contains(b.userId)
        ? const SizedBox(
            width: 72,
            child: Center(child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))),
          )
        : TextButton(onPressed: () => _unban(b), child: const Text('Unban'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PersonRow(
          profile: Profile(userId: b.userId, displayName: b.name, avatarUrl: b.avatarUrl),
          name: displayName(b.userId, b.name),
          trailing: failed == null ? button : Tooltip(message: failed, child: button),
        ),
        if (b.reason case final reason? when reason.trim().isNotEmpty)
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
