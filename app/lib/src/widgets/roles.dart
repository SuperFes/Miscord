import 'package:material_ui/material_ui.dart';

import '../media.dart' show Playing;
import '../blocking.dart';
import '../vip.dart';
import '../profiles.dart';
import '../rust/api/types.dart';
import '../presence.dart';
import '../theme.dart';
import 'pressable.dart';
import '../themes.dart' show legible;
import 'avatar.dart';
import 'decorations.dart';
import 'nameplates.dart';
import 'playing_now.dart' show LiveMark;
import 'server_tags.dart';
import '../user_tags.dart' show UserTagChips;
import 'notify_menu.dart' show showContextMenu;
import '../l10n.dart';

/// Colour for a role: its own, else a default for the built-in ones, made
/// readable in the theme.
Color roleColor(BuildContext context, MemberRole role) {
  final c = context.colors;
  final color =
      parseHexColor(role.color) ??
      switch (role.name) {
        'Owner' => c.warning,
        'Admin' => const Color(0xFFF47FB0),
        'Moderator' => const Color(0xFF7FB8F4),
        _ => c.textMuted,
      };
  return legible(color, c.chat);
}

/// A server role's colour, or the muted text colour for none.
Color serverRoleColor(BuildContext context, ServerRole role) => switch (parseHexColor(role.color)) {
  final color? => legible(color, context.colors.chat),
  null => context.colors.textMuted,
};

/// A "Roles" submenu with every role that can be handed out, ticked where
/// [userId] has it; picking one gives it or takes it away.
Widget rolesSubmenu(
  BuildContext context,
  ServerRoles roles,
  String userId,
  void Function(ServerRole role, bool has) onSet,
) {
  final c = context.colors;
  return SubmenuButton(
    leadingIcon: Icon(Icons.shield_outlined, size: 18, color: c.textMuted),
    style: SubmenuButton.styleFrom(minimumSize: const Size(200, 36)),
    menuChildren: [
      for (final role in roles.roles.where((r) => !r.everyone))
        MenuItemButton(
          onPressed: () => onSet(role, !role.members.contains(userId)),
          leadingIcon: _RoleDot(color: serverRoleColor(context, role)),
          trailingIcon: role.members.contains(userId) ? Icon(Icons.check_rounded, size: 18, color: c.accent) : null,
          style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
          child: Text(
            role.name,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
          ),
        ),
    ],
    child: Text(
      context.l.roles,
      style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
    ),
  );
}

class _RoleDot extends StatelessWidget {
  const _RoleDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 18,
    child: Center(
      child: Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    ),
  );
}

/// One of someone's roles on their profile card: a dot in its colour and
/// its name. Removable ones show an ✕ in place of the dot on hover, and
/// a tap takes the role away.
class ServerRoleChip extends StatefulWidget {
  const ServerRoleChip({super.key, required this.role, this.onRemove});

  final ServerRole role;
  final VoidCallback? onRemove;

  @override
  State<ServerRoleChip> createState() => _ServerRoleChipState();
}

class _ServerRoleChipState extends State<ServerRoleChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = serverRoleColor(context, widget.role);
    final onRemove = widget.onRemove;
    final chip = Container(
      height: 26,
      padding: const EdgeInsets.fromLTRB(4, 0, 10, 0),
      decoration: ShapeDecoration(
        color: _hover && onRemove != null ? c.hover : c.elevated,
        shape: context.shapes.control(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_hover && onRemove != null)
            SizedBox.square(dimension: 18, child: Icon(Icons.close_rounded, size: 14, color: c.text))
          else
            _RoleDot(color: color),
          const SizedBox(width: 2),
          Text(
            widget.role.name,
            style: TextStyle(color: c.text, fontSize: 13, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
    if (onRemove == null) return chip;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Pressable(
        onTap: onRemove,
        child: Tooltip(
          message: context.l.remove5(widget.role.name),
          waitDuration: const Duration(milliseconds: 600),
          child: chip,
        ),
      ),
    );
  }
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

/// The label a member put on themselves in a server ("GM"): plain beside
/// a role's coloured pill, as it's only their own word.
class MemberLabel extends StatelessWidget {
  const MemberLabel({super.key, required this.label, this.size = 11});

  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(5, 1, 5, 1),
      decoration: ShapeDecoration(
        shape: context.shapes.control(6).copyWith(side: BorderSide(color: c.border)),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: c.textMuted, fontSize: size, fontWeight: FontWeight.w500, height: 1.3),
      ),
    );
  }
}

