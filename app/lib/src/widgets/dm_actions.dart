import 'package:material_ui/material_ui.dart';

import '../rust/api/types.dart';
import '../theme.dart';
import 'home_list.dart' show isGroupDm;
import '../l10n.dart';

/// What a DM's menu can do besides notifications.
class DmActions {
  const DmActions({
    required this.close,
    required this.leave,
    required this.rename,
    required this.pin,
    this.friend,
    this.appChat,
    this.hideAppChat,
  });

  /// Whether a chat app (Google Messages, WhatsApp…) brought it in.
  final bool Function(String roomId)? appChat;

  /// Keeps a chat app's chat out of Direct Messages; it stays in the app's
  /// place on the server list.
  final void Function(RoomSummary dm)? hideAppChat;

  /// Asks the other person in a one-to-one DM to be friends, or accepts
  /// (`true`); removes, declines or cancels (`false`).
  final void Function(RoomSummary dm, bool add)? friend;

  /// Takes it off the list until someone writes again.
  final void Function(RoomSummary dm) close;

  /// Leaves a group DM, once confirmed.
  final void Function(RoomSummary dm) leave;
  final void Function(RoomSummary dm) rename;

  /// Pins it to the sidebar, under Home, or unpins it.
  final void Function(RoomSummary dm, bool pinned) pin;
}

/// Menu entries for a DM: pin it to the sidebar, close it, or for a group
/// rename or leave it. A pinned DM stays in the list, so it has no Close.
/// With [friend], where we stand with the other person in a one-to-one DM:
/// adding, accepting, cancelling or removing them as a friend.
List<Widget> dmMenuItems(
  BuildContext context,
  RoomSummary dm,
  DmActions actions, {
  ({FriendStanding? standing})? friend,
}) {
  final c = context.colors;
  Widget item(String label, VoidCallback onPressed, IconData icon, {bool danger = false}) => MenuItemButton(
    onPressed: onPressed,
    leadingIcon: const SizedBox(width: 18),
    trailingIcon: Icon(icon, size: 18, color: danger ? c.mention : c.textMuted),
    style: MenuItemButton.styleFrom(minimumSize: const Size(220, 36)),
    child: Text(
      label,
      style: TextStyle(color: danger ? c.mention : c.text, fontWeight: FontWeight.w500),
    ),
  );
  final group = isGroupDm(dm);
  return [
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Divider(height: 1, color: c.border),
    ),
    if ((actions.friend, friend) case (final act?, (:final standing)?))
      ...switch (standing) {
        null => [item(context.l.addFriend, () => act(dm, true), Icons.person_add_alt_1_rounded)],
        FriendStanding.received => [
          item(context.l.acceptFriendRequest, () => act(dm, true), Icons.how_to_reg_rounded),
          item(context.l.ignoreFriendRequest, () => act(dm, false), Icons.person_off_rounded),
        ],
        FriendStanding.sent => [item(context.l.cancelFriendRequest, () => act(dm, false), Icons.person_remove_rounded)],
        FriendStanding.friends => [
          item(context.l.removeFriend, () => act(dm, false), Icons.person_remove_rounded, danger: true),
        ],
      },
    if (group) item(context.l.renameGroup, () => actions.rename(dm), Icons.edit_rounded),
    if (dm.pinned)
      item(context.l.unpinFromSidebar, () => actions.pin(dm, false), Icons.push_pin_outlined)
    else
      item(context.l.pinToSidebar, () => actions.pin(dm, true), Icons.push_pin_rounded),
    if (!dm.pinned) item(context.l.closeDm, () => actions.close(dm), Icons.close_rounded),
    if ((actions.appChat, actions.hideAppChat) case (final isApp?, final hide?) when !dm.pinned && isApp(dm.roomId))
      item(context.l.hideFromDirectMessages, () => hide(dm), Icons.visibility_off_outlined),
    if (group) item(context.l.leaveGroup, () => actions.leave(dm), Icons.logout_rounded, danger: true),
  ];
}

/// Asks before leaving a group DM.
Future<bool> confirmLeaveGroup(BuildContext context, String name) async =>
    await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: dialog.colors.sidebar,
        title: Text(context.l.leave3(name)),
        content: Text(context.l.youWontGetItsMessagesAny),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(context.l.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: dialog.colors.mention),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(context.l.leaveGroup),
          ),
        ],
      ),
    ) ??
    false;

/// Asks for a group DM's new name; empty goes back to listing who's in it.
/// Null when cancelled.
Future<String?> askGroupName(BuildContext context, String current) async => (await showDialog<String>(
  context: context,
  builder: (_) => _RenameDialog(current: current),
))?.trim();

/// Owns its text field's controller, which the closing animation still uses
/// after the dialog returns.
class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.current});

  final String current;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _name = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: context.colors.sidebar,
    title: Text(context.l.renameGroup),
    content: SizedBox(
      width: 400,
      child: TextField(
        controller: _name,
        autofocus: true,
        maxLength: 100,
        decoration: InputDecoration(labelText: context.l.groupName, helperText: context.l.leaveItEmptyToNameIt),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
      FilledButton(onPressed: () => Navigator.pop(context, _name.text), child: Text(context.l.save)),
    ],
  );
}
