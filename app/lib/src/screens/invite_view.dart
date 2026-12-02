import 'package:material_ui/material_ui.dart';

import '../media.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../timeline/room_view.dart' show RoomHeader;
import '../widgets/avatar.dart';
import '../widgets/home_list.dart';

/// An invite opened in the conversation pane: what it's for, who sent it,
/// and accept / decline / block.
class InviteView extends StatefulWidget {
  const InviteView({
    super.key,
    required this.invite,
    required this.onAccept,
    required this.onDecline,
    this.onBack,
    this.look,
  });

  final Invite invite;
  final Future<void> Function() onAccept;
  final Future<void> Function({required bool block}) onDecline;
  final VoidCallback? onBack;

  /// A server's splash and tagline, when its homeserver lets us see them.
  final Future<ServerLook> Function()? look;

  @override
  State<InviteView> createState() => _InviteViewState();
}

class _InviteViewState extends State<InviteView> {
  bool _busy = false;
  ServerLook? _look;

  @override
  void initState() {
    super.initState();
    if (widget.invite.isServer) {
      final look = widget.look;
      if (look == null) return;
      Future.sync(look).then((look) {
        if (mounted) setState(() => _look = look);
      }, onError: (Object e) => debugPrint('invite look: $e'));
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final invite = widget.invite;
    final inviter = invite.inviterId == null ? null : displayName(invite.inviterId!, invite.inviterName);
    final what = invite.isServer
        ? 'to join a server'
        : invite.isDirect
        ? 'to a direct message'
        : 'to join a room';
    final blockLabel = inviter == null ? null : 'Decline and block $inviter';
    final splash = _look?.splashUrl ?? _look?.bannerUrl;
    return Container(
      color: c.chat,
      child: Column(
        children: [
          RoomHeader(name: inviteName(invite), icon: Icons.mail_outline_rounded, onBack: widget.onBack),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Container(
                    clipBehavior: Clip.antiAlias,
                    padding: EdgeInsets.fromLTRB(24, splash == null ? 28 : 0, 24, 20),
                    decoration: ShapeDecoration(
                      color: c.sidebar,
                      shape: context.shapes.surface(16).copyWith(side: BorderSide(color: c.border)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (splash != null)
                          // The server's splash across the top, its icon over the bottom edge.
                          SizedBox(
                            height: 164,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Positioned(
                                  left: -24,
                                  right: -24,
                                  top: 0,
                                  height: 120,
                                  child: MxcImage(
                                    mxc: splash,
                                    size: 480,
                                    placeholder: ColoredBox(color: c.elevated),
                                  ),
                                ),
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  top: 76,
                                  child: Center(child: InviteAvatar(invite: invite, size: 88)),
                                ),
                              ],
                            ),
                          )
                        else
                          InviteAvatar(invite: invite, size: 88),
                        const SizedBox(height: 16),
                        Text(
                          inviter == null ? 'You were invited $what' : '$inviter invited you $what',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: c.textMuted, fontSize: 13, fontWeight: FontWeight.w500),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          inviteName(invite),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: c.text, fontSize: 22, fontWeight: FontWeight.w800),
                        ),
                        if (_look?.tagline case final tagline?)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              tagline,
                              textAlign: TextAlign.center,
                              style: TextStyle(color: c.textMuted, fontWeight: FontWeight.w500),
                            ),
                          ),
                        if (invite.inviterId case final id? when invite.isDirect)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: SelectableText(id, style: TextStyle(color: c.textFaint, fontSize: 13)),
                          ),
                        if (invite.topic case final topic? when topic.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              topic.trim(),
                              textAlign: TextAlign.center,
                              maxLines: 5,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: c.textMuted, height: 1.4),
                            ),
                          ),
                        const SizedBox(height: 24),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: _busy ? null : () => _run(() => widget.onDecline(block: false)),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 44),
                                  foregroundColor: c.text,
                                  side: BorderSide(color: c.border),
                                ),
                                child: const Text('Decline'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton(
                                onPressed: _busy ? null : () => _run(widget.onAccept),
                                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                                child: _busy
                                    ? const SizedBox.square(
                                        dimension: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : Text(invite.isServer ? 'Join server' : 'Accept'),
                              ),
                            ),
                          ],
                        ),
                        if (blockLabel != null) ...[
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: _busy ? null : () => _run(() => widget.onDecline(block: true)),
                            style: TextButton.styleFrom(foregroundColor: c.mention),
                            child: Text(blockLabel),
                          ),
                        ],
                        if (invite.isServer)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              'Joining also joins the server\'s suggested channels.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: c.textFaint, fontSize: 12),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
