import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../timeline/send_later.dart' show formatSendAt;
import '../errors.dart';
import '../l10n.dart';

/// Makes a link to voice [channel]'s call that anyone can join from a
/// browser, and shows it to copy.
Future<void> showCallLinkDialog(BuildContext context, MiscordClient client, Channel channel) => showDialog<void>(
  context: context,
  builder: (_) => CallLinkDialog(
    channelName: channel.name ?? 'the channel',
    create: (hours) => client.createCallLink(roomId: channel.roomId, hours: hours),
    end: (code) => client.endCallLink(code: code),
  ),
);

/// How long a link lasts, in hours.
const callLinkDurations = <(String, int)>[('1 hour', 1), ('4 hours', 4), ('A day', 24), ('A week', 168)];

class CallLinkDialog extends StatefulWidget {
  const CallLinkDialog({super.key, required this.channelName, required this.create, required this.end});

  final String channelName;
  final Future<CallLink> Function(int hours) create;
  final Future<void> Function(String code) end;

  @override
  State<CallLinkDialog> createState() => _CallLinkDialogState();
}

class _CallLinkDialogState extends State<CallLinkDialog> {
  int _hours = 24;
  CallLink? _link;
  bool _working = false;
  bool _copied = false;
  String? _error;

  Future<void> _make() async {
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final link = await widget.create(_hours);
      if (mounted) setState(() => _link = link);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
    if (mounted) setState(() => _working = false);
  }

  Future<void> _end() async {
    final link = _link;
    if (link == null) return;
    setState(() => _working = true);
    try {
      await widget.end(link.code);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _error = context.l.couldntEndIt(errorText(e));
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final link = _link;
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
              if (link == null) ...[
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
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                  decoration: ShapeDecoration(color: c.panel, shape: context.shapes.control()),
                  child: Row(
                    children: [
                      Expanded(
                        child: SelectableText(link.url, maxLines: 1, style: TextStyle(color: c.text, fontSize: 13)),
                      ),
                      TextButton(
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: link.url));
                          setState(() => _copied = true);
                        },
                        child: Text(_copied ? context.l.copied : context.l.copy),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  context.l.itWorksUntil(
                    formatSendAt(context, DateTime.fromMillisecondsSinceEpoch(link.expiresAt.toInt())),
                  ),
                  style: TextStyle(color: c.textFaint, fontSize: 12.5),
                ),
              ],
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(error, style: TextStyle(color: c.mention, fontSize: 13)),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (link != null)
                    TextButton(
                      onPressed: _working ? null : _end,
                      style: TextButton.styleFrom(foregroundColor: c.mention),
                      child: Text(context.l.endTheLink),
                    ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(link == null ? context.l.cancel : context.l.done),
                  ),
                  if (link == null) ...[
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
