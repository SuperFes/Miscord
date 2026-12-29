import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../timeline/send_later.dart' show formatSendAt;
import '../errors.dart';
import '../l10n.dart';
import '../streamer_mode.dart';

/// Makes a link to voice [channel]'s call that anyone can join from a
/// browser, and shows it to copy; the links made already and still going
/// (here or on another device) come first, rather than another.
Future<void> showCallLinkDialog(BuildContext context, MiscordClient client, Channel channel) => showDialog<void>(
  context: context,
  builder: (_) => CallLinkDialog(
    channelName: channel.name ?? 'the channel',
    existing: () => client.callLinks(roomId: channel.roomId),
    create: (hours) => client.createCallLink(roomId: channel.roomId, hours: hours),
    end: (code) => client.endCallLink(roomId: channel.roomId, code: code),
  ),
);

/// How long a link lasts, in hours.
const callLinkDurations = <(String, int)>[('1 hour', 1), ('4 hours', 4), ('A day', 24), ('A week', 168)];

class CallLinkDialog extends StatefulWidget {
  const CallLinkDialog({super.key, required this.channelName, required this.create, required this.end, this.existing});

  final String channelName;
  final Future<CallLink> Function(int hours) create;
  final Future<void> Function(String code) end;

  /// The links made for the channel already that are still going.
  final Future<List<CallLink>> Function()? existing;

  @override
  State<CallLinkDialog> createState() => _CallLinkDialogState();
}

class _CallLinkDialogState extends State<CallLinkDialog> {
  int _hours = 24;

  /// Links going: those made before, then any made now.
  final _links = <CallLink>[];
  bool _loading = false;

  /// Picking how long a new one lasts, with links going already.
  bool _another = false;
  bool _working = false;
  String? _copied;
  String? _error;

  bool get _picking => _links.isEmpty || _another;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _loading = true;
      existing().then(
        (links) {
          if (mounted) {
            setState(() {
              _links.insertAll(0, links.where((l) => !_links.any((m) => m.code == l.code)));
              _loading = false;
            });
          }
        },
        onError: (Object e) {
          // Making one still works.
          if (mounted) setState(() => _loading = false);
        },
      );
    }
  }

  Future<void> _make() async {
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final link = await widget.create(_hours);
      if (mounted) {
        setState(() {
          _links.add(link);
          _another = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
    if (mounted) setState(() => _working = false);
  }

  Future<void> _end(CallLink link) async {
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await widget.end(link.code);
      if (!mounted) return;
      // The last one ended: nothing left to show.
      if (_links.length == 1) {
        Navigator.of(context).pop();
        return;
      }
      setState(() {
        _links.removeWhere((l) => l.code == link.code);
        _working = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _error = context.l.couldntEndIt(errorText(e));
        });
      }
    }
  }

  Widget _row(BuildContext context, CallLink link) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
            decoration: ShapeDecoration(color: c.panel, shape: context.shapes.control()),
            child: Row(
              children: [
                Expanded(
                  child: StreamerHidden(
                    what: StreamerHides.links,
                    compact: true,
                    child: SelectableText(link.url, maxLines: 1, style: TextStyle(color: c.text, fontSize: 13)),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: link.url));
                    setState(() => _copied = link.code);
                  },
                  child: Text(_copied == link.code ? context.l.copied : context.l.copy),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  context.l.itWorksUntil(
                    formatSendAt(context, DateTime.fromMillisecondsSinceEpoch(link.expiresAt.toInt())),
                  ),
                  style: TextStyle(color: c.textFaint, fontSize: 12.5),
                ),
              ),
              TextButton(
                onPressed: _working ? null : () => _end(link),
                style: TextButton.styleFrom(foregroundColor: c.mention, visualDensity: VisualDensity.compact),
                child: Text(_links.length == 1 ? context.l.endTheLink : context.l.endIt),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final picking = _picking;
    return Dialog(
      backgroundColor: c.sidebar,
      insetPadding: const EdgeInsets.all(16),
      shape: context.shapes.surface(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.l.callLinkFor(widget.channelName),
                style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(context.l.anyoneWithTheLinkCanJoin, style: TextStyle(color: c.textMuted, fontSize: 13)),
              const SizedBox(height: 14),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Center(
                    child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
                )
              else if (picking)
                DropdownButtonFormField<int>(
                  initialValue: _hours,
                  dropdownColor: c.elevated,
                  decoration: InputDecoration(
                    labelText: context.l.lasts,
                    filled: true,
                    fillColor: c.panel,
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                  items: [for (final (label, h) in callLinkDurations) DropdownMenuItem(value: h, child: Text(label))],
                  onChanged: _working ? null : (h) => setState(() => _hours = h ?? 24),
                )
              else
                for (final link in _links) _row(context, link),
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(error, style: TextStyle(color: c.mention, fontSize: 13)),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (!picking && !_loading)
                    TextButton(
                      onPressed: _working ? null : () => setState(() => _another = true),
                      child: Text(context.l.makeAnother),
                    ),
                  const Spacer(),
                  TextButton(
                    // Back to the links going, or away.
                    onPressed: () => _another ? setState(() => _another = false) : Navigator.of(context).pop(),
                    child: Text(picking ? context.l.cancel : context.l.done),
                  ),
                  if (picking && !_loading) ...[
                    const SizedBox(width: 8),
                    FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
                      onPressed: _working ? null : _make,
                      child: Text(_working ? 'Making…' : context.l.makeALink),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
