import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../clock.dart';
import '../rust/api/client.dart';
import '../rust/api/timeline_types.dart';
import '../theme.dart';
import 'send_later.dart' show formatSendAt;

/// How long a new poll runs, as Discord offers: null for until it's ended.
const pollDurations = <(String, Duration?)>[
  ('1 hour', Duration(hours: 1)),
  ('4 hours', Duration(hours: 4)),
  ('8 hours', Duration(hours: 8)),
  ('24 hours', Duration(hours: 24)),
  ('3 days', Duration(days: 3)),
  ('1 week', Duration(days: 7)),
  ('Until I end it', null),
];

/// Whether a poll's results show: as votes come in, or once it's over.
bool pollResultsShown(Poll poll) => poll.disclosed || poll.ended;

/// What tapping [answerId] makes our vote: in a single choice poll, that
/// answer (or none, tapping it again); in a multiple choice one, it's
/// added or taken off, up to the most allowed.
List<String>? voteAfterTap(Poll poll, String answerId) {
  final mine = [
    for (final a in poll.answers)
      if (a.mine) a.id,
  ];
  if (poll.maxSelections <= 1) return mine.contains(answerId) ? const [] : [answerId];
  if (mine.contains(answerId)) return [...mine]..remove(answerId);
  if (mine.length >= poll.maxSelections) return null;
  return [...mine, answerId];
}

/// A poll in the timeline: its answers to vote for, and their results.
class PollCard extends StatelessWidget {
  const PollCard({super.key, required this.poll, required this.mine, this.onVote, this.onEnd});

  final Poll poll;

  /// We made it, so we may end it.
  final bool mine;

