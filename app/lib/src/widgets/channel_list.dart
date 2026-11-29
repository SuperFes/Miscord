import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../media.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'avatar.dart' show parseHexColor;
import 'notify_menu.dart';
import 'server_setup.dart';
import 'server_rail.dart' show MentionBadge;

/// The second column for a server: name header, the Activity shortcut,
/// loose channels, then collapsible categories.
class ChannelList extends StatefulWidget {
  const ChannelList({
    super.key,
    required this.server,
    required this.selected,
    required this.onSelect,
    required this.activitySelected,
    required this.onActivity,
    this.mentionsSelected = false,
    this.onMentions,
    this.onSearch,
    this.notify,
    this.onEmoji,
    this.actions,
  });

  final Server server;
  final String? selected;
  final ValueChanged<Channel> onSelect;
  final bool activitySelected;
  final VoidCallback onActivity;
  final bool mentionsSelected;

  /// Opens the server's mentions; no shortcut without it.
  final VoidCallback? onMentions;

  /// Searches the server (on phones, where there's no header to search from).
  final VoidCallback? onSearch;

  /// Mark read and notification levels, from the menus; none without it.
  final NotifyActions? notify;

  /// Opens the server's emoji and stickers.
  final VoidCallback? onEmoji;

  /// Invites, new and deleted channels, leaving; none without it.
  final ServerActions? actions;

  @override
  State<ChannelList> createState() => _ChannelListState();
}

class _ChannelListState extends State<ChannelList> {
  final _collapsed = <String>{};

  @override
  Widget build(BuildContext context) {
    // A server's accent colour tints its channel list, Armada-style.
    final accent = parseHexColor(widget.server.accentColor);
    if (accent == null) return _list(context);
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        extensions: [context.colors.withAccent(accent), context.shapes],
        colorScheme: theme.colorScheme.copyWith(primary: accent),
      ),
      child: Builder(builder: _list),
    );
  }

  Widget _list(BuildContext context) {
    final c = context.colors;
    final s = widget.server;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ServerHeader(
          server: s,
          onActivity: widget.onActivity,
          notify: widget.notify,
          onEmoji: widget.onEmoji,
          actions: widget.actions,
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 88),
            children: [
              if (s.bannerUrl case final banner?) ServerBanner(mxc: banner),
              ShortcutRow(
                icon: Icons.notifications_none_rounded,
                label: 'Activity',
                selected: widget.activitySelected,
                onTap: widget.onActivity,
              ),
              if (widget.onMentions case final onMentions?)
                ShortcutRow(
                  icon: Icons.alternate_email_rounded,
                  label: 'Mentions',
                  selected: widget.mentionsSelected,
                  onTap: onMentions,
                  badge: s.unread.highlights.toInt(),
                ),
              if (widget.onSearch case final onSearch?)
                ShortcutRow(icon: Icons.search_rounded, label: 'Search', selected: false, onTap: onSearch),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Divider(height: 1, color: c.border),
              ),
              for (final ch in s.channels) _row(ch, null),
              for (final cat in s.categories) ...[
                _CategoryHeader(
                  name: cat.name ?? 'Unnamed',
                  collapsed: _collapsed.contains(cat.spaceId),
                  onTap: () => setState(() {
                    if (!_collapsed.remove(cat.spaceId)) _collapsed.add(cat.spaceId);
                  }),
                  onAdd: switch (widget.actions) {
                    final actions? when cat.canManage => () => actions.createChannel(s, cat),
                    _ => null,
                  },
                  onMenu: switch (widget.actions) {
                    final actions? when cat.canManage && s.canManage => (position) => showContextMenu(
                      context,
                      position,
                      [
                        menuItem(context, 'Edit category', Icons.settings_rounded, () => actions.editCategory(s, cat)),
                        menuItem(context, 'Create channel', Icons.add_rounded, () => actions.createChannel(s, cat)),
                        menuItem(
                          context,
                          'Delete category',
                          Icons.delete_outline_rounded,
                          () => actions.deleteCategory(s, cat),
                          danger: true,
                        ),
                      ],
                    ),
                    _ => null,
                  },
                ),
                // Like Discord, a collapsed category still shows the selected and unread channels.
                for (final ch in cat.channels)
                  if (!_collapsed.contains(cat.spaceId) || ch.roomId == widget.selected || _isUnread(ch)) _row(ch, cat),
              ],
              if (s.channels.isEmpty && s.categories.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('No channels yet', style: TextStyle(color: c.textFaint)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  bool _isUnread(Channel ch) => isUnread(ch.joined, ch.unread, ch.notify);

  /// A channel's row; [category] is the one it's in, if any.
  Widget _row(Channel ch, Category? category) {
    final notify = widget.notify;
    final s = widget.server;
    final actions = widget.actions;
    final deletable = actions != null && (category?.canManage ?? s.canManage);
    final items = [
      if (notify != null && ch.joined)
        ...notifyMenuItems(
          context,
          noun: 'channel',
          level: ch.notify,
          unread: _isUnread(ch) || ch.unread.highlights > BigInt.zero,
          onMarkRead: () => notify.markRead(ch.roomId),
          onLevel: (level) => notify.setLevel(ch.roomId, level),
        ),
      if (deletable) ...[
        if (notify != null && ch.joined) menuDivider(context),
        if (ch.joined)
          menuItem(context, 'Edit channel', Icons.settings_rounded, () => actions.editChannel(s, category, ch)),
        menuItem(
          context,
          'Delete channel',
          Icons.delete_outline_rounded,
          () => actions.deleteChannel(s, category, ch),
          danger: true,
        ),
      ],
    ];
    return ChannelRow(
      channel: ch,
      selected: ch.roomId == widget.selected,
      unread: _isUnread(ch),
      onTap: () => widget.onSelect(ch),
      onMenu: items.isEmpty ? null : (position) => showContextMenu(context, position, items),
      onSettings: deletable && ch.joined ? () => actions.editChannel(s, category, ch) : null,
    );
  }
}

/// A server's banner above its channels.
class ServerBanner extends StatelessWidget {
  const ServerBanner({super.key, required this.mxc, this.height = 120});

  final String mxc;
  final double height;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: ShapeClip(
      shape: context.shapes.surface(),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: MxcImage(
          mxc: mxc,
          size: 480,
          placeholder: ColoredBox(color: context.colors.elevated),
        ),
      ),
    ),
  );
}

