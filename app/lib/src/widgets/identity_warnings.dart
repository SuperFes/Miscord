/// Above a room's composer: members whose identity changed (MSC4153), said
/// plainly until it's acknowledged, as Element does. Someone new to us is
/// trusted as they are; a change after that might be them on a new
/// device with nothing kept, or someone else.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../l10n.dart';

/// What the banner says of [w].
String identityWarningText(IdentityWarning w) {
  final who = w.name ?? w.userId;
  return switch (w.change) {
    IdentityChange.changed =>
      '$who\'s identity changed. They may have signed in again without their old keys, or it may be someone '
          'else. Check with them another way if it matters.',
    IdentityChange.verifiedChanged =>
      '$who\'s identity changed since you verified them. Until you withdraw that verification, messages to '
          'them may not send.',
  };
}

class IdentityWarnings extends StatefulWidget {
  const IdentityWarnings({super.key, required this.client, required this.roomId});

  final MiscordClient client;
  final String roomId;

  @override
  State<IdentityWarnings> createState() => _IdentityWarningsState();
}

class _IdentityWarningsState extends State<IdentityWarnings> {
  List<IdentityWarning> _warnings = const [];
  StreamSubscription<List<IdentityWarning>>? _sub;
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    try {
      _sub = widget.client.watchIdentityWarnings(roomId: widget.roomId).listen((w) {
        if (mounted) setState(() => _warnings = w);
      }, onError: (Object e) => debugPrint('identity warnings: $e'));
    } catch (e) {
      debugPrint('identity warnings: $e');
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _acknowledge(IdentityWarning w) async {
    setState(() => _busy.add(w.userId));
    try {
      await widget.client.acknowledgeIdentity(userId: w.userId);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(context.l.couldntDoIt(errorText(e)))));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(w.userId));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_warnings.isEmpty) return const SizedBox.shrink();
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        children: [
          for (final w in _warnings)
            Container(
              key: ValueKey('identity-${w.userId}'),
              margin: const EdgeInsets.only(top: 6),
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: ShapeDecoration(
                color: (w.change == IdentityChange.verifiedChanged ? c.mention : c.warning).withValues(alpha: 0.12),
                shape: context.shapes.control(),
              ),
              child: Row(
                children: [
                  Icon(
                    w.change == IdentityChange.verifiedChanged ? Icons.gpp_bad_outlined : Icons.shield_outlined,
                    size: 18,
                    color: w.change == IdentityChange.verifiedChanged ? c.mention : c.warning,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(identityWarningText(w), style: TextStyle(color: c.text, fontSize: 13)),
                  ),
                  const SizedBox(width: 6),
                  TextButton(
                    key: ValueKey('identity-ok-${w.userId}'),
                    onPressed: _busy.contains(w.userId) ? null : () => _acknowledge(w),
                    child: Text(w.change == IdentityChange.verifiedChanged ? 'Withdraw verification' : 'OK'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Settings → Privacy: room keys only to sessions their owners verified.
class VerifiedSessionsOnlyTile extends StatefulWidget {
  const VerifiedSessionsOnlyTile({super.key, required this.client});

  final MiscordClient client;

  @override
  State<VerifiedSessionsOnlyTile> createState() => _VerifiedSessionsOnlyTileState();
}

class _VerifiedSessionsOnlyTileState extends State<VerifiedSessionsOnlyTile> {
  late bool _on = _read();
  late final bool _started = _on;

  bool _read() {
    try {
      return widget.client.verifiedSessionsOnly();
    } catch (e) {
      debugPrint('verified sessions: $e');
      return false;
    }
  }

  void _set(bool on) {
    try {
      widget.client.setVerifiedSessionsOnly(only: on);
      setState(() => _on = on);
    } catch (e) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(context.l.couldntChangeIt(errorText(e)))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SwitchListTile(
      key: const ValueKey('verified-sessions-only'),
      contentPadding: EdgeInsets.zero,
      value: _on,
      onChanged: _set,
      title: Text(context.l.onlySessionsTheirOwnersVerified, style: TextStyle(color: c.text)),
      subtitle: Text(
        [
          'Encrypted messages go only to sessions their owner verified, and ones from unverified sessions '
              'aren\'t opened, so a session someone else added to an account can\'t read along. Accounts that '
              'never set up verification, as some bots and bridges, can\'t read what you send.',
          if (_on != _started) 'Takes effect when Miscord next starts.',
        ].join(' '),
        style: TextStyle(color: c.textMuted, fontSize: 13),
      ),
    );
  }
}
