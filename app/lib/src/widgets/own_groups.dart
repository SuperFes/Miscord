/// Putting a channel in a group of our own (own_groups.dart), and naming one.
library;

import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../l10n.dart';
import '../own_groups.dart';
import '../theme.dart';

/// Asks which of our groups [room] goes in, or a new one, or none.
Future<void> pickOwnGroup(BuildContext context, OwnGroups groups, String server, String room) async {
  final mine = groups.of(server);
  final now = mine.where((g) => g.rooms.contains(room)).firstOrNull?.id;
  // A group's ID; '' for none, null when cancelled, and _new for a new one.
  const fresh = '\u0000new';
  final picked = await showDialog<String>(
    context: context,
    builder: (context) {
      final c = context.colors;
      Widget option(String value, String label, {IconData? icon}) => SimpleDialogOption(
        onPressed: () => Navigator.pop(context, value),
        child: Row(
          children: [
            Icon(
              icon ?? (value == (now ?? '') ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded),
              size: 20,
              color: c.textMuted,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label, style: TextStyle(color: c.text)),
            ),
          ],
        ),
      );
      return SimpleDialog(
        backgroundColor: c.sidebar,
        title: Text(context.l.channelGroupTitle),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(context.l.channelGroupNote, style: TextStyle(color: c.textMuted, fontSize: 13)),
          ),
          for (final g in mine) option(g.id, g.name),
          option('', context.l.channelGroupNone),
          option(fresh, context.l.channelGroupNew, icon: Icons.add_rounded),
        ],
      );
    },
  );
  if (picked == null || !context.mounted) return;
  try {
    if (picked == fresh) {
      final name = await askOwnGroupName(context);
      if (name == null || name.isEmpty) return;
      await groups.create(server, name, room: room);
    } else if (picked != (now ?? '')) {
      await groups.place(server, room, picked.isEmpty ? null : picked);
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l.channelGroupFailed(errorText(e)))));
    }
  }
}

/// Asks for a group's name, [current] to start with; null when cancelled.
Future<String?> askOwnGroupName(BuildContext context, {String current = ''}) async => (await showDialog<String>(
  context: context,
  builder: (_) => _NameDialog(current: current),
))?.trim();

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.current});

  final String current;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _name = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: context.colors.sidebar,
    title: Text(widget.current.isEmpty ? context.l.channelGroupNewTitle : context.l.channelGroupRename),
    content: SizedBox(
      width: 400,
      child: TextField(
        controller: _name,
        autofocus: true,
        maxLength: 100,
        decoration: InputDecoration(labelText: context.l.channelGroupName),
        onChanged: (_) => setState(() {}),
        onSubmitted: (v) => v.trim().isEmpty ? null : Navigator.pop(context, v),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
      FilledButton(
        onPressed: _name.text.trim().isEmpty ? null : () => Navigator.pop(context, _name.text),
        child: Text(context.l.save),
      ),
    ],
  );
}
