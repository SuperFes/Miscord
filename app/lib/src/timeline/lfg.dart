import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../clock.dart';
import '../errors.dart';
import '../l10n.dart';
import '../rust/api/checklists.dart';
import '../rust/api/client.dart';
import '../rust/api/lfg.dart';
import '../saved.dart';
import '../theme.dart';
import 'send_later.dart';

/// What a group's card asks of the room, by the post's event ID.
typedef LfgActions = ({
  String roomId,

  /// Our user ID.
  String me,
  Future<LfgRoster> Function(String eventId) roster,
  Future<void> Function(String eventId, bool join) join,

  /// Joins and ticks anywhere, to look at ours again.
  Stream<ChecklistTicked> Function() changed,
});

/// One stream per client, shared by every card on screen.
final _changed = Expando<Stream<ChecklistTicked>>();

/// [client]'s group actions in [roomId].
LfgActions lfgActions(MiscordClient client, String roomId) => (
  roomId: roomId,
  me: client.userId() ?? '',
  roster: (eventId) => client.lfgRoster(roomId: roomId, eventId: eventId),
  join: (eventId, join) => client.joinLfg(roomId: roomId, eventId: eventId, join: join),
  changed: () => _changed[client] ??= client.watchChecklistsTicked().asBroadcastStream(),
);

/// When [group] starts, if it has a time.
DateTime? lfgStart(LfgGroup group) => switch (group.atMs) {
  final ms? => DateTime.fromMillisecondsSinceEpoch(ms.toInt()),
  null => null,
};

/// When [group], posted at [postedMs], is over: two hours after its time,
/// or a day after it was posted without one (as the core's `lfg::ends_ms`).
DateTime lfgEnds(LfgGroup group, int postedMs) => switch (lfgStart(group)) {
  final at? => at.add(const Duration(hours: 2)),
  null => DateTime.fromMillisecondsSinceEpoch(postedMs).add(const Duration(days: 1)),
};

/// A post looking for a group: the game, when, who's in and who's waiting,
/// and a button to join or leave, kept up to date as people do.
class LfgCard extends StatefulWidget {
  const LfgCard({
    super.key,
    required this.group,
    required this.eventId,
    required this.postedMs,
    required this.mine,
    required this.nameOf,
    this.actions,
    this.onError,
  });

  final LfgGroup group;
  final String eventId;
  final int postedMs;

  /// We posted it, so we're in it.
  final bool mine;

  final String Function(String userId) nameOf;

  /// Without them, it can only be looked at.
  final LfgActions? actions;
  final ValueChanged<String>? onError;

  @override
  State<LfgCard> createState() => _LfgCardState();
}

class _LfgCardState extends State<LfgCard> {
  LfgRoster? _roster;
  StreamSubscription<ChecklistTicked>? _sub;

  /// Joining or leaving, shown so until the room agrees.
  bool? _pending;

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(LfgCard old) {
    super.didUpdateWidget(old);
    if (old.eventId != widget.eventId || old.actions != widget.actions) {
      _sub?.cancel();
      _roster = null;
      _pending = null;
      _follow();
    }
  }

  void _follow() {
    final actions = widget.actions;
    if (actions == null || widget.eventId.isEmpty) return;
    _load();
    _sub = actions.changed().where((t) => t.eventId == widget.eventId).listen((_) => _load());
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final roster = await widget.actions!.roster(widget.eventId);
      if (!mounted) return;
      setState(() {
        _roster = roster;
        if (_pending == _isIn(roster)) _pending = null;
      });
    } catch (_) {
      // Looked at again with the next join.
    }
  }

  String get _me => widget.actions?.me ?? '';

  bool _isIn(LfgRoster? r) => widget.mine || (r != null && (r.players.contains(_me) || r.waiting.contains(_me)));

  bool get _over => !clock().isBefore(lfgEnds(widget.group, widget.postedMs));

  Future<void> _toggle() async {
    final join = !(_pending ?? _isIn(_roster));
    final actions = widget.actions!;
    final saved = SavedScope.read(context);
    final start = lfgStart(widget.group);
    setState(() => _pending = join);
    try {
      await actions.join(widget.eventId, join);
      // The ping when it's time: a reminder of the post, on every device
      // of ours, as saved messages' are.
      if (saved != null && start != null && start.isAfter(clock())) {
        await saved.setReminder(actions.roomId, widget.eventId, join ? start : null);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _pending = null);
      widget.onError?.call(errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final group = widget.group;
    final roster = _roster;
    final players = roster?.players ?? [?widget.mine ? _me : null];
    final waiting = roster?.waiting ?? const <String>[];
    final isIn = _pending ?? _isIn(roster);
    final full = players.length >= group.slots;
    final over = _over;
    final start = lfgStart(group);
    final status = [
      if (start != null) formatSendAt(context, start),
      context.l.lfgNOfM(players.length, group.slots),
      if (over) context.l.lfgOver else if (full) context.l.lfgFull,
    ].join(' · ');
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: ShapeDecoration(
          color: c.panel,
          shape: context.shapes.surface().copyWith(side: BorderSide(color: c.border)),
        ),
        child: Opacity(
          opacity: over ? 0.6 : 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.sports_esports_rounded, size: 18, color: c.accent),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      group.game,
                      style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '${context.l.lookingForGroup} · $status',
                key: const ValueKey('lfg-status'),
                style: TextStyle(color: c.textMuted, fontSize: 12.5),
              ),
              if (group.note case final note?) ...[
                const SizedBox(height: 6),
                Text(note, style: TextStyle(color: c.text)),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final p in players) _Seat(name: widget.nameOf(p), me: p == _me),
                  for (var i = players.length; i < group.slots && i < players.length + 8; i++) const _Seat(),
                ],
              ),
              if (waiting.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  context.l.lfgWaiting(waiting.map(widget.nameOf).join(', ')),
                  style: TextStyle(color: c.textMuted, fontSize: 12.5),
                ),
              ],
              if (!over && widget.actions != null && widget.eventId.isNotEmpty) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: widget.mine
                      ? Text(context.l.lfgYouPosted, style: TextStyle(color: c.textMuted, fontSize: 12.5))
                      : isIn
                      ? OutlinedButton(
                          key: const ValueKey('lfg-leave'),
                          onPressed: _toggle,
                          child: Text(context.l.lfgLeave),
                        )
                      : FilledButton(
                          key: const ValueKey('lfg-join'),
                          onPressed: _toggle,
                          child: Text(full ? context.l.lfgJoinWaitlist : context.l.lfgJoin),
                        ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A seat: someone's name, or empty.
class _Seat extends StatelessWidget {
  const _Seat({this.name, this.me = false});

  final String? name;
  final bool me;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: ShapeDecoration(
        color: name == null ? null : (me ? c.accent.withValues(alpha: 0.18) : c.sidebar),
        shape: StadiumBorder(side: BorderSide(color: name == null ? c.border : Colors.transparent)),
      ),
      child: Text(name ?? '—', style: TextStyle(color: name == null ? c.textFaint : c.text, fontSize: 13)),
    );
  }
}

