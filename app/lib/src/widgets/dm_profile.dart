import 'package:material_ui/material_ui.dart';

import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'home_list.dart' show ServerIcon;
import 'profile_card.dart';
import '../l10n.dart';

/// Beside a one-to-one DM, as in Discord: the other person's profile and
/// the servers you're both in.
class DmProfilePanel extends StatefulWidget {
  const DmProfilePanel({super.key, required this.client, required this.user, this.onOpenServer});

  final MiscordClient client;
  final KnownUser user;

  /// Opens a server from the mutual ones; they aren't tappable without it.
  final ValueChanged<String>? onOpenServer;

  @override
  State<DmProfilePanel> createState() => _DmProfilePanelState();
}

class _DmProfilePanelState extends State<DmProfilePanel> {
  List<MutualServer>? _mutual;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(DmProfilePanel old) {
    super.didUpdateWidget(old);
    if (old.user.userId != widget.user.userId) _load();
  }

  Future<void> _load() async {
    final userId = widget.user.userId;
    setState(() => _mutual = null);
    try {
      final mutual = await widget.client.mutualServers(userId: userId);
      if (mounted && widget.user.userId == userId) setState(() => _mutual = mutual);
    } catch (e) {
      debugPrint('mutual servers with $userId: $e');
      if (mounted && widget.user.userId == userId) setState(() => _mutual = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final mutual = _mutual;
    return Container(
      width: 300,
      margin: const EdgeInsets.fromLTRB(0, 8, 8, 8),
      child: ListView(
        children: [
          ProfileCard(
            key: ValueKey(widget.user.userId),
            user: widget.user,
            load: () => widget.client.userCard(userId: widget.user.userId),
            panel: true,
            notes: ClientNotes(widget.client),
          ),
          if (mutual != null && mutual.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: ShapeDecoration(
                color: c.panel,
                shape: context.shapes.surface(12).copyWith(side: BorderSide(color: c.border)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                    child: Text(
                      context.l.mutualServers(mutual.length),
                      style: TextStyle(
                        color: c.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                  for (final s in mutual)
                    InkWell(
                      onTap: widget.onOpenServer == null ? null : () => widget.onOpenServer!(s.spaceId),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        child: Row(
                          children: [
                            ServerIcon(id: s.spaceId, name: s.name, mxc: s.avatarUrl, size: 32),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                s.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
