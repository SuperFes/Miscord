import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../l10n.dart';
import '../rust/api/checklists.dart';
import '../rust/api/client.dart';
import '../theme.dart';

/// What a checklist's card asks of the room, by the checklist's event ID.
typedef ChecklistActions = ({
  Future<List<ChecklistTick>> Function(String eventId) ticks,
  Future<void> Function(String eventId, List<String> items, bool done) tick,

  /// Adds items to the end of one we sent.
  Future<void> Function(String eventId, List<String> items) add,

  /// Checklists ticked anywhere, to look at ours again; asked for only
  /// once a checklist's on screen.
  Stream<ChecklistTicked> Function() ticked,
});

/// One stream of ticks per client, shared by every card on screen.
final _ticked = Expando<Stream<ChecklistTicked>>();

/// [client]'s checklist actions in [roomId].
ChecklistActions checklistActions(MiscordClient client, String roomId) => (
  ticks: (eventId) => client.checklistTicks(roomId: roomId, eventId: eventId),
  tick: (eventId, items, done) => client.tickChecklist(roomId: roomId, eventId: eventId, items: items, done: done),
  add: (eventId, items) => client.addToChecklist(roomId: roomId, eventId: eventId, items: items),
  ticked: () => _ticked[client] ??= client.watchChecklistsTicked().asBroadcastStream(),
);

/// A checklist in the timeline: its items, ticked by whoever may, kept up
/// to date as they're ticked.
class ChecklistCard extends StatefulWidget {
  const ChecklistCard({
    super.key,
    required this.list,
    required this.eventId,
    required this.mine,
    required this.sender,
    this.actions,
    this.onError,
    this.nameOf,
  });

  /// A user's name, to say who ticked an item.
  final String Function(String userId)? nameOf;

  final Checklist list;
  final String eventId;

  /// We sent it, so we may always tick it.
  final bool mine;

  /// Who sent it, by name.
  final String sender;

  /// Without them, it can only be looked at.
  final ChecklistActions? actions;
  final ValueChanged<String>? onError;

  @override
  State<ChecklistCard> createState() => _ChecklistCardState();
}

class _ChecklistCardState extends State<ChecklistCard> {
  /// Each item's latest tick, by item ID.
  Map<String, ChecklistTick> _ticks = const {};
  StreamSubscription<ChecklistTicked>? _sub;

  /// Items we've just ticked or unticked, shown so until the room agrees.
  final Map<String, bool> _pending = {};

  /// An item being added, while its box is open.
  TextEditingController? _adding;
  bool _sendingAdd = false;

  void _startAdding() => setState(() => _adding = TextEditingController());

  void _stopAdding() {
    _adding?.dispose();
    setState(() => _adding = null);
  }

