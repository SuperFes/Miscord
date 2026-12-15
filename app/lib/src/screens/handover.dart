import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../jobs.dart';
import '../rust/api/account_export.dart';
import '../rust/api/account_handover.dart';
import '../rust/api/client.dart';
import '../theme.dart';
import 'account_data.dart' show SettingsPageScaffold;
import '../l10n.dart';

/// Whether [text] looks like a Matrix ID: `@name:server`.
bool looksLikeUserId(String text) => RegExp(r'^@[^:\s]+:[^\s]+$').hasMatch(text.trim());

Widget _heading(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.only(bottom: 8),
  child: Text(
    text.toUpperCase(),
    style: TextStyle(color: context.colors.textFaint, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
  ),
);

/// On the old account: moving to a new one while this one's still signed
/// in. And on the new: accepting what the old one asked it into.
class HandoverSection extends StatefulWidget {
  const HandoverSection({super.key, required this.client, required this.ownUserId, this.ownAccounts = const []});

  final MiscordClient client;
  final String ownUserId;

  /// This device's other accounts, by Matrix ID: offered to move to, and
  /// whose invites can be accepted all at once.
  final List<String> ownAccounts;

  @override
  State<HandoverSection> createState() => _HandoverSectionState();
}

class _HandoverSectionState extends State<HandoverSection> {
  final _to = TextEditingController();
  int _waiting = 0;
  bool _accepting = false;
  String? _accepted;

  @override
  void initState() {
    super.initState();
    _countInvites();
  }

  @override
  void dispose() {
    _to.dispose();
    super.dispose();
  }

  Future<void> _countInvites() async {
    if (widget.ownAccounts.isEmpty) return;
    try {
      final n = await widget.client.handoverInvites(from: widget.ownAccounts);
      if (mounted) setState(() => _waiting = n);
    } catch (_) {}
  }

  Future<void> _acceptAll() async {
    setState(() => _accepting = true);
    try {
      final result = await widget.client.acceptHandover(from: widget.ownAccounts);
      if (!mounted) return;
      setState(() {
        _waiting = 0;
        _accepted = result.failed == 0
            ? 'Joined ${result.joined}.'
            : context.l.joinedCouldntBeTheyreStillIn(result.joined, result.failed);
      });
    } finally {
      if (mounted) setState(() => _accepting = false);
    }
  }

  bool get _ready {
    final to = _to.text.trim();
    return looksLikeUserId(to) && to != widget.ownUserId;
  }

  void _move() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => HandoverScreen(client: widget.client, ownUserId: widget.ownUserId, to: _to.text.trim()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final muted = TextStyle(color: c.textMuted, height: 1.4);
    final others = widget.ownAccounts.where((a) => a != widget.ownUserId).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_waiting > 0 || _accepted != null) ...[
          _heading(context, context.l.invitesFromYourOtherAccount),
          if (_accepted case final accepted?)
            Text(
              accepted,
              key: const ValueKey('handover-accepted'),
              style: TextStyle(color: c.text, height: 1.4),
            )
          else ...[
            Text(
              'Your other account on this device asked this one into ${_waiting == 1 ? '1 place' : '$_waiting places'}: '
              'its servers, channels and direct messages.',
              style: muted,
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                key: const ValueKey('handover-accept'),
                onPressed: _accepting ? null : _acceptAll,
                icon: _accepting
                    ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.done_all_rounded, size: 18),
                label: Text(_accepting ? 'Joining…' : context.l.acceptThemAll),
              ),
            ),
          ],
          const SizedBox(height: 32),
        ],
        _heading(context, context.l.moveToAnotherAccount),
        Text(context.l.withThisAccountStillSignedIn, style: muted),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('handover-to'),
          controller: _to,
          autocorrect: false,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(labelText: context.l.yourNewAccount, hintText: '@you:example.org'),
        ),
        if (others.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final id in others)
                ActionChip(
                  key: ValueKey('handover-own-$id'),
                  avatar: const Icon(Icons.person_rounded, size: 16),
                  label: Text(id),
                  onPressed: () => setState(() => _to.text = id),
                ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            key: const ValueKey('handover-next'),
            onPressed: _ready ? _move : null,
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: Text(context.l.chooseWhatToMove),
          ),
        ),
      ],
    );
  }
}

enum _Stage { choosing, running, done }

/// Choosing where the new account is asked into, asking, and what came of
/// each.
class HandoverScreen extends StatefulWidget {
  const HandoverScreen({super.key, required this.client, required this.ownUserId, required this.to});

  final MiscordClient client;
  final String ownUserId;
  final String to;

  @override
  State<HandoverScreen> createState() => _HandoverScreenState();
}

class _HandoverScreenState extends State<HandoverScreen> {
  late final List<HandoverStep> _steps = widget.client.handoverSteps();
  late final Set<String> _picked = {for (final s in _steps) s.roomId};
  bool _give = true;
  _Stage _stage = _Stage.choosing;
  final Map<String, HandedOn> _done = {};
  final Map<String, String> _errors = {};

  /// Told to stop, by leaving while it ran.
  bool _stopped = false;

  Future<void> _run() async {
    setState(() => _stage = _Stage.running);
    for (final step in _steps.where((s) => _picked.contains(s.roomId))) {
      if (_stopped) return;
      try {
        final result = await widget.client.handOnRoom(roomId: step.roomId, to: widget.to, give: _give);
        _done[step.roomId] = result;
      } catch (e) {
        _errors[step.roomId] = errorText(e);
      }
      if (mounted) setState(() {});
    }
    if (mounted) setState(() => _stage = _Stage.done);
  }

