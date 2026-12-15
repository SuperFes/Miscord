import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'server_setup.dart' show FieldLabel, SetupDialog;
import '../errors.dart';
import '../l10n.dart';

/// Shows the stream key for going live in [channel] from OBS.
Future<void> showStreamKeyDialog(BuildContext context, MiscordClient client, Channel channel) => showDialog<void>(
  context: context,
  builder: (_) => StreamKeyDialog(
    channelName: channel.name ?? 'the channel',
    fetch: (reset) => client.streamKey(roomId: channel.roomId, reset: reset),
    remove: () => client.removeStreamKey(roomId: channel.roomId),
  ),
);

/// Where OBS sends its stream and the key to send it with: the server URL
/// and the key (hidden until shown, as it's as good as a password), each to
/// copy, how to set OBS up, and a new key or none.
class StreamKeyDialog extends StatefulWidget {
  const StreamKeyDialog({super.key, required this.channelName, required this.fetch, required this.remove});

  final String channelName;

  /// Our key, or a new one when `reset`.
  final Future<StreamKey> Function(bool reset) fetch;
  final Future<void> Function() remove;

  @override
  State<StreamKeyDialog> createState() => _StreamKeyDialogState();
}

class _StreamKeyDialogState extends State<StreamKeyDialog> {
  StreamKey? _key;
  String? _error;
  bool _working = true;
  bool _shown = false;
  String? _copied;

  @override
  void initState() {
    super.initState();
    _load(false);
  }

  Future<void> _load(bool reset) async {
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final key = await widget.fetch(reset);
      if (mounted) {
        setState(() {
          _key = key;
          _copied = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = context.l.couldntGetAStreamKey(errorText(e)));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _remove() async {
    setState(() => _working = true);
    try {
      await widget.remove();
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _error = context.l.couldntRemoveIt(errorText(e));
        });
      }
    }
  }

  Widget _field(String label, String value, {bool secret = false}) {
    final c = context.colors;
    final hidden = secret && !_shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(label),
        Container(
          padding: const EdgeInsets.only(left: 12),
          decoration: ShapeDecoration(color: c.elevated, shape: context.shapes.field()),
          child: Row(
            children: [
              Expanded(
                child: hidden
                    ? Text('•' * 16, style: TextStyle(color: c.textMuted, fontSize: 14))
                    : SelectableText(value, maxLines: 1, style: TextStyle(color: c.text, fontSize: 14)),
              ),
              if (secret)
                IconButton(
                  tooltip: _shown ? context.l.hideLabel : context.l.showLabel,
                  onPressed: () => setState(() => _shown = !_shown),
                  icon: Icon(
                    _shown ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                    color: c.textMuted,
                    size: 20,
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(4),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(80, 36),
                    backgroundColor: _copied == label ? c.online : null,
                  ),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: value));
                    if (mounted) setState(() => _copied = label);
                  },
                  child: Text(_copied == label ? context.l.copied : context.l.copy),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final key = _key;
    final step = TextStyle(color: c.textMuted, fontSize: 13, height: 1.4);
    return SetupDialog(
      title: context.l.streamFromObs,
      subtitle: context.l.goLiveInYourStreamShows(widget.channelName),
      error: _error,
      body: key == null
          ? SizedBox(
              height: 80,
              child: Center(child: _working ? const CircularProgressIndicator() : const SizedBox.shrink()),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _field('Server', key.url),
                const SizedBox(height: 14),
                _field(context.l.streamKey, key.key, secret: true),
                const SizedBox(height: 16),
                Text(context.l.inObs30OrNewerSettings, style: step),
                const SizedBox(height: 8),
                Text(context.l.yourStreamGoesOutAsObs, style: step),
              ],
            ),
      actions: [
        if (key != null) ...[
          TextButton(
            onPressed: _working ? null : _remove,
            style: TextButton.styleFrom(foregroundColor: c.mention),
            child: Text(context.l.removeKey),
          ),
          TextButton(onPressed: _working ? null : () => _load(true), child: Text(context.l.newKey)),
        ],
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.done)),
      ],
    );
  }
}