/// A menu entry in the server menus' style.
Widget menuItem(BuildContext context, String label, IconData icon, VoidCallback onTap, {bool danger = false}) {
  final c = context.colors;
  final color = danger ? c.mention : c.text;
  return MenuItemButton(
    onPressed: onTap,
    trailingIcon: Icon(icon, size: 18, color: danger ? c.mention : c.textMuted),
    style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
    child: Text(
      label,
      style: TextStyle(color: color, fontWeight: FontWeight.w500),
    ),
  );
}

Widget menuDivider(BuildContext context) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 4),
  child: Divider(height: 1, color: context.colors.border),
);

/// Whether a room shows as unread: bold, with the notch. Muted rooms never do.
bool isUnread(bool joined, Unread unread, NotifyLevel notify) =>
    joined && notify != NotifyLevel.mute && (unread.hasUnread || unread.notifications > BigInt.zero);

/// The bar at the top of the sidebar. Pass [menu] to make it a dropdown.
class SidebarHeader extends StatelessWidget {
  const SidebarHeader({super.key, required this.title, this.menu});

  final String title;
  final List<Widget>? menu;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final menu = this.menu;
    Widget bar(VoidCallback? onTap, bool open) => Material(
      color: open ? c.hover : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        hoverColor: c.hover,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
              if (menu != null)
                AnimatedRotation(
                  turns: open ? 0.5 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: Icon(Icons.expand_more_rounded, size: 20, color: c.text),
                ),
            ],
          ),
        ),
      ),
    );
    if (menu == null) return bar(null, false);
    return MenuAnchor(
      alignmentOffset: const Offset(8, 4),
      menuChildren: menu,
      builder: (context, controller, _) =>
          bar(() => controller.isOpen ? controller.close() : controller.open(), controller.isOpen),
    );
  }
}

/// A server's header: its name, with a dropdown of server actions.
class ServerHeader extends StatelessWidget {
  const ServerHeader({
    super.key,
    required this.server,
    required this.onActivity,
    this.notify,
    this.onEmoji,
    this.actions,
  });

  final Server server;
  final VoidCallback onActivity;
  final ServerActions? actions;