  String? _note(HandedOn r) {
    final given = [
      if (r.level != null) 'given your level',
      if (r.roles > 0) r.roles == 1 ? 'your role' : 'your ${r.roles} roles',
    ];
    final extra = given.isEmpty ? '' : ', ${given.join(' and ')}';
    return switch (r.reach) {
      HandoverReach_Invited() => 'Invited$extra',
      HandoverReach_AlreadyIn() => context.l.alreadyThere(extra),
      HandoverReach_NoPower() => context.l.onlySomeMembersMayInviteHere,
      HandoverReach_Failed(:final field0) => 'Couldn\'t: $field0',
    };
  }

  Widget _step(HandoverStep s) {
    final c = context.colors;
    final icon = switch (s.kind) {
      ExportedRoomKind.server => Icons.dns_rounded,
      ExportedRoomKind.direct => Icons.person_rounded,
      ExportedRoomKind.room => Icons.tag_rounded,
    };
    final title = Text(
      s.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: c.text),
    );
    final where = s.server == null ? null : Text(s.server!, style: TextStyle(color: c.textFaint, fontSize: 12));
    if (_stage == _Stage.choosing) {
      return CheckboxListTile(
        key: ValueKey('handover-step-${s.roomId}'),
        contentPadding: EdgeInsets.only(left: s.server == null ? 0 : 24),
        controlAffinity: ListTileControlAffinity.leading,
        secondary: Icon(icon, color: c.textMuted, size: 20),
        title: title,
        subtitle: where,
        value: _picked.contains(s.roomId),
        onChanged: (on) => setState(() => on == true ? _picked.add(s.roomId) : _picked.remove(s.roomId)),
      );
    }
    if (!_picked.contains(s.roomId)) return const SizedBox.shrink();
    final result = _done[s.roomId];
    final error = _errors[s.roomId];
    final ok = result != null && (result.reach is HandoverReach_Invited || result.reach is HandoverReach_AlreadyIn);
    final Widget lead = switch ((result, error)) {
      (null, null) => const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
      _ when ok => Icon(Icons.check_circle_rounded, color: c.online),
      (HandedOn(reach: HandoverReach_NoPower()), _) => Icon(Icons.mail_outline_rounded, color: c.warning),
      _ => Icon(Icons.error_outline_rounded, color: c.mention),
    };
    final note = error != null ? 'Couldn\'t: $error' : (result == null ? null : _note(result));
    return ListTile(
      key: ValueKey('handover-step-${s.roomId}'),
      contentPadding: EdgeInsets.only(left: s.server == null ? 0 : 24),
      leading: lead,
      title: title,
      subtitle: note == null ? null : Text(note, style: TextStyle(color: c.textMuted)),
    );
  }

  @override
  Widget build(BuildContext context) => LeaveGuard(
    running: _stage == _Stage.running,
    title: context.l.stopMoving,
    body: context.l.roomsAlreadyHandedOnStaySo,
    onStop: () => _stopped = true,
    child: _page(context),
  );

  Widget _page(BuildContext context) {
    final c = context.colors;
    final total = _picked.length;
    final finished = _done.length + _errors.length;
    return SettingsPageScaffold(
      title: context.l.moveToAnotherAccount,
      action: switch (_stage) {
        _Stage.choosing => FilledButton(
          key: const ValueKey('handover-run'),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: _picked.isEmpty ? null : _run,
          child: Text(context.l.move),
        ),
        _Stage.running => null,
        _Stage.done => FilledButton(
          key: const ValueKey('handover-close'),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: () => Navigator.pop(context),
          child: Text(context.l.done),
        ),
      },
      children: [
        Text(
          context.l.fromToEachPlaceGetsAn(widget.ownUserId, widget.to),
          style: TextStyle(color: c.textMuted, height: 1.4),
        ),
        if (_stage == _Stage.running && total > 0) ...[
          const SizedBox(height: 12),
          LinearProgressIndicator(value: finished / total),
          const SizedBox(height: 4),
          Text('$finished of $total', style: TextStyle(color: c.textMuted, fontSize: 12)),
        ],
        const SizedBox(height: 8),
        if (_stage == _Stage.choosing)
          SwitchListTile(
            key: const ValueKey('handover-give'),
            contentPadding: EdgeInsets.zero,
            title: Text(context.l.giveItYourRolesAndPower, style: TextStyle(color: c.text)),
            subtitle: Text(context.l.whereYouCanTheLevelYou, style: TextStyle(color: c.textMuted, height: 1.4)),
            value: _give,
            onChanged: (on) => setState(() => _give = on),
          ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _heading(context, context.l.serversChannelsAndDirectMessages)),
            if (_stage == _Stage.choosing)
              TextButton(
                onPressed: () => setState(() {
                  if (_picked.length == _steps.length) {
                    _picked.clear();
                  } else {
                    _picked.addAll(_steps.map((s) => s.roomId));
                  }
                }),
                child: Text(_picked.length == _steps.length ? context.l.none : context.l.all),
              ),
          ],
        ),
        if (_steps.isEmpty) Text(context.l.thisAccountIsntInAnythingYet, style: TextStyle(color: c.textMuted)),
        for (final s in _steps) _step(s),
        if (_stage == _Stage.done) ...[
          const SizedBox(height: 16),
          Text(
            context.l.nowOpenSwitchToItOr(widget.to),
            key: const ValueKey('handover-next-steps'),
            style: TextStyle(color: c.text, height: 1.4),
          ),
        ],
      ],
    );
  }
}
