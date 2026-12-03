import 'package:material_ui/material_ui.dart';

import '../rust/api/types.dart';
import '../theme.dart';
import 'window_root.dart';

/// What a channel or server menu can do about notifications.
class NotifyActions {
  const NotifyActions({
    required this.setLevel,
    required this.markRead,
    required this.setServerLevel,
    required this.markServerRead,
    this.linkPreviews,
  });

  final void Function(String roomId, NotifyLevel level) setLevel;
  final void Function(String roomId) markRead;
  final void Function(String spaceId, NotifyLevel level) setServerLevel;
  final void Function(String spaceId) markServerRead;

  /// Asks whether to preview links in a room, given its name as shown.
  final void Function(String roomId, String name)? linkPreviews;
}

const notifyLevelLabels = {
  NotifyLevel.all: 'All messages',
  NotifyLevel.mentions: 'Only @mentions',
  NotifyLevel.mute: 'Nothing',
};

/// Menu entries for one channel or a whole server: mark read, mute, link
/// previews for a channel, and the three notification levels with the
/// current one ticked. [level] is
/// null for a server whose channels differ.
List<Widget> notifyMenuItems(
  BuildContext context, {
  required String noun,
  required NotifyLevel? level,
  required bool unread,
  required VoidCallback onMarkRead,
  required ValueChanged<NotifyLevel> onLevel,
  VoidCallback? onLinkPreviews,
}) {
  final c = context.colors;
  Widget item(String label, VoidCallback? onPressed, {IconData? icon, bool checked = false}) => MenuItemButton(
    onPressed: onPressed,
    leadingIcon: SizedBox(width: 18, child: checked ? Icon(Icons.check_rounded, size: 18, color: c.accent) : null),
    trailingIcon: icon == null ? null : Icon(icon, size: 18, color: c.textMuted),
    style: MenuItemButton.styleFrom(minimumSize: const Size(220, 36)),
    child: Text(
      label,
      style: TextStyle(color: onPressed == null ? c.textFaint : c.text, fontWeight: FontWeight.w500),
    ),
  );
  final muted = level == NotifyLevel.mute;
  return [
    item('Mark as read', unread ? onMarkRead : null, icon: Icons.done_all_rounded),
    item(
      muted ? 'Unmute $noun' : 'Mute $noun',
      () => onLevel(muted ? NotifyLevel.all : NotifyLevel.mute),
      icon: muted ? Icons.notifications_active_outlined : Icons.notifications_off_outlined,
    ),
    if (onLinkPreviews != null) item('Link previews…', onLinkPreviews, icon: Icons.link_rounded),
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Divider(height: 1, color: c.border),
    ),
    Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Text(
        'NOTIFY ME ABOUT',
        style: TextStyle(color: c.textFaint, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.4),
      ),
    ),
    for (final MapEntry(key: l, value: label) in notifyLevelLabels.entries)
      item(label, () => onLevel(l), checked: l == level),
  ];
}

/// Opens [items] as a menu at [position], for right-clicks and long-presses.
void showContextMenu(BuildContext context, Offset position, List<Widget> items) {
  final controller = MenuController();
  // A MenuAnchor needs to live in the tree; an overlay entry hosts one
  // where the pointer was, and goes away when the menu closes.
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => Positioned(
      left: position.dx,
      top: position.dy,
      child: MenuAnchor(
        controller: controller,
        onClose: () => WidgetsBinding.instance.addPostFrameCallback((_) {
          if (entry.mounted) entry.remove();
        }),
        menuChildren: items,
        child: const SizedBox.shrink(),
      ),
    ),
  );
  // In the window it was opened in: the call's own, when it's popped out.
  windowOverlay(context).insert(entry);
  WidgetsBinding.instance.addPostFrameCallback((_) => controller.open());
}
