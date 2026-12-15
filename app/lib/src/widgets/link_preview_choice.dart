import 'package:material_ui/material_ui.dart';

import '../rust/api/types.dart';
import '../theme.dart';
import 'server_setup.dart' show OptionTile;
import '../l10n.dart';

/// What someone picked for link previews in one room.
sealed class PreviewChoice {
  const PreviewChoice();
}

/// Go by their settings and the room's.
class PreviewDefault extends PreviewChoice {
  const PreviewDefault();
}

class PreviewOn extends PreviewChoice {
  const PreviewOn();
}

class PreviewOff extends PreviewChoice {
  const PreviewOff();
}

/// Asks whether to preview links in [room] (its name as shown), given the
/// [current] choice; pops the new one, or null when cancelled.
class LinkPreviewChoiceDialog extends StatefulWidget {
  const LinkPreviewChoiceDialog({super.key, required this.room, required this.current});

  final String room;
  final OwnLinkPreviews current;

  @override
  State<LinkPreviewChoiceDialog> createState() => _LinkPreviewChoiceDialogState();
}

class _LinkPreviewChoiceDialogState extends State<LinkPreviewChoiceDialog> {
  late int _picked = switch (widget.current.choice) {
    null => 0,
    true => 1,
    false => 2,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      backgroundColor: c.sidebar,
      title: Text(context.l.linkPreviewsIn(widget.room), style: TextStyle(color: c.text)),
      content: SizedBox(
        width: 420,
        child: RadioGroup<int>(
          groupValue: _picked,
          onChanged: (v) => setState(() => _picked = v ?? _picked),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OptionTile(
                value: 0,
                selected: _picked == 0,
                icon: Icons.tune_rounded,
                title: 'Default (${widget.current.defaultOn ? 'on' : 'off'})',
                subtitle: context.l.goByYourPrivacySettingsAnd,
              ),
              const SizedBox(height: 8),
              OptionTile(
                value: 1,
                selected: _picked == 1,
                icon: Icons.link_rounded,
                title: context.l.onLabel,
                subtitle: context.l.yourHomeserverFetchesEachLinkedPage,
              ),
              const SizedBox(height: 8),
              OptionTile(
                value: 2,
                selected: _picked == 2,
                icon: Icons.link_off_rounded,
                title: context.l.off,
                subtitle: context.l.linksStayPlainLinks,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
        FilledButton(
          onPressed: () => Navigator.pop<PreviewChoice>(context, switch (_picked) {
            1 => const PreviewOn(),
            2 => const PreviewOff(),
            _ => const PreviewDefault(),
          }),
          child: Text(context.l.save),
        ),
      ],
    );
  }
}