  /// Opens the server's emoji and stickers.
  final VoidCallback? onEmoji;
  final NotifyActions? notify;

  /// The level every joined channel shares, or null when they differ.
  NotifyLevel? get _level {
    final levels = {
      for (final ch in [...server.channels, ...server.categories.expand((c) => c.channels)])
        if (ch.joined) ch.notify,
    };
    return levels.length == 1 ? levels.single : null;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget item(IconData icon, String label, VoidCallback onTap) => menuItem(context, label, icon, onTap);
    final actions = this.actions;
    return SidebarHeader(
      title: server.name ?? server.spaceId,
      menu: [
        if (actions != null && server.canInvite)
          MenuItemButton(
            onPressed: () => actions.invite(server),
            trailingIcon: Icon(Icons.person_add_alt_1_rounded, size: 18, color: c.accent),
            style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
            child: Text(
              'Invite people',
              style: TextStyle(color: c.accent, fontWeight: FontWeight.w600),
            ),
          ),
        if (actions != null && server.canManage) ...[
          item(Icons.add_circle_outline_rounded, 'Create channel', () => actions.createChannel(server, null)),
          item(Icons.create_new_folder_outlined, 'Create category', () => actions.createCategory(server)),
          item(Icons.settings_rounded, 'Server settings', () => actions.settings(server)),
        ],
        if (actions != null && (server.canInvite || server.canManage)) menuDivider(context),
        item(Icons.notifications_none_rounded, 'Server activity', onActivity),
        if (onEmoji case final onEmoji?) item(Icons.emoji_emotions_outlined, 'Emoji and stickers', onEmoji),
        if (notify case final notify?) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Divider(height: 1, color: c.border),
          ),
          ...notifyMenuItems(
            context,
            noun: 'server',
            level: server.muted ? NotifyLevel.mute : _level,
            unread:
                server.unread.hasUnread ||
                server.unread.notifications > BigInt.zero ||
                server.unread.highlights > BigInt.zero,
            onMarkRead: () => notify.markServerRead(server.spaceId),
            onLevel: (level) => notify.setServerLevel(server.spaceId, level),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Divider(height: 1, color: c.border),
          ),
        ],
        item(Icons.copy_rounded, 'Copy server ID', () => Clipboard.setData(ClipboardData(text: server.spaceId))),
        if (actions != null) ...[
          menuDivider(context),
          menuItem(context, 'Leave server', Icons.logout_rounded, () => actions.leave(server), danger: true),
        ],
      ],
    );
  }
}

/// A row above the channels for a server-wide view, like Discord's Events.
class ShortcutRow extends StatelessWidget {
  const ShortcutRow({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// A mention count on the right, when there is one.
  final int badge;

  @override
  Widget build(BuildContext context) => RowShell(
    selected: selected,
    onTap: onTap,
    builder: (color, _) => Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(color: color, fontWeight: FontWeight.w500, fontSize: 15),
        ),
        if (badge > 0) ...[const Spacer(), MentionBadge(count: badge)],
      ],
    ),
  );
}

class _CategoryHeader extends StatefulWidget {
  const _CategoryHeader({required this.name, required this.collapsed, required this.onTap, this.onAdd, this.onMenu});

  final String name;
  final bool collapsed;
  final VoidCallback onTap;

  /// Creates a channel in the category: the "+" on the right.
  final VoidCallback? onAdd;

  /// Right-click or long-press, with where it happened.
  final ValueChanged<Offset>? onMenu;

  @override
  State<_CategoryHeader> createState() => _CategoryHeaderState();
}

