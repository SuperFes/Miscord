/// Server settings → Lockdown: during a raid, one switch that stops anyone
/// new getting in and holds back those who just did, until it's lifted or
/// a chosen time.
library;

import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../timeline/composer.dart' show lockdownEnd;
import 'server_setup.dart' show SetupDialog;
import '../l10n.dart';

/// How long it lasts: none until lifted.
List<(String, Duration?)> get lockdownLengths => <(String, Duration?)>[
  (words.untilILiftIt, null),
  ('1 hour', Duration(hours: 1)),
  ('6 hours', Duration(hours: 6)),
  ('1 day', Duration(days: 1)),
  ('3 days', Duration(days: 3)),
];

/// Who counts as a newcomer: joined in the last this many minutes; 0 for
/// nobody held back.
List<(String, int)> get lockdownNewcomers => <(String, int)>[
  (words.nobodyOnlyStopNewPeopleJoining, 0),
  (words.joinedInTheLast10Minutes, 10),
  (words.joinedInTheLastHour, 60),
  (words.joinedInTheLastDay, 24 * 60),
  (words.joinedInTheLastWeek, 7 * 24 * 60),
];

/// What a lockdown that's on says about itself.
String lockdownSummary(ServerLockdown l, {DateTime? now}) {
  final until = l.until;
  final end = until == null
      ? 'until it\'s lifted'
      : 'until ${lockdownEnd(DateTime.fromMillisecondsSinceEpoch(until.toInt()), now: now)}';
  final held = switch (l.newcomersMinutes) {
    0 => 'nobody held back',
    final m => 'newcomers from the last ${_span(m)} held back',
  };
  return words.lockedDown(end, held);
}

String _span(int minutes) => switch (minutes) {
  10 => '10 minutes',
  60 => 'hour',
  1440 => 'day',
  10080 => 'week',
  _ => '$minutes minutes',
};

class LockdownDialog extends StatefulWidget {
  const LockdownDialog({
    super.key,
    required this.client,
    required this.serverId,
    required this.serverName,
    this.now = DateTime.now,
  });

  final MiscordClient client;
  final String serverId;
  final String serverName;
  final DateTime Function() now;

  @override
  State<LockdownDialog> createState() => _LockdownDialogState();
}

class _LockdownDialogState extends State<LockdownDialog> {
  ServerLockdown? _state;
  Object? _loadError;
  String? _error;
  bool _busy = false;
  Duration? _length = lockdownLengths[1].$2;
  int _newcomers = 60;

  @override
  void initState() {
    super.initState();
    widget.client
        .serverLockdown(serverId: widget.serverId)
        .then(
          (s) {
            if (!mounted) return;
            setState(() {
              _state = s;
              if (s.active) _newcomers = s.newcomersMinutes;
            });
          },
          onError: (Object e) {
            if (mounted) setState(() => _loadError = e);
          },
        );
  }

  Future<void> _lock() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final length = _length;
      final until = length == null ? null : BigInt.from(widget.now().add(length).millisecondsSinceEpoch);
      final s = await widget.client.lockDown(serverId: widget.serverId, until: until, newcomersMinutes: _newcomers);
      if (mounted) setState(() => _state = s);
    } catch (e) {
      if (mounted) setState(() => _error = context.l.couldntLockItDown(errorText(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _lift() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.client.liftLockdown(serverId: widget.serverId);
      final s = await widget.client.serverLockdown(serverId: widget.serverId);
      if (mounted) setState(() => _state = s);
    } catch (e) {
      if (mounted) setState(() => _error = context.l.couldntLiftIt(errorText(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = _state;
    Text detail(String text) => Text(text, style: TextStyle(color: c.textMuted, fontSize: 13));
    final Widget body;
    if (_loadError != null) {
      body = detail(context.l.couldntLoadIt(errorText(_loadError!)));
    } else if (s == null) {
      body = const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          detail(context.l.forARaidNobodyNewCan),
          const SizedBox(height: 14),
          if (s.active) ...[
            Row(
              children: [
                Icon(Icons.lock_rounded, color: c.mention, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    lockdownSummary(s, now: widget.now()),
                    key: const ValueKey('lockdown-summary'),
                    style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          if (s.canChange) ...[
            Text(
              s.active ? context.l.changeIt : context.l.howLong,
              style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            DropdownButton<Duration?>(
              key: const ValueKey('lockdown-length'),
              isExpanded: true,
              value: _length,
              onChanged: _busy ? null : (v) => setState(() => _length = v),
              items: [for (final (label, d) in lockdownLengths) DropdownMenuItem(value: d, child: Text(label))],
            ),
            const SizedBox(height: 10),
            Text(
              context.l.whoCantPostWhileItLasts,
              style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            DropdownButton<int>(
              key: const ValueKey('lockdown-newcomers'),
              isExpanded: true,
              value: lockdownNewcomers.any((n) => n.$2 == _newcomers) ? _newcomers : 60,
              onChanged: _busy ? null : (v) => setState(() => _newcomers = v ?? 60),
              items: [for (final (label, m) in lockdownNewcomers) DropdownMenuItem(value: m, child: Text(label))],
            ),
            const SizedBox(height: 6),
            detail(context.l.moderatorsCanAlwaysPostMembersWho),
          ] else
            detail(context.l.onlyThoseWhoCanChangeWho),
        ],
      );
    }
    return SetupDialog(
      title: context.l.lockdown,
      subtitle: widget.serverName,
      body: body,
      error: _error,
      busy: _busy,
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(context.l.close)),
        if (s != null && s.canChange && s.active)
          OutlinedButton(
            key: const ValueKey('lockdown-lift'),
            onPressed: _busy ? null : _lift,
            child: Text(context.l.liftIt),
          ),
        if (s != null && s.canChange)
          FilledButton(
            key: const ValueKey('lockdown-start'),
            style: FilledButton.styleFrom(minimumSize: const Size(88, 40), backgroundColor: c.mentionFill),
            onPressed: _busy ? null : _lock,
            child: Text(s.active ? context.l.change2 : context.l.lockItDown),
          ),
      ],
    );
  }
}
