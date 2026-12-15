import 'package:material_ui/material_ui.dart';

import '../clock.dart';
import '../errors.dart';
import '../profiles.dart';
import '../rust/api/client.dart';
import '../rust/api/timeline_types.dart';
import '../rust/api/verification.dart';
import '../theme.dart';
import 'avatar.dart' show displayName;
import 'emoji_verification.dart';
import 'verification_dock.dart';
import '../l10n.dart';

/// How long a verification request can be taken up, as the spec has it.
const verificationRequestLife = Duration(minutes: 10);

/// A request in a chat to verify by comparing emoji, where other apps show
/// "your client does not support in-chat key verification": who asked whom,
/// and a way to pick it up while it's going, verify anew once it's over,
/// or that they're verified already.
class VerificationRequestCard extends StatefulWidget {
  const VerificationRequestCard({super.key, required this.client, required this.event, required this.to, this.dock});

  final MiscordClient client;

  /// The request message: its sender asked, its ID is the request's.
  final EventEntry event;

  /// Who was asked.
  final String to;

  /// Where verifying goes; the app's when null.
  final VerificationDock? dock;

  @override
  State<VerificationRequestCard> createState() => _VerificationRequestCardState();
}

class _VerificationRequestCardState extends State<VerificationRequestCard> {
  /// Whether we've verified them: null while asking, or when they have
  /// nothing to verify.
  bool? _verified;
  bool _loaded = false;

  /// The request, still going.
  SessionVerification? _going;

  String? get _me => widget.client.userId();
  bool get _mine => widget.event.sender == _me;

  /// Who's on the other side, if we're in it at all.
  String? get _other => _mine
      ? widget.to
      : widget.to == _me
      ? widget.event.sender
      : null;

  String? get _flowId => switch (widget.event.id) {
    ItemId_Event(:final field0) => field0,
    _ => null,
  };

  VerificationDock get _dock => widget.dock ?? verificationDock;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final other = _other;
    if (other == null) return;
    final sent = DateTime.fromMillisecondsSinceEpoch(widget.event.timestampMs.toInt());
    final flow = _flowId;
    try {
      final (verified, going) = await (
        widget.client.userVerified(userId: other),
        // An old one is over, and not worth asking about.
        flow == null || clock().difference(sent) > verificationRequestLife
            ? Future<SessionVerification?>.value()
            : widget.client.resumeVerification(userId: other, flowId: flow),
      ).wait;
      if (mounted) {
        setState(() {
          _verified = verified;
          _going = going;
        });
      }
    } catch (e) {
      debugPrint('verification card: $e');
    } finally {
      if (mounted) setState(() => _loaded = true);
    }
  }

  String _name(String userId) {
    final profiles = ProfileScope.maybeOf(context);
    if (userId == widget.event.sender) return displayName(userId, widget.event.senderName);
    return displayName(userId, profiles?.of(userId)?.displayName);
  }

  void _open() {
    final other = _other!;
    final going = _going;
    try {
      _dock.show(
        flow: going != null
            ? Future.value(RustVerificationFlow(going))
            : widget.client.verifyUser(userId: other).then(RustVerificationFlow.new),
        other: _name(other),
        id: going?.flowId(),
      );
    } catch (e) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final other = _other;
    final title = _mine
        ? 'You asked ${_name(widget.to)} to verify'
        : other != null
        ? '${_name(widget.event.sender)} wants to verify you'
        : '${_name(widget.event.sender)} asked ${_name(widget.to)} to verify';
    final going = _going != null;
    final Widget? action = switch (other) {
      null => null,
      _ when !_loaded => null,
      _ when going => FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
        onPressed: _open,
        icon: const Icon(Icons.compare_arrows_rounded, size: 18),
        label: Text(_mine ? 'Open' : 'Verify'),
      ),
      _ when _verified == true => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.verified_user_rounded, size: 18, color: c.online),
          const SizedBox(width: 6),
          Text(
            context.l.verified,
            style: TextStyle(color: c.online, fontWeight: FontWeight.w600),
          ),
        ],
      ),
      _ when _verified == false => OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 36)),
        onPressed: _open,
        icon: const Icon(Icons.verified_user_outlined, size: 18),
        label: Text(context.l.verify),
      ),
      _ => null,
    };
    return Container(
      constraints: const BoxConstraints(maxWidth: 440),
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.all(12),
      decoration: ShapeDecoration(
        color: c.panel,
        shape: context.shapes.surface(10).copyWith(side: BorderSide(color: c.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: ShapeDecoration(color: c.accent.withValues(alpha: 0.16), shape: context.shapes.icon(40)),
            child: Icon(Icons.verified_user_outlined, color: c.accent, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  going
                      ? 'Compare emoji together, in person or on a call, so you know nobody\'s in between.'
                      : 'By comparing emoji, so they know nobody\'s in between.',
                  style: TextStyle(color: c.textMuted, fontSize: 13, height: 1.35),
                ),
                if (action != null) ...[const SizedBox(height: 10), action],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