class _CategoryHeaderState extends State<_CategoryHeader> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = _hover ? c.text : c.textFaint;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onSecondaryTapUp: widget.onMenu == null ? null : (d) => widget.onMenu!(d.globalPosition),
        onLongPressStart: widget.onMenu == null ? null : (d) => widget.onMenu!(d.globalPosition),
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: EdgeInsets.fromLTRB(4, 18, widget.onAdd == null ? 8 : 0, 4),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        widget.name.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.5),
                      ),
                    ),
                    const SizedBox(width: 2),
                    AnimatedRotation(
                      turns: widget.collapsed ? -0.25 : 0,
                      duration: const Duration(milliseconds: 150),
                      child: Icon(Icons.expand_more_rounded, size: 14, color: color),
                    ),
                  ],
                ),
              ),
              if (widget.onAdd case final onAdd?) ...[
                Tooltip(
                  message: 'Create channel',
                  child: InkWell(
                    onTap: onAdd,
                    customBorder: context.shapes.control(4),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(Icons.add_rounded, size: 18, color: c.textFaint),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared hover/selection chrome for sidebar rows. The selected row is
/// filled with the accent colour.
/// A sidebar row: hover and selection highlight, the unread notch, and
/// right-click / long-press for [onMenu].
class RowShell extends StatefulWidget {
  const RowShell({
    super.key,
    required this.selected,
    required this.onTap,
    required this.builder,
    this.unread = false,
    this.onMenu,
    this.height = 34,
  });

  final bool selected;
  final bool unread;
  final VoidCallback onTap;

  /// Right-click or long-press, with where it happened.
  final ValueChanged<Offset>? onMenu;

  /// Builds the row's content in the given foreground colour.
  final Widget Function(Color foreground, bool hover) builder;
  final double height;

  @override
  State<RowShell> createState() => _RowShellState();
}

class _RowShellState extends State<RowShell> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final foreground = widget.selected ? c.onAccent : (widget.unread || _hover ? c.text : c.textMuted);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          onSecondaryTapUp: widget.onMenu == null ? null : (d) => widget.onMenu!(d.globalPosition),
          onLongPressStart: widget.onMenu == null ? null : (d) => widget.onMenu!(d.globalPosition),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                height: widget.height,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: ShapeDecoration(
                  color: widget.selected ? c.accent : (_hover ? c.hover : Colors.transparent),
                  shape: context.shapes.control(),
                  shadows: widget.selected
                      ? [BoxShadow(color: c.accent.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 2))]
                      : null,
                ),
                child: widget.builder(foreground, _hover),
              ),
              // Discord's white notch at the sidebar edge for unread channels.
              if (widget.unread && !widget.selected)
                Positioned(
                  left: -8,
                  top: (widget.height - 8) / 2,
                  child: Container(
                    width: 4,
                    height: 8,
                    decoration: BoxDecoration(
                      color: c.text,
                      borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChannelRow extends StatelessWidget {
  const ChannelRow({
    super.key,
    required this.channel,
    required this.selected,
    required this.unread,
    required this.onTap,
    this.leading,
    this.onMenu,
    this.onSettings,
  });

  final Channel channel;
  final bool selected;
  final bool unread;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onMenu;

  /// Replaces the text/voice channel icon, e.g. with an avatar.
  final Widget? leading;

  /// Opens the channel's settings, from a gear shown on hover.
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ch = channel;
    return RowShell(
      selected: selected,
      unread: unread,
      onTap: onTap,
      onMenu: onMenu,
      builder: (fg, hover) {
        // Muted channels fade back, as on Discord.
        final muted = ch.notify == NotifyLevel.mute && !selected && !hover;
        final color = ch.joined && !muted ? fg : c.textFaint;
        return Row(
          children: [
            leading ??
                Icon(
                  ch.kind == ChannelKind.voice ? Icons.volume_up_rounded : Icons.tag_rounded,
                  size: 20,
                  color: selected ? fg : c.textFaint,
                ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                ch.name ?? 'Unknown channel',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 15,
                  fontWeight: unread || selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
            if (!ch.joined && hover)
              Text(
                'Join',
                style: TextStyle(color: selected ? fg : c.accent, fontWeight: FontWeight.w700, fontSize: 12),
              ),
            if (ch.joined && ch.notify == NotifyLevel.mute && hover)
              Icon(Icons.notifications_off_outlined, size: 16, color: c.textFaint),
            if (onSettings case final onSettings? when hover || selected)
              Tooltip(
                message: 'Edit channel',
                child: InkWell(
                  onTap: onSettings,
                  customBorder: context.shapes.control(4),
                  child: Padding(
                    padding: const EdgeInsets.all(2),
                    child: Icon(Icons.settings_rounded, size: 16, color: selected ? fg : c.textMuted),
                  ),
                ),
              ),
            if (ch.joined && ch.unread.highlights > BigInt.zero) MentionBadge(count: ch.unread.highlights.toInt()),
          ],
        );
      },
    );
  }
}
