import 'package:material_ui/material_ui.dart';

import '../rust/api/client.dart';
import '../rust/api/timeline_types.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'avatar.dart';
import '../errors.dart';
import '../l10n.dart';

/// Somewhere a message can be forwarded to.
typedef ForwardTarget = ({String roomId, String name, String? detail, bool direct, String? avatar});

/// Where messages can go: every text channel joined, then DMs, then
/// other rooms. Not [except], where it already is.
List<ForwardTarget> forwardTargets(ServerList list, {String? except}) => [
  for (final s in list.servers)
    for (final ch in [...s.channels, ...s.categories.expand((c) => c.channels)])
      if (ch.joined && ch.kind == ChannelKind.text && ch.roomId != except)
        (roomId: ch.roomId, name: '#${ch.name ?? 'channel'}', detail: s.name, direct: false, avatar: null),
  for (final dm in list.directMessages)
    if (dm.roomId != except)
      (roomId: dm.roomId, name: dm.name ?? words.conversation, detail: null, direct: true, avatar: dm.avatarUrl),
  for (final r in list.orphans)
    if (r.roomId != except)
      (roomId: r.roomId, name: r.name ?? words.room, detail: null, direct: false, avatar: r.avatarUrl),
];

/// Asks where to forward a message (several places at once, as Discord
/// and Telegram let you), with a comment to go with it, and sends it.
Future<void> showForwardDialog(
  BuildContext context, {
  required MiscordClient client,
  required ServerList list,
  required String roomId,
  required String eventId,
  required String preview,
}) => showDialog<void>(
  context: context,
  builder: (_) => ForwardDialog(
    client: client,
    targets: forwardTargets(list, except: roomId),
    roomId: roomId,
    eventId: eventId,
    preview: preview,
  ),
);

class ForwardDialog extends StatefulWidget {
  const ForwardDialog({
    super.key,
    required this.client,
    required this.targets,
    required this.roomId,
    required this.eventId,
    required this.preview,
  });

  final MiscordClient client;
  final List<ForwardTarget> targets;
  final String roomId;
  final String eventId;

  /// What the message says, shown at the top.
  final String preview;

  @override
  State<ForwardDialog> createState() => _ForwardDialogState();
}

class _ForwardDialogState extends State<ForwardDialog> {
  final _query = TextEditingController();
  final _comment = TextEditingController();
  final _picked = <String>{};
  bool _sending = false;
  String? _error;

  /// The most picked at once, as Discord's five.
  static const maxTargets = 5;

  @override
  void dispose() {
    _query.dispose();
    _comment.dispose();
    super.dispose();
  }

  List<ForwardTarget> get _shown {
    final q = _query.text.trim().toLowerCase();
    if (q.isEmpty) return widget.targets;
    return [
      for (final t in widget.targets)
        if (t.name.toLowerCase().contains(q) || (t.detail?.toLowerCase().contains(q) ?? false)) t,
    ];
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    final comment = _comment.text.trim();
    try {
      final failed = await widget.client.forwardMessage(
        roomId: widget.roomId,
        eventId: widget.eventId,
        to: [
          for (final t in widget.targets)
            if (_picked.contains(t.roomId)) t.roomId,
        ],
        comment: comment.isEmpty
            ? null
            : Draft(text: comment, mentions: const {}, emotes: const {}, roles: const {}, silent: false),
      );
      if (!mounted) return;
      if (failed.isNotEmpty) {
        setState(() {
          _sending = false;
          _error = 'Couldn\'t forward it everywhere:\n${failed.join('\n')}';
        });
        return;
      }
      final count = _picked.length;
      Navigator.of(context).pop();
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(count == 1 ? 'Forwarded.' : context.l.forwardedToPlaces(count))));
    } catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = context.l.couldntForwardIt(errorText(e));
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shown = _shown;
    return Dialog(
      backgroundColor: c.sidebar,
      insetPadding: const EdgeInsets.all(16),
      shape: context.shapes.surface(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.l.forwardTo,
                style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                decoration: BoxDecoration(
                  color: c.panel,
                  border: Border(left: BorderSide(color: c.border, width: 3)),
                ),
                child: Text(
                  widget.preview,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.textMuted, fontSize: 13.5),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _query,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                style: TextStyle(color: c.text),
                decoration: InputDecoration(
                  hintText: context.l.searchChannelsAndConversations,
                  prefixIcon: const Icon(Icons.search_rounded),
                  filled: true,
                  fillColor: c.panel,
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              Flexible(
                child: shown.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          context.l.nowhereByThatName,
                          textAlign: TextAlign.center,
                          style: TextStyle(color: c.textMuted),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: shown.length,
                        itemBuilder: (context, i) {
                          final t = shown[i];
                          final picked = _picked.contains(t.roomId);
                          final full = _picked.length >= maxTargets && !picked;
                          return CheckboxListTile(
                            value: picked,
                            onChanged: full || _sending
                                ? null
                                : (on) => setState(() => on == true ? _picked.add(t.roomId) : _picked.remove(t.roomId)),
                            controlAffinity: ListTileControlAffinity.trailing,
                            dense: true,
                            secondary: t.direct || t.avatar != null
                                ? Avatar(userId: t.roomId, name: t.name, mxc: t.avatar, size: 28)
                                : Icon(Icons.tag_rounded, color: c.textMuted),
                            title: Text(
                              t.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: c.text),
                            ),
                            subtitle: t.detail == null
                                ? null
                                : Text(t.detail!, maxLines: 1, style: TextStyle(color: c.textMuted, fontSize: 12)),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _comment,
                enabled: !_sending,
                minLines: 1,
                maxLines: 4,
                style: TextStyle(color: c.text),
                decoration: InputDecoration(
                  hintText: context.l.addAMessageOptional,
                  filled: true,
                  fillColor: c.panel,
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
              ),
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(error, style: TextStyle(color: c.mention, fontSize: 13)),
                ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _picked.isEmpty ? context.l.pickUpTo(maxTargets) : '${_picked.length} of $maxTargets picked',
                      style: TextStyle(color: c.textFaint, fontSize: 12),
                    ),
                  ),
                  TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l.cancel)),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
                    onPressed: _picked.isEmpty || _sending ? null : _send,
                    child: Text(_sending ? 'Sending…' : context.l.send),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lets message menus forward, from where the server list is known.
class ForwardScope extends InheritedWidget {
  const ForwardScope({super.key, required this.forward, required super.child});

  /// Opens the forward dialog for a message in a room, with its text.
  final void Function(BuildContext context, String roomId, String eventId, String preview) forward;

  static ForwardScope? maybeOf(BuildContext context) => context.getInheritedWidgetOfExactType<ForwardScope>();

  @override
  bool updateShouldNotify(ForwardScope old) => false;
}