/// The right-hand column: a channel's members grouped by role, with a
/// search over them once there are enough to need one.
class MemberList extends StatefulWidget {
  const MemberList({
    super.key,
    required this.groups,
    this.fill = false,
    this.onMessage,
    this.onShowProfile,
    this.me,
    this.roles,
    this.onSetRole,
    this.onRemove,
    this.onTimeout,
  });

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

  /// The server's roles; members' menus can give and take them when we
  /// may manage them.
  final ServerRoles? roles;
  final void Function(Member member, ServerRole role, bool has)? onSetRole;

  /// Kicks a member from the server, or bans them, from their menu when
  /// we may.
  final void Function(Member member, {required bool ban})? onRemove;

  /// Times a member out, or lifts their timeout, from their menu when we may.
  final ValueChanged<Member>? onTimeout;

  /// Members it takes before the list gets a search.
  static const searchFrom = 15;

  /// Members up to which everyone's profile is fetched, to find who's live.
  static const fetchAllUpTo = 200;

  @override
  State<MemberList> createState() => _MemberListState();
}

class _MemberListState extends State<MemberList> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final presence = PresenceScope.maybeOf(context);
    final MemberList(:fill, :onMessage, :onShowProfile, :me, :roles, :onSetRole, :onRemove, :onTimeout) = widget;
    final managing = roles != null && roles.canManage && onSetRole != null && roles.roles.any((r) => !r.everyone);
    final profiles = ProfileScope.maybeOf(context);
    final now = DateTime.now();
    final split = switch (widget.groups) {
      final groups? when presence != null => splitByPresence(groups, presence),
      final groups => groups,
    };
    // Everyone's profile is asked for to find who's live, up to a size;
    // past it, those fetched already (rows ask for their own as they show).
    final everyone = split?.fold(0, (n, g) => n + g.members.length) ?? 0;
    final all = switch (split) {
      final groups? when profiles != null => liveFirst(
        groups,
        (id) => isLive(everyone <= MemberList.fetchAllUpTo ? profiles.of(id) : profiles.peek(id), now: now),
        context.l.membersLive,
      ),
      final groups => groups,
    };
    final searchable = all != null && all.fold(0, (n, g) => n + g.members.length) >= MemberList.searchFrom;
    final query = searchable ? _query.trim().toLowerCase() : '';
    final groups = query.isEmpty
        ? all
        : [
            for (final g in all!)
              if (g.members.where((m) => matchesMember(m, query)).toList() case final found when found.isNotEmpty)
                MemberGroup(name: g.name, color: g.color, members: found),
          ];
    final items = <_Item>[
      if (searchable) const _Search(),
      if (query.isNotEmpty && groups != null && groups.isEmpty) const _Nobody(),
      for (final g in groups ?? const <MemberGroup>[]) ...[_Heading(g), for (final m in g.members) _Row(m)],
    ];
    return Container(
      width: fill ? null : 248,
      margin: fill ? null : const EdgeInsets.fromLTRB(0, 8, 8, 8),
      decoration: ShapeDecoration(
        // As a drawer it lies over the conversation, so stays solid.
        color: fill ? c.sidebar : c.sidebarFill,
        shape: context.shapes
            .corners(fill ? const BorderRadius.horizontal(left: Radius.circular(16)) : BorderRadius.circular(12))
            .copyWith(side: fill ? BorderSide.none : BorderSide(color: c.border)),
      ),
      child: groups == null
          ? const Center(child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)))
          // Built as it scrolls into view: a server's list can run to
          // thousands, and every row was made on every presence change.
          : ListView.builder(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
              itemCount: items.length,
              itemBuilder: (context, i) => switch (items[i]) {
                _Search() => Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                  child: TextField(
                    controller: _search,
                    onChanged: (q) => setState(() => _query = q),
                    style: TextStyle(color: c.text, fontSize: 14),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: context.l.searchMembers,
                      prefixIcon: Icon(Icons.search_rounded, size: 18, color: c.textMuted),
                      prefixIconConstraints: const BoxConstraints(minWidth: 34),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: context.l.clear,
                              visualDensity: VisualDensity.compact,
                              icon: Icon(Icons.close_rounded, size: 16, color: c.textMuted),
                              onPressed: () => setState(() {
                                _search.clear();
                                _query = '';
                              }),
                            ),
                    ),
                  ),
                ),
                _Nobody() => Padding(
                  padding: const EdgeInsets.fromLTRB(8, 24, 8, 0),
                  child: Text(
                    context.l.nobodyHereGoesBy(_query.trim()),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.textFaint, fontSize: 13),
                  ),
                ),
                _Heading(group: final g) => Padding(
                  padding: const EdgeInsets.fromLTRB(8, 16, 8, 6),
                  child: Text(
                    '${g.name.toUpperCase()} — ${g.members.length}',
                    style: TextStyle(color: c.textFaint, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.5),
                  ),
                ),
                _Row(member: final m) => _MemberRow(
                  member: m,
                  offline: presence?.of(m.userId)?.activity == Activity.offline,
                  onMessage: m.userId == me || onMessage == null ? null : () => onMessage(m),
                  onShowProfile: onShowProfile == null ? null : (at) => onShowProfile(m, at),
                  roles: managing ? roles : null,
                  onSetRole: managing ? (role, has) => onSetRole(m, role, has) : null,
                  onKick: m.canKick && onRemove != null ? () => onRemove(m, ban: false) : null,
                  onBan: m.canBan && onRemove != null ? () => onRemove(m, ban: true) : null,
                  onTimeout: m.canTimeout && onTimeout != null ? () => onTimeout(m) : null,
                ),
              },
            ),
    );
  }
}

