import 'package:material_ui/material_ui.dart';

import '../media.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'avatar.dart' show userColor;
import 'home_list.dart' show dmBadgeCount;
import 'server_setup.dart' show ServerActions, sharesLinks;

/// Most unread DMs shown under Home before the servers.
const _maxRailDms = 5;

/// The far-left column: home, unread DMs, one icon per server, and "add a
/// server".
class ServerRail extends StatelessWidget {
  const ServerRail({
    super.key,
    required this.servers,
    required this.selected,
    required this.onSelect,
    required this.onAddServer,
    this.directMessages = const [],
    this.invites = 0,
    this.onOpenDm,
    this.onDiscover,
    this.actions,
  });

  final List<Server> servers;

  /// What a server icon's menu (right-click, or long press) offers.
  final ServerActions? actions;

  /// DMs with unread messages show under Home, as on Discord.
  final List<RoomSummary> directMessages;
  final ValueChanged<RoomSummary>? onOpenDm;

  /// Pending invites, counted on the Home icon.
  final int invites;

  /// Selected server's space ID, or null for home.
  final String? selected;
  final ValueChanged<String?> onSelect;
  final VoidCallback onAddServer;

  /// Opens Discover, for public servers; no compass without it.
  final VoidCallback? onDiscover;

  void _menu(BuildContext context, Server server, Offset at) {
    final actions = this.actions;
    if (actions == null) return;
    final share = actions.share;
    final items = [
      if (server.canInvite) ('Invite people', Icons.person_add_alt_1_rounded, () => actions.invite(server)),
      if (share != null && server.shareable)
        (
          sharesLinks(context) ? 'Share server' : 'Copy server link',
          sharesLinks(context) ? Icons.share_rounded : Icons.link_rounded,
          () => share(server),
        ),
    ];
    if (items.isEmpty) return;
    final c = context.colors;
    showMenu<void>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      color: c.elevated,
      items: [
        for (final (label, icon, onTap) in items)
          PopupMenuItem(
            onTap: onTap,
            child: Row(
              children: [
                Icon(icon, size: 18, color: c.textMuted),
                const SizedBox(width: 12),
                Text(label, style: TextStyle(color: c.text)),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: 72,
      color: c.rail,
      child: Column(
        children: [
          const SizedBox(height: 12),
          RailIcon(
            tooltip: 'Home',
            selected: selected == null,
            mentions: invites,
            onTap: () => onSelect(null),
            child: const Icon(Icons.forum_rounded, size: 26),
          ),
          for (final dm in directMessages.where((d) => dmBadgeCount(d) > 0).take(_maxRailDms))
            RailIcon(
              tooltip: dm.name ?? 'Direct message',
              selected: false,
              mentions: dmBadgeCount(dm),
              onTap: () => onOpenDm?.call(dm),
              child: SizedBox.expand(
                child: HoverPlay(
                  child: MxcImage(
                    mxc: dm.avatarUrl,
                    size: 48,
                    placeholder: Container(
                      color: userColor(dm.roomId),
                      alignment: Alignment.center,
                      child: Text(
                        initials(dm.name ?? '?').characters.take(2).toString(),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SizedBox(width: 32, child: Divider(height: 1, thickness: 2, color: c.elevated)),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                for (final s in servers)
                  RailIcon(
                    tooltip: s.name ?? s.spaceId,
                    selected: selected == s.spaceId,
                    unread: s.unread.hasUnread || s.unread.notifications > BigInt.zero,
                    mentions: s.unread.highlights.toInt(),
                    onTap: () => onSelect(s.spaceId),
                    onMenu: (at) => _menu(context, s, at),
                    child: SizedBox.expand(
                      child: HoverPlay(
                        child: MxcImage(
                          mxc: s.avatarUrl,
                          size: 48,
                          placeholder: Center(
                            child: Text(
                              initials(s.name ?? s.spaceId),
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                RailIcon(
                  tooltip: 'Add a server',
                  selected: false,
                  accentIdle: true,
                  onTap: onAddServer,
                  child: const Icon(Icons.add_rounded, size: 26),
                ),
                if (onDiscover case final onDiscover?)
                  RailIcon(
                    tooltip: 'Discover',
                    selected: false,
                    accentIdle: true,
                    onTap: onDiscover,
                    child: const Icon(Icons.explore_outlined, size: 24),
                  ),
                // Room for the floating user panel that overlaps the rail's foot.
                const SizedBox(height: 72),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Up to three initials, from words that start with a letter or digit, so
/// "Nieminen (Joseph, he/him)" gives "NJ" rather than "N(".
String initials(String name) {
  final words = name
      .split(RegExp(r'[\s:]+'))
      .map((w) => w.replaceAll(RegExp(r'^[^\p{L}\p{N}]+', unicode: true), ''))
      .where((w) => w.isNotEmpty);
  return words.take(3).map((w) => w.characters.first).join().toUpperCase();
}

/// A rail icon that changes shape on hover/selection (Discord's circle to
/// rounded square, with the rounded [ShapeStyle]),
/// with the pill indicator on the left edge.
class RailIcon extends StatefulWidget {
  const RailIcon({
    super.key,
    required this.tooltip,
    required this.selected,
    required this.onTap,
    required this.child,
    this.unread = false,
    this.mentions = 0,
    this.accentIdle = false,
    this.onMenu,
  });

  final String tooltip;
  final bool selected;
  final bool unread;
  final int mentions;

  /// Draw the icon in the accent colour while idle (the "+" button).
  final bool accentIdle;
  final VoidCallback onTap;

  /// Opens a menu at the pointer: right-click, or long press.
  final ValueChanged<Offset>? onMenu;
  final Widget child;

  @override
  State<RailIcon> createState() => _RailIconState();
}

class _RailIconState extends State<RailIcon> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final active = widget.selected || _hover;
    final pillHeight = widget.selected ? 40.0 : (_hover ? 20.0 : (widget.unread ? 8.0 : 0.0));
    const curve = Curves.easeOutCubic;
    const duration = Duration(milliseconds: 180);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: SizedBox(
        width: 72,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Positioned(
              left: 0,
              child: AnimatedContainer(
                duration: duration,
                curve: curve,
                width: 4,
                height: pillHeight,
                decoration: BoxDecoration(
                  color: c.text,
                  borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
                ),
              ),
            ),
            Tooltip(
              message: widget.tooltip,
              preferBelow: false,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                onEnter: (_) => setState(() => _hover = true),
                onExit: (_) => setState(() => _hover = false),
                child: GestureDetector(
                  onTap: widget.onTap,
                  onSecondaryTapUp: widget.onMenu == null ? null : (d) => widget.onMenu!(d.globalPosition),
                  onLongPressStart: widget.onMenu == null ? null : (d) => widget.onMenu!(d.globalPosition),
                  child: AnimatedContainer(
                    duration: duration,
                    curve: curve,
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    clipBehavior: Clip.antiAlias,
                    decoration: ShapeDecoration(
                      color: active ? c.accent : c.elevated,
                      shape: context.shapes.icon(48, active: active),
                    ),
                    child: IconTheme(
                      data: IconThemeData(color: active ? c.onAccent : (widget.accentIdle ? c.online : c.text)),
                      child: DefaultTextStyle.merge(
                        style: TextStyle(color: active ? c.onAccent : c.text),
                        child: widget.child,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (widget.mentions > 0)
              Positioned(
                right: 10,
                bottom: -2,
                child: MentionBadge(count: widget.mentions, border: c.rail),
              ),
          ],
        ),
      ),
    );
  }
}

/// Red mention-count badge.
class MentionBadge extends StatelessWidget {
  const MentionBadge({super.key, required this.count, this.border});

  final int count;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      constraints: const BoxConstraints(minWidth: 20),
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: c.mention,
        shape: context.shapes
            .control(10)
            .copyWith(side: border == null ? BorderSide.none : BorderSide(color: border!, width: 3)),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800),
      ),
    );
  }
}
