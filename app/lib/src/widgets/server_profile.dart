import 'package:material_ui/material_ui.dart';

import '../profiles.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../screens/profile_editor.dart' show NameColorPicker;
import 'avatar.dart';
import 'server_setup.dart';

/// How you look in one server: for now, a name colour of its own over your
/// profile's.
Future<void> showServerProfileDialog(BuildContext context, MiscordClient client, Server server) => showDialog<void>(
  context: context,
  builder: (_) => ServerProfileDialog(client: client, server: server, profiles: ProfileScope.read(context)),
);

class ServerProfileDialog extends StatefulWidget {
  const ServerProfileDialog({super.key, required this.client, required this.server, this.profiles});

  final MiscordClient client;
  final Server server;

  /// For your name in the samples.
  final ProfileStore? profiles;

  @override
  State<ServerProfileDialog> createState() => _ServerProfileDialogState();
}

class _ServerProfileDialogState extends State<ServerProfileDialog> {
  NameColor? _saved;
  NameColor? _color;
  bool _loading = true;
  bool _working = false;
  String? _error;

  String get _me => widget.client.userId() ?? '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final color = await widget.client.serverNameColor(spaceId: widget.server.spaceId);
      if (mounted) {
        setState(() {
          _saved = _color = color;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Couldn\'t load your server profile: $e';
        });
      }
    }
  }

  Future<void> _save() async {
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await widget.client.setServerNameColor(spaceId: widget.server.spaceId, color: _color);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _error = 'Couldn\'t save your server profile: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final serverName = widget.server.name ?? 'this server';
    return SetupDialog(
      title: 'Server profile',
      subtitle: 'How you look in $serverName. Anything left unset comes from your profile.',
      error: _error,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FieldLabel('Name colour'),
          NameColorPicker(
            enabled: !_loading && !_working,
            userId: _me,
            name: displayName(_me, widget.profiles?.of(_me)?.displayName),
            value: _color,
            noneLabel: 'Your profile\'s colour',
            fallback: widget.profiles?.of(_me)?.nameColor,
            onChanged: (color) => setState(() => _color = color),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: _working ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        WorkingButton(label: 'Save', working: _working, onPressed: _loading || _color == _saved ? null : _save),
      ],
    );
  }
}