/// What a line of the member list is.
sealed class _Item {
  const _Item();
}

class _Search extends _Item {
  const _Search();
}

class _Nobody extends _Item {
  const _Nobody();
}

class _Heading extends _Item {
  const _Heading(this.group);

  final MemberGroup group;
}

class _Row extends _Item {
  const _Row(this.member);

  final Member member;
}

/// Whether [m] goes by [query] (lower case): in their name or Matrix ID,
/// the server part only when it's asked for (everyone on a server shares
/// it).
bool matchesMember(Member m, String query) {
  final id = m.userId.toLowerCase();
  return m.name.toLowerCase().contains(query) ||
      id.split(':').first.contains(query) ||
      query.contains(':') && id.contains(query);
}

class _MemberRow extends StatefulWidget {
  const _MemberRow({
    required this.member,
    this.offline = false,
    this.onMessage,
    this.onShowProfile,
    this.roles,
    this.onSetRole,
    this.onKick,
    this.onBan,
    this.onTimeout,
  });

  final Member member;

  /// Dimmed, like Discord's offline members, until hovered.
  final bool offline;
  final VoidCallback? onMessage;
  final ValueChanged<Offset>? onShowProfile;
  final ServerRoles? roles;
  final void Function(ServerRole role, bool has)? onSetRole;
  final VoidCallback? onKick;
  final VoidCallback? onBan;
  final VoidCallback? onTimeout;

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
    // A role's colour, else the one they picked for this server or their
    // profile; plain names brighten on hover.
    final color = role == null ? pickedNameColor(context, m.nameColor, m.userId) : roleColor(context, role);
    final onMessage = widget.onMessage;
    final roles = widget.roles;
    final onSetRole = widget.onSetRole;
    final onKick = widget.onKick;
    final onBan = widget.onBan;
    final onTimeout = widget.onTimeout;
    final hasMenu =
        blocking.canBlock(m.userId) ||
        onMessage != null ||
        (roles != null && onSetRole != null) ||
        onKick != null ||
        onBan != null ||
        onTimeout != null;
    Widget danger(String label, IconData icon, VoidCallback onPressed) => MenuItemButton(
      onPressed: onPressed,
      leadingIcon: Icon(icon, size: 18, color: c.mention),
      style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
      child: Text(
        label,
        style: TextStyle(color: c.mention, fontWeight: FontWeight.w500),
      ),
    );
    void menu(Offset position) => showContextMenu(context, position, [
      if (onMessage != null)
        MenuItemButton(
          onPressed: onMessage,
          leadingIcon: Icon(Icons.chat_bubble_outline_rounded, size: 18, color: c.textMuted),
          style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
          child: Text(
            context.l.message2,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
          ),
        ),
      if (roles != null && onSetRole != null) rolesSubmenu(context, roles, m.userId, onSetRole),
      if (onKick != null || onBan != null || onTimeout != null) Divider(height: 9, color: c.border),
      if (onTimeout != null)
        m.timedOutUntil == null
            ? danger('Timeout ${m.name}', Icons.timer_outlined, onTimeout)
            : danger(context.l.removeTimeout, Icons.timer_off_outlined, onTimeout),
      if (onKick != null) danger('Kick ${m.name}', Icons.person_remove_outlined, onKick),
      if (onBan != null) danger('Ban ${m.name}', Icons.block_rounded, onBan),
      if (blocking.canBlock(m.userId)) ...[
        Divider(height: 9, color: c.border),
        if (vips.canSet(m.userId) && !blocking.has(m.userId))
          MenuItemButton(
            key: const ValueKey('member-vip'),
            onPressed: () => toggleVip(context, m.userId, m.name),
            leadingIcon: Icon(
              vips.has(m.userId) ? Icons.star_rounded : Icons.star_outline_rounded,
              size: 18,
              color: vips.has(m.userId) ? c.accent : c.textMuted,
            ),
            style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
            child: Text(
              vips.has(m.userId) ? context.l.notAVip : context.l.makeVipAlwaysNotify,
              style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
            ),
          ),
        blocking.has(m.userId)
            ? MenuItemButton(
                onPressed: () => toggleBlock(context, m.userId, m.name),
                leadingIcon: Icon(Icons.block_rounded, size: 18, color: c.textMuted),
                style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
                child: Text(
                  context.l.unblock2(m.name),
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
                ),
              )
            : danger('Block ${m.name}', Icons.block_rounded, () => toggleBlock(context, m.userId, m.name)),
      ],
    ]);
    final onShowProfile = widget.onShowProfile;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Pressable(
        onTap: null,
        onTapAt: onShowProfile != null
            // From the row's left edge, so the card opens beside the list, not over it.
            ? (at) {
                final box = context.findRenderObject() as RenderBox;
                onShowProfile(Offset(box.localToGlobal(Offset.zero).dx, at.dy));
              }
            : !hasMenu
            ? null
            : menu,
        onMenu: !hasMenu ? null : menu,
        child: Tooltip(
          // A long press is the menu's; the tooltip is the pointer's.
          triggerMode: TooltipTriggerMode.manual,
          message: m.userId,
          waitDuration: const Duration(milliseconds: 600),
          child: Container(
            height: 44,
            decoration: ShapeDecoration(color: _hover ? c.hover : Colors.transparent, shape: context.shapes.control()),
            child: FlairNameplate(
              userId: m.userId,
              opacity: widget.offline && !_hover ? 0.4 : 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    Opacity(
                      opacity: widget.offline && !_hover ? 0.4 : 1,
                      child: Playing(
                        play: _hover,
                        child: FlairAvatar(userId: m.userId, name: m.name, mxc: m.avatarUrl, size: 32, play: _hover),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        m.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: (color ?? (_hover ? c.text : c.textMuted)).withValues(
                            alpha: widget.offline && !_hover ? 0.4 : 1,
                          ),
                          fontWeight: FontWeight.w500,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    if (m.label case final label?) ...[
                      const SizedBox(width: 6),
                      Flexible(child: MemberLabel(label: label, size: 10)),
                    ],
                    LiveMark(userId: m.userId),
                    if (m.timedOutUntil != null) ...[
                      const SizedBox(width: 6),
                      Tooltip(
                        message: context.l.timedOut,
                        child: Icon(Icons.timer_outlined, size: 14, color: c.mention),
                      ),
                    ],
                    if (role?.name == 'Owner') ...[
                      const SizedBox(width: 6),
                      RoleIcon(role: role!, color: c.warning, size: 14),
                    ],
                    Opacity(
                      opacity: widget.offline && !_hover ? 0.4 : 1,
                      child: FlairTag(userId: m.userId, size: 10),
                    ),
                    UserTagChips(userId: m.userId, size: 10, markOnly: true),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