/// Asks for a new group and posts it to [roomId] (in [thread]); with a
/// time, we're reminded of it then.
Future<void> showCreateLfg(
  BuildContext context, {
  required MiscordClient client,
  required String roomId,
  String? thread,
}) {
  final saved = SavedScope.read(context);
  return showDialog<void>(
    context: context,
    builder: (_) => CreateLfgDialog(
      send: (game, slots, at, note) async {
        final id = await client.sendLfg(
          roomId: roomId,
          thread: thread,
          game: game,
          slots: slots,
          atMs: at == null ? null : BigInt.from(at.millisecondsSinceEpoch),
          note: note,
        );
        if (at != null) await saved?.setReminder(roomId, id, at);
      },
    ),
  );
}

class CreateLfgDialog extends StatefulWidget {
  const CreateLfgDialog({super.key, required this.send});

  final Future<void> Function(String game, int slots, DateTime? at, String? note) send;

  /// As the core allows.
  static const minSlots = 2;
  static const maxSlots = 50;

  @override
  State<CreateLfgDialog> createState() => _CreateLfgDialogState();
}

class _CreateLfgDialogState extends State<CreateLfgDialog> {
  final _game = TextEditingController();
  final _note = TextEditingController();
  int _slots = 4;
  DateTime? _at;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _game.dispose();
    _note.dispose();
    super.dispose();
  }

  bool get _ready => _game.text.trim().isNotEmpty && !_sending;

  Future<void> _pickTime() async {
    final at = await pickDayAndTime(context, initial: _at);
    if (at != null && mounted) setState(() => _at = at);
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final note = _note.text.trim();
      await widget.send(_game.text.trim(), _slots, _at, note.isEmpty ? null : note);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = context.l.couldntPostTheGroup(errorText(e));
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
                context.l.lookingForGroup,
                style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(context.l.lfgGame, style: label),
                      const SizedBox(height: 6),
                      TextField(
                        key: const ValueKey('lfg-game'),
                        controller: _game,
                        autofocus: true,
                        maxLength: 100,
                        onChanged: (_) => setState(() {}),
                        style: TextStyle(color: c.text),
                        decoration: field(context.l.lfgGameHint),
                      ),
                      const SizedBox(height: 12),
                      Text(context.l.lfgPlayers, style: label),
                      Row(
                        children: [
                          IconButton(
                            key: const ValueKey('lfg-fewer'),
                            tooltip: '−',
                            onPressed: _slots > CreateLfgDialog.minSlots ? () => setState(() => _slots--) : null,
                            icon: const Icon(Icons.remove_rounded),
                          ),
                          Expanded(
                            child: Text(
                              context.l.lfgPlayersIncludingYou(_slots),
                              key: const ValueKey('lfg-slots'),
                              textAlign: TextAlign.center,
                              style: TextStyle(color: c.text),
                            ),
                          ),
                          IconButton(
                            key: const ValueKey('lfg-more'),
                            tooltip: '+',
                            onPressed: _slots < CreateLfgDialog.maxSlots ? () => setState(() => _slots++) : null,
                            icon: const Icon(Icons.add_rounded),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(context.l.lfgWhen, style: label),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(switch (_at) {
                              final at? => formatSendAt(context, at),
                              null => context.l.lfgWhenever,
                            }, style: TextStyle(color: c.text)),
                          ),
                          if (_at != null)
                            IconButton(
                              tooltip: context.l.remove2,
                              onPressed: () => setState(() => _at = null),
                              icon: Icon(Icons.close_rounded, color: c.textMuted),
                            ),
                          TextButton(
                            key: const ValueKey('lfg-time'),
                            onPressed: _pickTime,
                            child: Text(context.l.lfgPickATime),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(context.l.lfgNote, style: label),
                      const SizedBox(height: 6),
                      TextField(
                        key: const ValueKey('lfg-note'),
                        controller: _note,
                        maxLength: 300,
                        minLines: 1,
                        maxLines: 4,
                        style: TextStyle(color: c.text),
                        decoration: field(context.l.lfgNoteHint),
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
                    key: const ValueKey('lfg-send'),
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