  Future<void> _add() async {
    final text = _adding?.text.trim() ?? '';
    if (text.isEmpty || _sendingAdd) return;
    setState(() => _sendingAdd = true);
    try {
      await widget.actions!.add(widget.eventId, [text]);
      if (mounted) _adding?.clear();
    } catch (e) {
      widget.onError?.call(errorText(e));
    } finally {
      if (mounted) setState(() => _sendingAdd = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(ChecklistCard old) {
    super.didUpdateWidget(old);
    if (old.eventId != widget.eventId || old.actions != widget.actions) {
      _sub?.cancel();
      _ticks = const {};
      _pending.clear();
      _follow();
    }
  }

  void _follow() {
    final actions = widget.actions;
    if (actions == null) return;
    _load();
    _sub = actions.ticked().where((t) => t.eventId == widget.eventId).listen((_) => _load());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _adding?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final ticks = await widget.actions!.ticks(widget.eventId);
      if (!mounted) return;
      setState(() {
        _ticks = {for (final t in ticks) t.item: t};
        _pending.removeWhere((item, done) => (_ticks[item]?.done ?? false) == done);
      });
    } catch (_) {
      // Looked at again with the next tick.
    }
  }

  bool _done(String item) => _pending[item] ?? _ticks[item]?.done ?? false;

  Future<void> _toggle(String item) async {
    final done = !_done(item);
    setState(() => _pending[item] = done);
    try {
      await widget.actions!.tick(widget.eventId, [item], done);
    } catch (e) {
      if (!mounted) return;
      setState(() => _pending.remove(item));
      widget.onError?.call(errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final list = widget.list;
    final canTick = widget.actions != null && (list.anyone || widget.mine);
    final done = list.items.where((i) => _done(i.id)).length;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        decoration: ShapeDecoration(
          color: c.panel,
          shape: context.shapes.surface().copyWith(side: BorderSide(color: c.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(Icons.checklist_rounded, size: 18, color: c.accent),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    list.title,
                    style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              [
                context.l.nOfMDone(done, list.items.length),
                list.anyone ? context.l.anyoneCanTick : context.l.onlyXCanTick(widget.sender),
              ].join(' · '),
              style: TextStyle(color: c.textMuted, fontSize: 12.5),
            ),
            const SizedBox(height: 6),
            for (final item in list.items)
              _ItemRow(
                key: ValueKey('checklist-item-${item.id}'),
                text: item.text,
                done: _done(item.id),
                onTap: canTick ? () => _toggle(item.id) : null,
                // Who, where anyone may tick and it isn't just ours.
                by: switch (_ticks[item.id]) {
                  final t? when list.anyone && t.done && _pending[item.id] == null => widget.nameOf?.call(t.by) ?? t.by,
                  _ => null,
                },
              ),
            if (widget.mine && widget.actions != null && list.items.length < 30)
              _adding == null
                  ? Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        key: const ValueKey('checklist-add'),
                        onPressed: _startAdding,
                        style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(context.l.checklistAddItem),
                      ),
                    )
                  : Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: CallbackShortcuts(
                        bindings: {const SingleActivator(LogicalKeyboardKey.escape): _stopAdding},
                        child: TextField(
                          key: const ValueKey('checklist-add-field'),
                          controller: _adding,
                          autofocus: true,
                          maxLength: 100,
                          enabled: !_sendingAdd,
                          onSubmitted: (_) => _add(),
                          style: TextStyle(color: c.text, fontSize: 14),
                          decoration: InputDecoration(
                            isDense: true,
                            counterText: '',
                            hintText: context.l.checklistNewItem,
                            border: const OutlineInputBorder(),
                            suffixIcon: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: context.l.checklistAddItem,
                                  onPressed: _sendingAdd ? null : _add,
                                  icon: const Icon(Icons.check_rounded, size: 18),
                                ),
                                IconButton(
                                  tooltip: context.l.close,
                                  onPressed: _stopAdding,
                                  icon: const Icon(Icons.close_rounded, size: 18),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
          ],
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({super.key, required this.text, required this.done, this.onTap, this.by});

  final String text;
  final bool done;
  final VoidCallback? onTap;

  /// Who ticked it, to say so.
  final String? by;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      checked: done,
      enabled: onTap != null,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Icon(
                done ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                size: 20,
                color: done ? c.accent : (onTap == null ? c.textFaint : c.textMuted),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    color: done ? c.textMuted : c.text,
                    decoration: done ? TextDecoration.lineThrough : null,
                    decorationColor: c.textMuted,
                  ),
                ),
              ),
              if (by case final by?)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8),
                  child: Text(
                    by,
                    key: const ValueKey('checklist-ticked-by'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.textFaint, fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks for a new checklist and sends it to [roomId] (in [thread]).
Future<void> showCreateChecklist(
  BuildContext context, {
  required MiscordClient client,
  required String roomId,
  String? thread,
}) => showDialog<void>(
  context: context,
  builder: (_) => CreateChecklistDialog(
    send: (title, items, anyone) =>
        client.sendChecklist(roomId: roomId, thread: thread, title: title, items: items, anyone: anyone),
  ),
);

class CreateChecklistDialog extends StatefulWidget {
  const CreateChecklistDialog({super.key, required this.send});

  final Future<void> Function(String title, List<String> items, bool anyone) send;

  /// As the core allows.
  static const maxItems = 30;

  @override
  State<CreateChecklistDialog> createState() => _CreateChecklistDialogState();
}

class _CreateChecklistDialogState extends State<CreateChecklistDialog> {
  final _title = TextEditingController();
  final _items = [TextEditingController()];
  final _focus = [FocusNode()];
  bool _anyone = true;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    for (final i in _items) {
      i.dispose();
    }
    for (final f in _focus) {
      f.dispose();
    }
    super.dispose();
  }

  bool get _ready => _title.text.trim().isNotEmpty && _items.any((i) => i.text.trim().isNotEmpty) && !_sending;

  /// Enter in the last item adds another, as in a list being written.
  void _next(int i) {
    if (i < _items.length - 1) {
      _focus[i + 1].requestFocus();
      return;
    }
    if (_items.length >= CreateChecklistDialog.maxItems || _items[i].text.trim().isEmpty) return;
    setState(() {
      _items.add(TextEditingController());
      _focus.add(FocusNode());
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.last.requestFocus());
  }

  void _remove(int i) => setState(() {
    _items.removeAt(i).dispose();
    _focus.removeAt(i).dispose();
  });

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.send(_title.text.trim(), [
        for (final i in _items)
          if (i.text.trim().isNotEmpty) i.text.trim(),
      ], _anyone);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = context.l.couldntSendTheChecklist(errorText(e));
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    InputDecoration field(String hint) => InputDecoration(
      hintText: hint,
      filled: true,
      fillColor: c.panel,
      isDense: true,
      border: const OutlineInputBorder(),
      counterText: '',
    );
    final label = TextStyle(color: c.textMuted, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.4);
    return Dialog(
      backgroundColor: c.sidebar,
      insetPadding: const EdgeInsets.all(16),
      shape: context.shapes.surface(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.l.createAChecklist,
                style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(context.l.checklistTitle, style: label),
                      const SizedBox(height: 6),
                      TextField(
                        key: const ValueKey('checklist-title'),
                        controller: _title,
                        autofocus: true,
                        maxLength: 255,
                        onChanged: (_) => setState(() {}),
                        onSubmitted: (_) => _focus.first.requestFocus(),
                        style: TextStyle(color: c.text),
                        decoration: field(context.l.whatsItFor),
                      ),
                      const SizedBox(height: 12),
                      Text(context.l.checklistItems, style: label),
                      const SizedBox(height: 6),
                      for (final (i, item) in _items.indexed)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  key: ValueKey('checklist-item-field-$i'),
                                  controller: item,
                                  focusNode: _focus[i],
                                  maxLength: 100,
                                  textInputAction: TextInputAction.next,
                                  onChanged: (_) => setState(() {}),
                                  onSubmitted: (_) => _next(i),
                                  style: TextStyle(color: c.text),
                                  decoration: field(context.l.itemN(i + 1)),
                                ),
                              ),
                              if (_items.length > 1)
                                IconButton(
                                  tooltip: context.l.remove2,
                                  onPressed: () => _remove(i),
                                  icon: Icon(Icons.close_rounded, color: c.textMuted),
                                ),
                            ],
                          ),
                        ),
                      if (_items.length < CreateChecklistDialog.maxItems)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            key: const ValueKey('checklist-add-item'),
                            onPressed: () => setState(() {
                              _items.add(TextEditingController());
                              _focus.add(FocusNode());
                            }),
                            icon: const Icon(Icons.add_rounded),
                            label: Text(context.l.addAnItem),
                          ),
                        ),
                      SwitchListTile(
                        key: const ValueKey('checklist-anyone'),
                        contentPadding: EdgeInsets.zero,
                        value: _anyone,
                        onChanged: (v) => setState(() => _anyone = v),
                        title: Text(context.l.anyoneCanTickItems, style: TextStyle(color: c.text)),
                        subtitle: Text(
                          _anyone ? context.l.everyoneHereCanTickThem : context.l.onlyYouCanTickThem,
                          style: TextStyle(color: c.textMuted, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(error, style: TextStyle(color: c.mention, fontSize: 13)),
                ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l.cancel)),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const ValueKey('checklist-send'),
                    style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
                    onPressed: _ready ? _send : null,
                    child: Text(context.l.post),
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
