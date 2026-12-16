import 'package:material_ui/material_ui.dart';

import '../media.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'avatar.dart';
import '../l10n.dart';

/// A room or server a link leads to, with a button to join it (or ask to);
/// pops true to join.
class LinkedRoomDialog extends StatelessWidget {
  const LinkedRoomDialog({super.key, required this.room, required this.address, this.look});

  final LinkedRoom room;

  /// A server's splash and tagline, when its homeserver lets us see them.
  final ServerLook? look;

  /// The link's room ID or alias, shown when the room has no name.
  final String address;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final name = room.name ?? address;
    final members = room.members.toInt();
    final splash = look?.splashUrl ?? look?.bannerUrl;
    return AlertDialog(
      backgroundColor: c.sidebar,
      clipBehavior: Clip.antiAlias,
      contentPadding: splash == null ? null : const EdgeInsets.fromLTRB(24, 0, 24, 16),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (splash != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: OverflowBox(
                  maxWidth: 448,
                  minWidth: 448,
                  maxHeight: 120,
                  minHeight: 120,
                  child: MxcImage(
                    mxc: splash,
                    size: 480,
                    placeholder: ColoredBox(color: c.elevated),
                  ),
                ),
              ),
            Avatar(
              userId: room.roomId,
              name: name,
              mxc: room.avatarUrl,
              size: 72,
              shape: room.space ? context.shapes.icon(72) : null,
            ),
            const SizedBox(height: 16),
            Text(
              name,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
            ),
            if (look?.tagline case final tagline?)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  tagline,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.textMuted, fontWeight: FontWeight.w500),
                ),
              ),
            const SizedBox(height: 4),
            Text(
              '${room.space ? context.l.serverKind : context.l.roomKind} · ${context.l.nMembers(members)}',
              style: TextStyle(color: c.textMuted),
            ),
            if (room.topic case final topic? when topic.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                topic,
                textAlign: TextAlign.center,
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.textMuted, height: 1.4),
              ),
            ],
          ],
        ),
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.l.cancel)),
        FilledButton(
          // Asked already: once is enough, until they answer.
          onPressed: room.knocked && !room.joined ? null : () => Navigator.pop(context, true),
          child: Text(
            room.knocked && !room.joined
                ? context.l.askedWaitingForAnAnswer
                : room.knock
                ? context.l.askToJoin
                : 'Join ${room.space ? 'server' : 'room'}',
          ),
        ),
      ],
    );
  }
}
