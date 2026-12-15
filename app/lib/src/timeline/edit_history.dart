import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../message_header.dart';
import '../rust/api/timeline_types.dart';
import '../theme.dart';
import '../widgets/server_setup.dart' show SetupDialog;
import 'message_tile.dart';
import '../l10n.dart';

/// Shows what [event] said before each of its edits, oldest first, ending
/// with what it says now.
Future<void> showEditHistory(BuildContext context, EventEntry event, MessageActions actions) => showDialog<void>(
  context: context,
  builder: (_) => EditHistoryDialog(event: event, actions: actions),
);

class EditHistoryDialog extends StatefulWidget {
  const EditHistoryDialog({super.key, required this.event, required this.actions});

  final EventEntry event;
  final MessageActions actions;

  @override
  State<EditHistoryDialog> createState() => _EditHistoryDialogState();
}

class _EditHistoryDialogState extends State<EditHistoryDialog> {
  List<EditVersion>? _versions;
  Object? _error;

  @override
  void initState() {
    super.initState();
    widget.actions.editHistory!(widget.event).then(
      (v) {
        if (mounted) setState(() => _versions = v);
      },
      onError: (Object e) {
        if (mounted) setState(() => _error = e);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final versions = _versions;
    final Widget body;
    if (_error case final error?) {
      body = Text(context.l.couldntLoadItsEarlierVersions(errorText(error)), style: TextStyle(color: c.textMuted));
    } else if (versions == null) {
      body = const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (versions.length < 2) {
      body = Text(context.l.itsEarlierVersionsArentToBe, style: TextStyle(color: c.textMuted));
    } else {
      body = ListView.separated(
        shrinkWrap: true,
        itemCount: versions.length,
        separatorBuilder: (_, _) => Divider(height: 24, color: c.border),
        itemBuilder: (context, i) {
          final v = versions[i];
          final label = switch (i) {
            0 => 'Original',
            _ when i == versions.length - 1 => 'Now',
            _ => 'Edit $i',
          };
          return Column(
            key: ValueKey('version-$i'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    label,
                    style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(width: 8),
                  DefaultTextStyle.merge(
                    style: TextStyle(color: c.textFaint),
                    child: MessageStamp(timestampMs: v.timestampMs, style: StampStyle.date),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              MessageVersion(event: widget.event, content: v.content, actions: widget.actions),
            ],
          );
        },
      );
    }
    return SetupDialog(
      title: context.l.editHistory,
      body: body,
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.done))],
    );
  }
}
