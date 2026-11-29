import 'package:material_ui/material_ui.dart';

import '../profiles.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../screens/profile_editor.dart' show NameColorPicker;
import '../theme.dart';
import 'avatar.dart';
import 'server_setup.dart';
import 'server_tags.dart';

/// How you look in one server: a name colour of its own over your
/// profile's, and whether you wear its tag everywhere.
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
  ServerTagState? _tag;
  bool _wear = false;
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
      final id = widget.server.spaceId;
      final (color, tag) = await (
        widget.client.serverNameColor(spaceId: id),
        widget.client.serverTag(serverId: id),
      ).wait;
      if (mounted) {
        setState(() {
          _saved = _color = color;
          _tag = tag;
          _wear = tag.wearing;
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
      final id = widget.server.spaceId;
      if (_color != _saved) await widget.client.setServerNameColor(spaceId: id, color: _color);
      if (_wearChanged) {
        await widget.client.wearServerTag(serverId: _wear ? id : null);
        // Our own card shows it straight away.
        widget.profiles?.forget(_me);
      }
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

  bool get _wearChanged => _tag != null && _wear != _tag!.wearing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tag = _tag?.tag;
    final otherTag = widget.profiles?.of(_me)?.serverTag;
    final replaces =
        _wear && !(_tag?.wearing ?? false) && otherTag != null && otherTag.serverId != widget.server.spaceId;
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
          if (tag != null) ...[
            const SizedBox(height: 16),
            FieldLabel('Server tag'),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _wear,
                onChanged: _loading || _working ? null : (v) => setState(() => _wear = v),
                title: Row(
                  children: [
                    Flexible(
                      child: Text('Wear', style: TextStyle(color: c.text)),
                    ),
                    const SizedBox(width: 8),
                    ServerTagChip(tag: tag, size: 12),
                  ],
                ),
                subtitle: Text(
                  replaces
                      ? 'Beside your name everywhere, in place of the tag you wear now.'
                      : 'Beside your name everywhere, for everyone to see.',
                  style: TextStyle(color: replaces ? c.warning : c.textMuted, fontSize: 13),
                ),
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: _working ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        WorkingButton(
          label: 'Save',
          working: _working,
          onPressed: _loading || (_color == _saved && !_wearChanged) ? null : _save,
        ),
      ],
    );
  }
}
