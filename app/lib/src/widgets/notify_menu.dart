import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import '../read_aloud.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../vip.dart';
import 'window_root.dart';
import '../l10n.dart';

/// What a channel or server menu can do about notifications.
class NotifyActions {
  const NotifyActions({
    required this.setLevel,
    required this.markRead,
    required this.setServerLevel,
    required this.markServerRead,
    this.markUnread,
    this.linkPreviews,
    this.background,
    this.cadence,
    this.setCadence,
    this.inDms,
    this.showInDms,
  });

  /// For a chat a chat app brought in, whether it shows in Direct Messages
  /// too; null for any other.
  final bool? Function(String roomId)? inDms;

  /// Shows a chat app's chat in Direct Messages, or keeps it out.
  final void Function(String roomId, bool shown)? showInDms;

  final void Function(String roomId, NotifyLevel level) setLevel;
  final void Function(String roomId) markRead;
  final void Function(String spaceId, NotifyLevel level) setServerLevel;
  final void Function(String spaceId) markServerRead;

  /// Flags a room unread by hand; no "Mark as unread" without it.
  final void Function(String roomId)? markUnread;

  /// Asks whether to preview links in a room, given its name as shown.
  final void Function(String roomId, String name)? linkPreviews;

  /// Chooses a picture behind a room's messages, for yourself.
  final void Function(String roomId, String name)? background;

  /// How often conversations alert, as chosen, once loaded.
  final ValueListenable<CadenceSettings?>? cadence;

  /// Chooses how often a room, or a server ([server]), alerts; null
  /// follows what's above it.
  final void Function(String id, bool server, NotifyCadence? cadence)? setCadence;

  /// The room's (or [server]'s) own cadence, if it has one.
  NotifyCadence? ownCadence(String id, {bool server = false}) {
    final settings = cadence?.value;
    if (settings == null) return null;
    for (final (key, value) in server ? settings.servers : settings.rooms) {
      if (key == id) return value;
    }
    return null;
  }
}

Map<NotifyCadence, String> get cadenceLabels => {
  NotifyCadence.everyMessage: words.everyMessage,
  NotifyCadence.onceUntilLook: words.onceUntilILook,
  NotifyCadence.automatic: words.automatically,
};

Map<NotifyCadence, String> get cadenceDetails => {
  NotifyCadence.everyMessage: words.eachMessageAlerts,
  NotifyCadence.onceUntilLook: words.theFirstAlertsTheRestUpdate,
  NotifyCadence.automatic: words.eachMessageWhileItsQuietOnce,
};

Map<NotifyLevel, String> get notifyLevelLabels => {
  NotifyLevel.all: words.allMessages,
  NotifyLevel.mentions: words.onlyMentions,
  NotifyLevel.mute: words.nothing,
};

/// Menu entries for one channel or a whole server: mark read (or unread,
/// given [onMarkUnread] and nothing unread), mute, link
/// previews for a channel, and the three notification levels with the
/// current one ticked. [level] is
/// null for a server whose channels differ.
List<Widget> notifyMenuItems(
  BuildContext context, {
  required String noun,
  required NotifyLevel? level,
  required bool unread,
  required VoidCallback onMarkRead,
  VoidCallback? onMarkUnread,
  required ValueChanged<NotifyLevel> onLevel,
  VoidCallback? onLinkPreviews,
  VoidCallback? onBackground,
  NotifyCadence? cadence,
  String? inherited,
  ValueChanged<NotifyCadence?>? onCadence,
  String? vipId,
  String? readAloudId,
  String? readAloudName,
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
    if (!unread && onMarkUnread != null)
      item(context.l.markAsUnread, onMarkUnread, icon: Icons.mark_chat_unread_outlined)
    else
      item(context.l.markAsRead, unread ? onMarkRead : null, icon: Icons.done_all_rounded),
    item(
      muted ? context.l.unmute3(noun) : context.l.mute2(noun),
      () => onLevel(muted ? NotifyLevel.all : NotifyLevel.mute),
      icon: muted ? Icons.notifications_active_outlined : Icons.notifications_off_outlined,
    ),
    if (onLinkPreviews != null) item(context.l.linkPreviews2, onLinkPreviews, icon: Icons.link_rounded),
    if (onBackground != null) item('Background…', onBackground, icon: Icons.wallpaper_rounded),
    if (vipId != null && vips.canSet(vipId))
      MenuItemButton(
        key: const ValueKey('vip-toggle'),
        onPressed: () => toggleVip(context, vipId, words.thisLabel(noun)),
        leadingIcon: SizedBox(
          width: 18,
          child: vips.has(vipId) ? Icon(Icons.check_rounded, size: 18, color: c.accent) : null,
        ),
        trailingIcon: Icon(Icons.star_rounded, size: 18, color: c.textMuted),
        style: MenuItemButton.styleFrom(minimumSize: const Size(220, 36)),
        child: Text(
          context.l.alwaysNotifyVip,
          style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
        ),
      ),
    if (readAloudId != null)
      MenuItemButton(
        key: const ValueKey('read-aloud-toggle'),
        onPressed: () =>
            ReadAloud.instance.setReading(readAloudId, !ReadAloud.instance.reading(readAloudId), name: readAloudName),
        leadingIcon: SizedBox(
          width: 18,
          child: ReadAloud.instance.reading(readAloudId) ? Icon(Icons.check_rounded, size: 18, color: c.accent) : null,
        ),
        trailingIcon: Icon(Icons.record_voice_over_outlined, size: 18, color: c.textMuted),
        style: MenuItemButton.styleFrom(minimumSize: const Size(220, 36)),
        child: Text(
          context.l.readAloudAsTheyCome,
          style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
        ),
      ),
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Divider(height: 1, color: c.border),
    ),
    Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: Text(
        context.l.notifyMeAbout,
        style: TextStyle(color: c.textFaint, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.4),
      ),
    ),
    for (final MapEntry(key: l, value: label) in notifyLevelLabels.entries)
      item(label, () => onLevel(l), checked: l == level),
    if (onCadence != null && !muted)
      SubmenuButton(
        key: const ValueKey('cadence-menu'),
        leadingIcon: const SizedBox(width: 18),
        style: MenuItemButton.styleFrom(minimumSize: const Size(220, 36)),
        menuChildren: [
          item(inherited ?? context.l.asYourDefault, () => onCadence(null), checked: cadence == null),
          for (final MapEntry(key: k, value: label) in cadenceLabels.entries)
            item(label, () => onCadence(k), checked: k == cadence),
        ],
        child: Text(
          context.l.howOftenSetting(
            (cadence == null ? inherited ?? context.l.asYourDefault : cadenceLabels[cadence]!).toLowerCase(),
          ),
          style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
        ),
      ),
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
