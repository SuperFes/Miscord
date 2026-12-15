import 'package:material_ui/material_ui.dart';

import '../screens/profile_editor.dart' show AccentPicker;
import '../server_folders.dart';
import 'server_setup.dart' show FieldLabel, SetupDialog, WorkingButton;
import '../l10n.dart';

/// A folder's name and colour, as Discord's "Folder Settings"; the folder
/// as changed, or null if cancelled.
Future<ServerFolder?> showFolderSettings(BuildContext context, ServerFolder folder, {required String servers}) =>
    showDialog<ServerFolder>(
      context: context,
      builder: (_) => _FolderSettings(folder: folder, servers: servers),
    );

String? _hex(int? color) => color == null ? null : '#${color.toRadixString(16).padLeft(6, '0')}';

int? _color(String? hex) => hex == null ? null : int.tryParse(hex.substring(1), radix: 16);

class _FolderSettings extends StatefulWidget {
  const _FolderSettings({required this.folder, required this.servers});

  final ServerFolder folder;

  /// Its servers' names, what it's called while unnamed.
  final String servers;

  @override
  State<_FolderSettings> createState() => _FolderSettingsState();
}

class _FolderSettingsState extends State<_FolderSettings> {
  late final _name = TextEditingController(text: widget.folder.name ?? '');
  late final _colorText = TextEditingController(text: _hex(widget.folder.color) ?? '');
  late String? _colorHex = _hex(widget.folder.color);

  @override
  void dispose() {
    _name.dispose();
    _colorText.dispose();
    super.dispose();
  }

  void _done() {
    final name = _name.text.trim();
    final color = _color(_colorHex);
    Navigator.pop(
      context,
      widget.folder.copyWith(name: name, color: color, clearName: name.isEmpty, clearColor: color == null),
    );
  }

  @override
  Widget build(BuildContext context) => SetupDialog(
    title: context.l.folderSettings,
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(context.l.folderName),
        TextField(
          controller: _name,
          autofocus: true,
          maxLength: 100,
          onSubmitted: (_) => _done(),
          decoration: InputDecoration(counterText: '', hintText: widget.servers),
        ),
        const SizedBox(height: 16),
        FieldLabel(context.l.folderColour),
        AccentPicker(
          enabled: true,
          value: _colorHex,
          text: _colorText,
          noneLabel: context.l.accentColour2,
          onChanged: (hex) => setState(() => _colorHex = hex),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
      WorkingButton(label: context.l.done, working: false, onPressed: _done),
    ],
  );
}
