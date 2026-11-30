import 'package:material_ui/material_ui.dart';

import '../rust/api/types.dart';
import '../theme.dart';
import 'avatar.dart';

/// A room or server a link leads to, with a button to join it (or ask to);
/// pops true to join.
class LinkedRoomDialog extends StatelessWidget {
  const LinkedRoomDialog({super.key, required this.room, required this.address});

  final LinkedRoom room;

  /// The link's room ID or alias, shown when the room has no name.
  final String address;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final name = room.name ?? address;
    final members = room.members.toInt();
    return AlertDialog(
      backgroundColor: c.sidebar,
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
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
            const SizedBox(height: 4),
            Text(
              '${room.space ? 'Server' : 'Room'} · $members ${members == 1 ? 'member' : 'members'}',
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
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(room.knock ? 'Ask to join' : 'Join ${room.space ? 'server' : 'room'}'),
        ),
      ],
    );
  }
}
