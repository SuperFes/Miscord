import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../rust/api/types.dart';
import '../theme.dart';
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
  });

  final Server server;
  final String? selected;
  final ValueChanged<Channel> onSelect;
  final bool activitySelected;
  final VoidCallback onActivity;

  @override
  State<ChannelList> createState() => _ChannelListState();
}

class _ChannelListState extends State<ChannelList> {
  final _collapsed = <String>{};

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = widget.server;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ServerHeader(server: s, onActivity: widget.onActivity),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 88),
            children: [
              ShortcutRow(
                icon: Icons.notifications_none_rounded,
                label: 'Activity',
                selected: widget.activitySelected,
                onTap: widget.onActivity,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                child: Divider(height: 1, color: c.border),
              ),
              for (final ch in s.channels) _row(ch),
              for (final cat in s.categories) ...[
                _CategoryHeader(
                  name: cat.name ?? 'Unnamed',
                  collapsed: _collapsed.contains(cat.spaceId),
                  onTap: () => setState(() {
                    if (!_collapsed.remove(cat.spaceId)) _collapsed.add(cat.spaceId);
                  }),
                ),
                // Like Discord, a collapsed category still shows the selected and unread channels.
                for (final ch in cat.channels)
                  if (!_collapsed.contains(cat.spaceId) || ch.roomId == widget.selected || _isUnread(ch)) _row(ch),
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

  bool _isUnread(Channel ch) => ch.joined && (ch.unread.hasUnread || ch.unread.notifications > BigInt.zero);

  Widget _row(Channel ch) => ChannelRow(
    channel: ch,
    selected: ch.roomId == widget.selected,
    unread: _isUnread(ch),
    onTap: () => widget.onSelect(ch),
  );
}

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
  const ServerHeader({super.key, required this.server, required this.onActivity});

  final Server server;
  final VoidCallback onActivity;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget item(IconData icon, String label, VoidCallback onTap) => MenuItemButton(
      onPressed: onTap,
      trailingIcon: Icon(icon, size: 18, color: c.textMuted),
      style: MenuItemButton.styleFrom(
        minimumSize: const Size(200, 36),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      ),
      child: Text(
        label,
        style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
      ),
    );
    return SidebarHeader(
      title: server.name ?? server.spaceId,
      menu: [
        item(Icons.notifications_none_rounded, 'Server activity', onActivity),
        item(Icons.copy_rounded, 'Copy server ID', () => Clipboard.setData(ClipboardData(text: server.spaceId))),
      ],
    );
  }
}

/// A row above the channels for a server-wide view, like Discord's Events.
class ShortcutRow extends StatelessWidget {
  const ShortcutRow({super.key, required this.icon, required this.label, required this.selected, required this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _RowShell(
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
      ],
    ),
  );
}

class _CategoryHeader extends StatefulWidget {
  const _CategoryHeader({required this.name, required this.collapsed, required this.onTap});

  final String name;
  final bool collapsed;
  final VoidCallback onTap;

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
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 18, 8, 4),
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
      ),
    );
  }
}

/// Shared hover/selection chrome for sidebar rows. The selected row is
/// filled with the accent colour.
class _RowShell extends StatefulWidget {
  const _RowShell({required this.selected, required this.onTap, required this.builder, this.unread = false});

  final bool selected;
  final bool unread;
  final VoidCallback onTap;

  /// Builds the row's content in the given foreground colour.
  final Widget Function(Color foreground, bool hover) builder;

  @override
  State<_RowShell> createState() => _RowShellState();
}

class _RowShellState extends State<_RowShell> {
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
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: widget.selected ? c.accent : (_hover ? c.hover : Colors.transparent),
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: widget.selected
                      ? [BoxShadow(color: c.accent.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 2))]
                      : null,
                ),
                child: widget.builder(foreground, _hover),
              ),
              // Discord's white notch at the sidebar edge for unread channels.
              if (widget.unread && !widget.selected)
                Positioned(
                  left: -8,
                  top: 13,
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
  });

  final Channel channel;
  final bool selected;
  final bool unread;
  final VoidCallback onTap;

  /// Replaces the text/voice channel icon, e.g. with an avatar.
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ch = channel;
    return _RowShell(
      selected: selected,
      unread: unread,
      onTap: onTap,
      builder: (fg, hover) {
        final color = ch.joined ? fg : c.textFaint;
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
            if (ch.joined && ch.unread.highlights > BigInt.zero) MentionBadge(count: ch.unread.highlights.toInt()),
          ],
        );
      },
    );
  }
}