  /// Votes with these answers; none when voting isn't possible here.
  final ValueChanged<List<String>>? onVote;
  final VoidCallback? onEnd;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shown = pollResultsShown(poll);
    final most = poll.answers.fold<int>(0, (m, a) => a.votes > m ? a.votes : m);
    final total = poll.answers.fold<int>(0, (t, a) => t + a.votes);
    final canVote = onVote != null && !poll.ended;
    final ends = poll.endsAt == null ? null : DateTime.fromMillisecondsSinceEpoch(poll.endsAt!.toInt());
    final rule = poll.maxSelections <= 1 ? 'Pick one' : 'Pick up to ${poll.maxSelections}';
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
                  child: Icon(Icons.poll_rounded, size: 18, color: c.accent),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    poll.question,
                    style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              [
                if (poll.anonymous != null) 'Anonymous',
                poll.ended
                    ? 'Final results'
                    : shown
                    ? rule
                    : '$rule · results show when it ends',
              ].join(' · '),
              style: TextStyle(color: c.textMuted, fontSize: 12.5),
            ),
            const SizedBox(height: 10),
            for (final a in poll.answers)
              _AnswerRow(
                answer: a,
                multiple: poll.maxSelections > 1,
                shown: shown,
                fraction: total == 0 ? 0 : a.votes / total,
                winner: poll.ended && most > 0 && a.votes == most,
                onTap: canVote
                    ? () {
                        final vote = voteAfterTap(poll, a.id);
                        if (vote != null) onVote!(vote);
                      }
                    : null,
              ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    [
                      poll.voters == 1 ? '1 vote' : '${poll.voters} votes',
                      if (poll.ended)
                        'Ended'
                      else if (ends != null)
                        ends.isAfter(clock()) ? 'Ends ${formatSendAt(context, ends)}' : 'Ending',
                    ].join(' · '),
                    style: TextStyle(color: c.textFaint, fontSize: 12.5),
                  ),
                ),
                if (mine && !poll.ended && onEnd != null)
                  TextButton(
                    onPressed: onEnd,
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    child: const Text('End poll'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AnswerRow extends StatelessWidget {
  const _AnswerRow({
    required this.answer,
    required this.multiple,
    required this.shown,
    required this.fraction,
    required this.winner,
    required this.onTap,
  });

  final PollAnswer answer;
  final bool multiple;
  final bool shown;
  final double fraction;
  final bool winner;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final picked = answer.mine;
    final icon = multiple
        ? (picked ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded)
        : (picked ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: c.elevated,
        shape: context.shapes.control().copyWith(
          side: BorderSide(color: picked ? c.accent : (winner ? c.online : Colors.transparent)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            children: [
              if (shown)
                Positioned.fill(
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: fraction,
                    child: ColoredBox(color: (winner ? c.online : c.accent).withValues(alpha: 0.18)),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 9, 12, 9),
                child: Row(
                  children: [
                    Icon(icon, size: 18, color: picked ? c.accent : c.textMuted),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        answer.text,
                        style: TextStyle(color: c.text, fontWeight: winner ? FontWeight.w700 : FontWeight.w500),
                      ),
                    ),
                    if (shown) ...[
                      const SizedBox(width: 8),
                      Text(
                        '${(fraction * 100).round()}%',
                        style: TextStyle(color: c.textMuted, fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(width: 6),
                      Text('${answer.votes}', style: TextStyle(color: c.textFaint, fontSize: 12.5)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What an anonymous poll's card asks its counter, by the poll's event ID
/// and the counter's address.
typedef AnonymousPollActions = ({
  Future<PollTally> Function(String eventId, String counter) tally,
  Future<PollTally> Function(String eventId, String counter, List<String> answers) vote,
  Future<PollTally> Function(String eventId, String counter) end,
});

/// [poll] with an anonymous poll's [tally] in place of the room's votes,
/// which are only other apps' and don't count.
Poll withTally(Poll poll, PollTally? tally) => Poll(
  question: poll.question,
  answers: [
    for (final a in poll.answers)
      PollAnswer(id: a.id, text: a.text, votes: tally?.answers?[a.id] ?? 0, mine: tally?.mine.contains(a.id) ?? false),
  ],
  maxSelections: poll.maxSelections,
  disclosed: tally?.answers != null,
  ended: poll.ended || (tally?.ended ?? false),
  voters: tally?.voters ?? 0,
  endsAt: poll.endsAt,
  anonymous: poll.anonymous,
);

/// An anonymous poll: its totals from its counter, looked at again every
/// so often while it's on screen, and votes sent there.
class AnonymousPollCard extends StatefulWidget {
  const AnonymousPollCard({
    super.key,
    required this.poll,
    required this.eventId,
    required this.mine,
    required this.actions,
    this.onEnded,
    this.onError,
  });

  final Poll poll;
  final String eventId;
  final bool mine;
  final AnonymousPollActions actions;

  /// Ended at the counter: the room hears of it too.
  final VoidCallback? onEnded;
  final ValueChanged<String>? onError;

  /// How often the totals are looked at again.
  static const refresh = Duration(seconds: 20);

  @override
  State<AnonymousPollCard> createState() => _AnonymousPollCardState();
}

class _AnonymousPollCardState extends State<AnonymousPollCard> {
  PollTally? _tally;
  Timer? _timer;

  String get _counter => widget.poll.anonymous!;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(AnonymousPollCard.refresh, (_) {
      if (!(_tally?.ended ?? widget.poll.ended)) _load();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() => _run(() => widget.actions.tally(widget.eventId, _counter), quiet: true);

  Future<void> _run(Future<PollTally> Function() ask, {bool quiet = false}) async {
    try {
      final tally = await ask();
      if (mounted) setState(() => _tally = tally);
    } catch (e) {
      if (!quiet) widget.onError?.call('$e');
    }
  }

  @override
  Widget build(BuildContext context) => PollCard(
    poll: withTally(widget.poll, _tally),
    mine: widget.mine,
    onVote: (answers) => _run(() => widget.actions.vote(widget.eventId, _counter, answers)),
    onEnd: () async {
      await _run(() => widget.actions.end(widget.eventId, _counter));
      widget.onEnded?.call();
    },
  );
}

/// Asks for a new poll and sends it to [roomId] (in [thread]).
Future<void> showCreatePoll(
  BuildContext context, {
  required MiscordClient client,
  required String roomId,
  String? thread,
}) => showDialog<void>(
  context: context,
  builder: (_) => CreatePollDialog(client: client, roomId: roomId, thread: thread),
);

class CreatePollDialog extends StatefulWidget {
  const CreatePollDialog({super.key, required this.client, required this.roomId, this.thread});

  final MiscordClient client;
  final String roomId;
  final String? thread;

  @override
  State<CreatePollDialog> createState() => _CreatePollDialogState();
}

class _CreatePollDialogState extends State<CreatePollDialog> {
  static const maxAnswers = 10;

  final _question = TextEditingController();
  final _answers = [TextEditingController(), TextEditingController()];
  bool _multiple = false;
  bool _hidden = false;
  bool _anonymous = false;

  /// Our server counts anonymous votes: the switch for them shows.
  bool _canBeAnonymous = false;

  @override
  void initState() {
    super.initState();
    Future.sync(widget.client.anonymousPolls).then((can) {
      if (mounted) setState(() => _canBeAnonymous = can);
    }, onError: (_) {});
  }

  Duration? _duration = const Duration(hours: 24);
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _question.dispose();
    for (final a in _answers) {
      a.dispose();
    }
    super.dispose();
  }

  bool get _ready =>
      _question.text.trim().isNotEmpty && _answers.where((a) => a.text.trim().isNotEmpty).length >= 2 && !_sending;

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    final answers = [
      for (final a in _answers)
        if (a.text.trim().isNotEmpty) a.text.trim(),
    ];
    try {
      await widget.client.sendPoll(
        roomId: widget.roomId,
        thread: widget.thread,
        question: _question.text.trim(),
        answers: answers,
        maxSelections: _multiple ? answers.length : 1,
        disclosed: !_hidden,
        endsAt: switch (_duration) {
          null => null,
          final d => BigInt.from(clock().add(d).millisecondsSinceEpoch),
        },
        anonymous: _anonymous,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = 'Couldn\'t send the poll: $e';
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
    );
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
                'Create a poll',
                style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('QUESTION', style: _label(c)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: _question,
                        autofocus: true,
                        maxLength: 300,
                        onChanged: (_) => setState(() {}),
                        style: TextStyle(color: c.text),
                        decoration: field('What do you want to ask?'),
                      ),
                      Text('ANSWERS', style: _label(c)),
                      const SizedBox(height: 6),
                      for (final (i, a) in _answers.indexed)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: a,
                                  maxLength: 55,
                                  onChanged: (_) => setState(() {}),
                                  style: TextStyle(color: c.text),
                                  decoration: field('Answer ${i + 1}').copyWith(counterText: ''),
                                ),
                              ),
                              if (_answers.length > 2)
                                IconButton(
                                  tooltip: 'Remove answer',
                                  onPressed: () => setState(() => _answers.removeAt(i).dispose()),
                                  icon: Icon(Icons.close_rounded, color: c.textMuted),
                                ),
                            ],
                          ),
                        ),
                      if (_answers.length < maxAnswers)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: () => setState(() => _answers.add(TextEditingController())),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Add another answer'),
                          ),
                        ),
                      const SizedBox(height: 8),
                      Text('DURATION', style: _label(c)),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<Duration?>(
                        initialValue: _duration,
                        decoration: field(''),
                        dropdownColor: c.elevated,
                        items: [for (final (label, d) in pollDurations) DropdownMenuItem(value: d, child: Text(label))],
                        onChanged: (d) => setState(() => _duration = d),
                      ),
                      const SizedBox(height: 4),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _multiple,
                        onChanged: (v) => setState(() => _multiple = v),
                        title: Text('Allow more than one answer', style: TextStyle(color: c.text)),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _hidden,
                        onChanged: (v) => setState(() => _hidden = v),
                        title: Text('Show results only when it ends', style: TextStyle(color: c.text)),
                      ),
                      if (_canBeAnonymous)
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _anonymous,
                          onChanged: (v) => setState(() => _anonymous = v),
                          title: Text('Anonymous', style: TextStyle(color: c.text)),
                          subtitle: Text(
                            'Your server counts the votes and shows only the totals. '
                            'Votes from apps other than Miscord won\'t count.',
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
                  TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
                    onPressed: _ready ? _send : null,
                    child: Text(_sending ? 'Posting…' : 'Post'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  TextStyle _label(MiscordColors c) =>
      TextStyle(color: c.textMuted, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.4);
}
