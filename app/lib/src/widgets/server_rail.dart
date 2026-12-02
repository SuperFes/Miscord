import 'package:flutter/foundation.dart' show listEquals;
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
class ServerRail extends StatefulWidget {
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
    this.onMoveServer,
  });

  final List<Server> servers;

  /// Puts a server just before another in the list, or last when `before`
  /// is null: dragged with the mouse, or in "Arrange servers" on a phone.
  final Future<void> Function(String serverId, String? before)? onMoveServer;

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

  @override
  State<ServerRail> createState() => _ServerRailState();
}

class _ServerRailState extends State<ServerRail> {
  /// Picking servers up with a short press, on a phone, until Done.
  bool _arranging = false;

  /// The order just dropped into, shown until the move is kept.
  List<String>? _moved;

  bool get _desktop => switch (Theme.of(context).platform) {
    TargetPlatform.linux || TargetPlatform.macOS || TargetPlatform.windows => true,
    _ => false,
  };

  bool get _canDrag => widget.onMoveServer != null && (_desktop || _arranging);

  List<Server> get _servers {
    final moved = _moved;
    if (moved == null) return widget.servers;
    final byId = {for (final s in widget.servers) s.spaceId: s};
    return [
      for (final id in moved) ?byId[id],
      ...widget.servers.where((s) => !moved.contains(s.spaceId)),
    ];
  }

  /// Drops [dragged] just before [before], or last.
  Future<void> _drop(String dragged, String? before) async {
    final ids = [for (final s in _servers) s.spaceId];
    final next = [...ids]..remove(dragged);
    final at = before == null ? next.length : next.indexOf(before);
    if (at < 0) return;
    next.insert(at, dragged);
    if (listEquals(next, ids)) return;
    setState(() => _moved = next);
    try {
      await widget.onMoveServer!(dragged, before);
    } catch (e) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text('Couldn\'t move it: $e')));
    } finally {
      if (mounted && identical(_moved, next)) setState(() => _moved = null);
    }
  }

  void _menu(BuildContext context, Server server, Offset at) {
    final actions = widget.actions;
    final share = actions?.share;
    final items = [
      if (actions != null && server.canInvite)
        ('Invite people', Icons.person_add_alt_1_rounded, () => actions.invite(server)),
      if (share != null && server.shareable)
        (
          sharesLinks(context) ? 'Share server' : 'Copy server link',
          sharesLinks(context) ? Icons.share_rounded : Icons.link_rounded,
          () => share(server),
        ),
      if (!_desktop && widget.onMoveServer != null)
        ('Arrange servers', Icons.swap_vert_rounded, () => setState(() => _arranging = true)),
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

  /// A server's picture, or its initials.
  Widget _picture(Server s) => SizedBox.expand(
    child: HoverPlay(
      child: MxcImage(
        mxc: s.avatarUrl,
        size: 48,
        placeholder: Center(
          child: Text(initials(s.name ?? s.spaceId), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        ),
      ),
    ),
  );

  Widget _server(Server s, String? next) {
    final c = context.colors;
    final icon = RailIcon(
      tooltip: s.name ?? s.spaceId,
      selected: widget.selected == s.spaceId,
      unread: s.unread.hasUnread || s.unread.notifications > BigInt.zero,
      mentions: s.unread.highlights.toInt(),
      onTap: _arranging ? () {} : () => widget.onSelect(s.spaceId),
      onMenu: _arranging ? null : (at) => _menu(context, s, at),
      child: _picture(s),
    );
    if (!_canDrag) return icon;
    final feedback = Material(
      color: Colors.transparent,
      child: ShapeClip(
        shape: context.shapes.icon(48, active: true),
        child: SizedBox.square(
          dimension: 48,
          child: ColoredBox(color: c.sidebar, child: _picture(s)),
        ),
      ),
    );
    final dragged = Opacity(opacity: 0.4, child: icon);
    final draggable = _arranging
        // A short press picks it up; a swipe still scrolls the rail.
        ? LongPressDraggable<String>(
            data: s.spaceId,
            delay: const Duration(milliseconds: 150),
            dragAnchorStrategy: pointerDragAnchorStrategy,
            feedback: Transform.translate(offset: const Offset(-24, -48), child: feedback),
            childWhenDragging: dragged,
            child: icon,
          )
        : Draggable<String>(
            data: s.spaceId,
            dragAnchorStrategy: pointerDragAnchorStrategy,
            feedback: Transform.translate(offset: const Offset(-24, -24), child: feedback),
            childWhenDragging: dragged,
            child: icon,
          );
    return _ServerDrop(
      key: ValueKey(s.spaceId),
      onDrop: (dragged, above) {
        if (dragged == s.spaceId) return;
        _drop(dragged, above ? s.spaceId : next);
      },
      child: draggable,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ServerRail(:selected, :invites, :onSelect, :directMessages, :onOpenDm, :onAddServer, :onDiscover) = widget;
    final servers = _servers;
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
                if (_arranging)
                  RailIcon(
                    tooltip: 'Done arranging',
                    selected: false,
                    accentIdle: true,
                    onTap: () => setState(() => _arranging = false),
                    child: const Icon(Icons.check_rounded, size: 26),
                  ),
                for (final (i, s) in servers.indexed) _server(s, servers.elementAtOrNull(i + 1)?.spaceId),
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

/// A server icon things can be dropped on: above its middle goes before
/// it, below after, with a line where it'll land.
class _ServerDrop extends StatefulWidget {
  const _ServerDrop({super.key, required this.onDrop, required this.child});

  final void Function(String dragged, bool above) onDrop;
  final Widget child;

  @override
  State<_ServerDrop> createState() => _ServerDropState();
}

class _ServerDropState extends State<_ServerDrop> {
  bool? _above;

  bool _side(Offset pointer) {
    final box = context.findRenderObject()! as RenderBox;
    return box.globalToLocal(pointer).dy < box.size.height / 2;
  }

  @override
  Widget build(BuildContext context) => DragTarget<String>(
    onMove: (d) {
      final above = _side(d.offset);
      if (above != _above) setState(() => _above = above);
    },
    onLeave: (_) => setState(() => _above = null),
    onAcceptWithDetails: (d) {
      final above = _side(d.offset);
      setState(() => _above = null);
      widget.onDrop(d.data, above);
    },
    builder: (context, candidates, _) => Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        if (_above case final above? when candidates.isNotEmpty)
          Positioned(
            left: 16,
            right: 16,
            top: above ? 0 : null,
            bottom: above ? null : 0,
            height: 3,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(color: context.colors.accent, borderRadius: BorderRadius.circular(2)),
              ),
            ),
          ),
      ],
    ),
  );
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
