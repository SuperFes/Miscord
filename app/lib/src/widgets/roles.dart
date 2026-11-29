import 'package:material_ui/material_ui.dart';

import '../rust/api/types.dart';
import '../presence.dart';
import '../theme.dart';
import 'avatar.dart';
import 'notify_menu.dart' show showContextMenu;

/// Colour for a role: its own, else a default for the built-in ones.
Color roleColor(BuildContext context, MemberRole role) {
  final c = context.colors;
  return parseHexColor(role.color) ??
      switch (role.name) {
        'Owner' => c.warning,
        'Admin' => const Color(0xFFF47FB0),
        'Moderator' => const Color(0xFF7FB8F4),
        _ => c.textMuted,
      };
}

/// The small icon that goes with a role: a crown for the owner, a shield
/// for staff, a dot for anything else.
class RoleIcon extends StatelessWidget {
  const RoleIcon({super.key, required this.role, required this.color, this.size = 12});

  final MemberRole role;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => switch (role.name) {
    'Owner' => CustomPaint(size: Size.square(size), painter: _CrownPainter(color)),
    'Admin' || 'Moderator' => Icon(Icons.shield_outlined, size: size, color: color),
    _ => Container(
      width: size * 0.66,
      height: size * 0.66,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    ),
  };
}

class _CrownPainter extends CustomPainter {
  const _CrownPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.11
      ..strokeJoin = StrokeJoin.round;
    final crown = Path()
      ..moveTo(w * 0.1, h * 0.3)
      ..lineTo(w * 0.3, h * 0.55)
      ..lineTo(w * 0.5, h * 0.2)
      ..lineTo(w * 0.7, h * 0.55)
      ..lineTo(w * 0.9, h * 0.3)
      ..lineTo(w * 0.8, h * 0.78)
      ..lineTo(w * 0.2, h * 0.78)
      ..close();
    canvas.drawPath(crown, paint);
  }

  @override
  bool shouldRepaint(_CrownPainter old) => old.color != color;
}

/// Armada-style role pill shown beside a name in a message header.
class RoleBadge extends StatelessWidget {
  const RoleBadge({super.key, required this.role});

  final MemberRole role;

  @override
  Widget build(BuildContext context) {
    final color = roleColor(context, role);
    return Container(
      padding: const EdgeInsets.fromLTRB(5, 1, 6, 1),
      decoration: ShapeDecoration(
        color: color.withValues(alpha: 0.12),
        shape: context.shapes.control(6).copyWith(side: BorderSide(color: color.withValues(alpha: 0.45))),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          RoleIcon(role: role, color: color, size: 11),
          const SizedBox(width: 4),
          Text(
            role.name,
            style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600, height: 1.3),
          ),
        ],
      ),
    );
  }
}

/// The right-hand column: a channel's members grouped by role.
class MemberList extends StatelessWidget {
  const MemberList({super.key, required this.groups, this.fill = false, this.onMessage, this.onShowProfile, this.me});

  /// Null while loading.
  final List<MemberGroup>? groups;

  /// Fill the parent (a panel from the right, on phones) instead of being a
  /// fixed-width column.
  final bool fill;

  /// Opens a DM with a member, from their menu; [me] doesn't get one.
  final ValueChanged<Member>? onMessage;

  /// Opens a member's profile card when their row is clicked.
  final void Function(Member member, Offset at)? onShowProfile;
  final String? me;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final presence = PresenceScope.maybeOf(context);
    final groups = switch (this.groups) {
      final groups? when presence != null => splitByPresence(groups, presence),
      final groups => groups,
    };
    return Container(
      width: fill ? null : 248,
      margin: fill ? null : const EdgeInsets.fromLTRB(0, 8, 8, 8),
      decoration: ShapeDecoration(
        color: c.sidebar,
        shape: context.shapes
            .corners(fill ? const BorderRadius.horizontal(left: Radius.circular(16)) : BorderRadius.circular(12))
            .copyWith(side: fill ? BorderSide.none : BorderSide(color: c.border)),
      ),
      child: groups == null
          ? const Center(child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)))
          : ListView(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
              children: [
                for (final g in groups) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 16, 8, 6),
                    child: Text(
                      '${g.name.toUpperCase()} — ${g.members.length}',
                      style: TextStyle(
                        color: c.textFaint,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  for (final m in g.members)
                    _MemberRow(
                      member: m,
                      offline: presence?.of(m.userId)?.activity == Activity.offline,
                      onMessage: m.userId == me || onMessage == null ? null : () => onMessage!(m),
                      onShowProfile: onShowProfile == null ? null : (at) => onShowProfile!(m, at),
                    ),
                ],
              ],
            ),
    );
  }
}

class _MemberRow extends StatefulWidget {
  const _MemberRow({required this.member, this.offline = false, this.onMessage, this.onShowProfile});

  final Member member;

  /// Dimmed, like Discord's offline members, until hovered.
  final bool offline;
  final VoidCallback? onMessage;
  final ValueChanged<Offset>? onShowProfile;

  @override
  State<_MemberRow> createState() => _MemberRowState();
}

class _MemberRowState extends State<_MemberRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final m = widget.member;
    final role = m.role;
    final color = role == null ? c.textMuted : roleColor(context, role);
    final onMessage = widget.onMessage;
    void menu(Offset position) => showContextMenu(context, position, [
      MenuItemButton(
        onPressed: onMessage,
        leadingIcon: Icon(Icons.chat_bubble_outline_rounded, size: 18, color: c.textMuted),
        style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
        child: Text(
          'Message',
          style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
        ),
      ),
    ]);
    final onShowProfile = widget.onShowProfile;
    return MouseRegion(
      cursor: onMessage == null && onShowProfile == null ? MouseCursor.defer : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTapUp: onShowProfile != null
            // From the row's left edge, so the card opens beside the list, not over it.
            ? (d) {
                final box = context.findRenderObject() as RenderBox;
                onShowProfile(Offset(box.localToGlobal(Offset.zero).dx, d.globalPosition.dy));
              }
            : onMessage == null
            ? null
            : (d) => menu(d.globalPosition),
        onSecondaryTapUp: onMessage == null ? null : (d) => menu(d.globalPosition),
        onLongPressStart: onMessage == null ? null : (d) => menu(d.globalPosition),
        child: Tooltip(
          message: m.userId,
          waitDuration: const Duration(milliseconds: 600),
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: ShapeDecoration(color: _hover ? c.hover : Colors.transparent, shape: context.shapes.control()),
            child: Row(
              children: [
                Opacity(
                  opacity: widget.offline && !_hover ? 0.4 : 1,
                  child: PresenceAvatar(userId: m.userId, name: m.name, mxc: m.avatarUrl, size: 32),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    m.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: (role == null ? (_hover ? c.text : c.textMuted) : color).withValues(
                        alpha: widget.offline && !_hover ? 0.4 : 1,
                      ),
                      fontWeight: FontWeight.w500,
                      fontSize: 15,
                    ),
                  ),
                ),
                if (role?.name == 'Owner') ...[
                  const SizedBox(width: 6),
                  RoleIcon(role: role!, color: c.warning, size: 14),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
