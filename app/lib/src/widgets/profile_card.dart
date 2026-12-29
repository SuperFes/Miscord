import 'dart:async';

import 'package:flutter/services.dart';

import '../user_tags.dart' show UserTagScope, UserTagsSection;

import 'package:material_ui/material_ui.dart';

import '../appearance.dart' show chatLook;
import '../blocking.dart';
import '../vip.dart';
import '../clock.dart';
import '../message_header.dart' show Flair;
import '../media.dart';
import '../presence.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'pressable.dart';
import 'emoji_verification.dart';
import 'verification_dock.dart';
import '../themes.dart' show readableOn;
import 'avatar.dart';
import 'decorations.dart';
import 'profile_effects.dart';
import 'notify_menu.dart' show showContextMenu;
import 'playing_now.dart';
import 'roles.dart';
import 'server_tags.dart';
import '../errors.dart';
import '../l10n.dart';
import '../connections.dart';
import '../streamer_mode.dart';

/// Below this width the card slides up as a sheet instead of popping up
/// beside what was clicked.
const _sheetBelowWidth = 600.0;

const profileCardWidth = 340.0;
const _bannerHeight = 120.0;
const _avatarSize = 88.0;

/// What we already know about someone, shown while their profile loads.
typedef KnownUser = ({String userId, String? name, String? avatarUrl, MemberRole? role});

/// Who someone brought over from Discord is here now.
typedef MovedTo = ({String userId, String? name});

/// Show someone's profile card next to [at] (where they were clicked), or
/// as a bottom sheet on a phone. Given the [serverId] they were clicked in,
/// the card lists their roles there, and lets those who may hand roles out
/// give and take them; [onRolesChanged] follows each change.
Future<void> showProfileCard(
  BuildContext context, {
  required MiscordClient client,
  required KnownUser user,
  Offset? at,
  VoidCallback? onMessage,
  VoidCallback? onEdit,
  VoidCallback? onSetStatus,
  String? serverId,
  VoidCallback? onRolesChanged,
}) {
  // The card is a route above HomeScreen, outside its media cache and presence.
  final media = MediaScope.maybeOf(context);
  final presence = PresenceScope.maybeOf(context);
  final following = Object();
  presence?.follow(following, [user.userId]);
  Widget card(BuildContext route, {required bool sheet}) {
    VoidCallback? closing(VoidCallback? then) => then == null
        ? null
        : () {
            Navigator.pop(route);
            then();
          };
    final child = ProfileCard(
      user: user,
      load: serverId == null
          ? () => client.userCard(userId: user.userId)
          : () => client.userCardIn(userId: user.userId, serverId: serverId),
      loadRoles: serverId == null ? null : () => client.serverRoles(serverId: serverId),
      loadMemberSince: serverId == null ? null : () => client.memberSince(serverId: serverId, userId: user.userId),
      loadLinked: () => client.linkedAccounts(userId: user.userId),
      loadNowKnownAs: serverId == null || !isDiscordGhost(user.userId)
          ? null
          : () async {
              final now = await client.discordNowKnownAs(serverId: serverId, userId: user.userId);
              if (now == null) return null;
              final name = await client
                  .userCardIn(userId: now, serverId: serverId)
                  .then<String?>((card) => card.displayName)
                  .catchError((Object _) => null);
              return (userId: now, name: name);
            },
      onOpenNow: (now) {
        Navigator.pop(route);
        showProfileCard(
          context,
          client: client,
          user: (userId: now.userId, name: now.name, avatarUrl: null, role: null),
          serverId: serverId,
        );
      },
      setRole: serverId == null
          ? null
          : (roleId, has) async {
              await client.setRoleMembers(serverId: serverId, roleId: roleId, userIds: [user.userId], has: has);
              onRolesChanged?.call();
            },
      sheet: sheet,
      onMessage: closing(onMessage),
      onEdit: closing(onEdit),
      onSetStatus: closing(onSetStatus),
      // Someone else's card: whether we've verified them, and verifying.
      loadVerified: onMessage == null ? null : () => client.userVerified(userId: user.userId),
      notes: onMessage == null ? null : ClientNotes(client),
      onVerify: onMessage == null
          ? null
          : closing(
              () => verificationDock.verify(
                start: () => client.verifyUser(userId: user.userId).then(RustVerificationFlow.new),
                other: user.name ?? user.userId,
                userId: user.userId,
              ),
            ),
    );
    final withPresence = presence == null ? child : PresenceScope(store: presence, child: child);
    final withTags = UserTagScope.carry(context, withPresence);
    return media == null ? withTags : MediaScope(cache: media, child: withTags);
  }

  void stopFollowing() => presence?.unfollow(following);

  if (MediaQuery.sizeOf(context).width < _sheetBelowWidth || at == null) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (route) => SafeArea(child: SingleChildScrollView(child: card(route, sheet: true))),
    ).whenComplete(stopFollowing);
  }
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: context.l.closeProfile,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 120),
    transitionBuilder: (_, animation, _, child) => FadeTransition(
      opacity: animation,
      child: ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(animation), child: child),
    ),
    // Scrolls when there's more on it than the window's height.
    pageBuilder: (route, _, _) => CustomSingleChildLayout(
      delegate: _BesidePoint(at),
      child: SingleChildScrollView(child: card(route, sheet: false)),
    ),
  ).whenComplete(stopFollowing);
}

/// Puts the card to the right of the point, or to its left when there's no
/// room, and keeps it on screen.
class _BesidePoint extends SingleChildLayoutDelegate {
  _BesidePoint(this.at);

  final Offset at;
  static const _gap = 16.0;
  static const _margin = 8.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(maxWidth: profileCardWidth, maxHeight: constraints.maxHeight - 2 * _margin);

  @override
  Offset getPositionForChild(Size size, Size child) {
    var x = at.dx + _gap;
    if (x + child.width > size.width - _margin) x = at.dx - _gap - child.width;
    x = x.clamp(_margin, size.width - child.width - _margin);
    final y = (at.dy - 60).clamp(_margin, size.height - child.height - _margin);
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_BesidePoint old) => old.at != at;
}

/// Someone's local time from their time zone's offset, like "10:42 PM".
/// The day someone joined a server, as "Mar 3, 2025".
String memberSinceText(BuildContext context, DateTime since) =>
    '${MaterialLocalizations.of(context).formatShortMonthDay(since)}, ${since.year}';

String localTime(BuildContext context, int utcOffsetMinutes) {
  final time = clock().toUtc().add(Duration(minutes: utcOffsetMinutes));
  return MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(time));
}

/// The card: banner, avatar, name, status, about me, role and local time.
class ProfileCard extends StatefulWidget {
  const ProfileCard({
    super.key,
    required this.user,
    required this.load,
    this.loadRoles,
    this.loadMemberSince,
    this.loadLinked,
    this.setRole,
    this.sheet = false,
    this.panel = false,
    this.onMessage,
    this.onEdit,
    this.onSetStatus,
    this.loadVerified,
    this.onVerify,
    this.notes,
    this.loadNowKnownAs,
    this.onOpenNow,
  });

  final KnownUser user;

  /// Our private note about them; none on our own card.
  final NoteStore? notes;

  /// Whether we've verified them; null when they have nothing to verify.
  final Future<bool?> Function()? loadVerified;
  final VoidCallback? onVerify;

  /// Fetches the full profile; the card shows [user] until it arrives.
  final Future<UserCard> Function() load;

  /// Fetches the roles of the server they were clicked in, if any.
  final Future<ServerRoles> Function()? loadRoles;

  /// When they joined the server they were clicked in, in milliseconds
  /// since the epoch, if it can be told.
  final Future<BigInt?> Function()? loadMemberSince;

  /// Fetches the accounts they've shown are theirs too (signed links).
  final Future<List<String>> Function()? loadLinked;

  /// Someone brought over from Discord: who they are here now, once they've
  /// moved, and opening that.
  final Future<MovedTo?> Function()? loadNowKnownAs;
  final void Function(MovedTo now)? onOpenNow;

  /// Gives them a role or takes it away.
  final Future<void> Function(String roleId, bool has)? setRole;

  /// Fills a bottom sheet instead of floating.
  final bool sheet;

  /// Fills a side panel instead of floating.
  final bool panel;
  final VoidCallback? onMessage;
  final VoidCallback? onEdit;

  /// Our own card: the status opens the status box.
  final VoidCallback? onSetStatus;

  @override
  State<ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends State<ProfileCard> {
  UserCard? _card;
  ServerRoles? _roles;
  bool? _verified;
  DateTime? _memberSince;
  List<String> _linked = const [];
  MovedTo? _now;

  @override
  void initState() {
    super.initState();
    if (widget.loadLinked case final load?) {
      // Clients without it throw at once; the card goes on without.
      Future.sync(load)
          .then((linked) {
            if (mounted && linked.isNotEmpty) setState(() => _linked = linked);
          })
          .catchError((Object e) => debugPrint('linked accounts of ${widget.user.userId}: $e'));
    }
    if (widget.loadNowKnownAs case final load?) {
      load()
          .then((now) {
            if (mounted && now != null) setState(() => _now = now);
          })
          .catchError((Object e) => debugPrint('now known as, for ${widget.user.userId}: $e'));
    }
    widget
        .load()
        .then((card) {
          if (mounted) setState(() => _card = card);
        })
        .catchError((Object e) => debugPrint('profile of ${widget.user.userId}: $e'));
    widget.loadRoles
        ?.call()
        .then((roles) {
          if (mounted) setState(() => _roles = roles);
        })
        .catchError((Object e) => debugPrint('roles for ${widget.user.userId}: $e'));
    if (widget.loadMemberSince case final load?) {
      // Clients without it throw at once; the card goes on without.
      Future.sync(load)
          .then((ms) {
            if (ms != null && mounted) setState(() => _memberSince = DateTime.fromMillisecondsSinceEpoch(ms.toInt()));
          })
          .catchError((Object e) => debugPrint('member since for ${widget.user.userId}: $e'));
    }
    if (widget.loadVerified case final load?) {
      // Clients without it throw at once; the card goes on without.
      Future.sync(load)
          .then((verified) {
            if (mounted) setState(() => _verified = verified);
          })
          .catchError((Object e) => debugPrint('verified ${widget.user.userId}: $e'));
    }
  }

  /// Shown as done at once, and put back if it fails.
  Future<void> _setRole(ServerRole role, bool has) async {
    final before = _roles;
    if (before == null) return;
    final userId = widget.user.userId;
    setState(() => _roles = _withMember(before, role.id, userId, has));
    try {
      await widget.setRole!(role.id, has);
    } catch (e) {
      debugPrint('role ${role.id} for $userId: $e');
      if (!mounted) return;
      setState(() => _roles = _withMember(_roles ?? before, role.id, userId, !has));
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            has ? context.l.couldntGive(role.name, errorText(e)) : context.l.couldntTakeAway(role.name, errorText(e)),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final card = _card;
    return ProfileCardView(
      userId: widget.user.userId,
      // A room's own name for them wins over their global one, as in the member list.
      name: widget.user.name ?? card?.displayName,
      avatarUrl: widget.user.avatarUrl ?? card?.avatarUrl,
      role: widget.user.role,
      card: card,
      sheet: widget.sheet,
      panel: widget.panel,
      onMessage: widget.onMessage,
      onEdit: widget.onEdit,
      onSetStatus: widget.onSetStatus,
      verified: _verified,
      onVerify: widget.onVerify,
      roles: _roles,
      memberSince: _memberSince,
      linked: _linked,
      nowKnownAs: _now,
      onOpenNow: switch ((_now, widget.onOpenNow)) {
        (final now?, final open?) => () => open(now),
        _ => null,
      },
      onSetRole: widget.setRole == null || _roles?.canManage != true ? null : _setRole,
      note: switch (widget.notes) {
        final notes? => NoteField(key: ValueKey(widget.user.userId), userId: widget.user.userId, notes: notes),
        null => null,
      },
      // Someone else's, and only where there are tags to keep.
      tags: widget.notes != null && UserTagScope.maybeOf(context) != null
          ? UserTagsSection(
              userId: widget.user.userId,
              name: displayName(widget.user.userId, widget.user.name ?? card?.displayName),
            )
          : null,
    );
  }
}

/// Where our private notes about people are kept.
abstract interface class NoteStore {
  Future<String?> load(String userId);
  Future<void> save(String userId, String text);
}

/// Notes in our account, through the client.
class ClientNotes implements NoteStore {
  const ClientNotes(this.client);

  final MiscordClient client;

  @override
  Future<String?> load(String userId) => client.note(userId: userId);

  @override
  Future<void> save(String userId, String text) => client.setNote(userId: userId, text: text);
}

/// Our note about someone, as Discord's: written straight on the card,
/// kept when the field is left, for nobody but us.
class NoteField extends StatefulWidget {
  const NoteField({super.key, required this.userId, required this.notes});

  final String userId;
  final NoteStore notes;

  /// As long as notes are kept.
  static const max = 256;

  @override
  State<NoteField> createState() => _NoteFieldState();
}

class _NoteFieldState extends State<NoteField> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  /// What's kept, to save only changes.
  String _saved = '';
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus) _save();
    });
    widget.notes
        .load(widget.userId)
        .then((note) {
          if (!mounted || _focus.hasFocus) return;
          setState(() {
            _saved = note ?? '';
            _text.text = _saved;
            _loaded = true;
          });
        })
        .catchError((Object e) {
          debugPrint('note about ${widget.userId}: $e');
          if (mounted) setState(() => _loaded = true);
        });
  }

  Future<void> _save() async {
    final text = _text.text.trim();
    if (!_loaded || text == _saved) return;
    final before = _saved;
    _saved = text;
    try {
      await widget.notes.save(widget.userId, text);
    } catch (e) {
      _saved = before;
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text(context.l.couldntKeepTheNote(errorText(e)))));
      }
    }
  }

  @override
  void dispose() {
    // Closed while writing: keep it all the same (only what changed is).
    _save();
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return TextField(
      controller: _text,
      focusNode: _focus,
      enabled: _loaded,
      minLines: 1,
      maxLines: 4,
      maxLength: NoteField.max,
      buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
      style: TextStyle(color: c.text, fontSize: 13),
      decoration: InputDecoration(
        isDense: true,
        filled: false,
        hintText: context.l.clickToAddANote,
        hintStyle: TextStyle(color: c.textFaint, fontSize: 13),
        border: InputBorder.none,
        contentPadding: const EdgeInsets.symmetric(vertical: 4),
      ),
    );
  }
}

ServerRoles _withMember(ServerRoles roles, String roleId, String userId, bool has) => ServerRoles(
  canManage: roles.canManage,
  roles: [
    for (final r in roles.roles)
      r.id != roleId
          ? r
          : ServerRole(
              id: r.id,
              name: r.name,
              color: r.color,
              permissions: r.permissions,
              members: has ? ({...r.members, userId}.toList()..sort()) : [...r.members.where((m) => m != userId)],
              everyone: r.everyone,
              mentionable: r.mentionable,
              pickable: r.pickable,
            ),
  ],
);

/// The card's look, from plain values; the editor's preview uses it too.
class ProfileCardView extends StatelessWidget {
  const ProfileCardView({
    super.key,
    required this.userId,
    this.name,
    this.avatarUrl,
    this.role,
    this.card,
    this.sheet = false,
    this.panel = false,
    this.onMessage,
    this.onEdit,
    this.onSetStatus,
    this.verified,
    this.onVerify,
    this.roles,
    this.memberSince,
    this.linked = const [],
    this.nowKnownAs,
    this.onOpenNow,
    this.onSetRole,
    this.banner,
    this.avatar,
    this.note,
    this.tags,
  });

  /// Our private note about them, to read and write.
  final Widget? note;

  /// Our private tags on them, to see and change.
  final Widget? tags;

  /// Whether we've verified them; null when unknown or not for them.
  final bool? verified;
  final VoidCallback? onVerify;

  final String userId;
  final String? name;
  final String? avatarUrl;
  final MemberRole? role;
  final UserCard? card;
  final bool sheet;

  /// Fills a side panel: as wide as it, with no shadow.
  final bool panel;
  final VoidCallback? onMessage;
  final VoidCallback? onEdit;

  /// Our own card: the status, or a bubble asking for one, opens the
  /// status box at a click.
  final VoidCallback? onSetStatus;

  /// The roles of the server they were clicked in; theirs are listed.
  final ServerRoles? roles;

  /// When they joined the server the card is shown in.
  final DateTime? memberSince;

  /// Their other accounts, each linked by a signed claim in both profiles.
  final List<String> linked;

  /// Someone brought over from Discord who has moved: who they are now.
  final MovedTo? nowKnownAs;
  final VoidCallback? onOpenNow;

  /// Gives or takes a role, from the ROLES section; null when we may not.
  final void Function(ServerRole role, bool has)? onSetRole;

  /// Pictures picked in the editor but not uploaded yet.
  final ImageProvider? banner;
  final ImageProvider? avatar;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final card = this.card;
    final shown = displayName(userId, name);
    final accent = parseHexColor(card?.accentColor);
    // A profile theme: two colours washed down the card, like Nitro's.
    final theme = [...?card?.themeColors.map(parseHexColor).nonNulls];
    final themed = theme.length == 2;
    final bannerColor = accent ?? (themed ? theme.first : userColor(userId));
    final buttonColor = accent ?? (themed ? theme.last : c.accent);
    final shape = context.shapes.corners(
      sheet ? const BorderRadius.vertical(top: Radius.circular(16)) : BorderRadius.circular(12),
    );
    final bannerUrl = card?.bannerUrl;
    final status = card?.status;
    final bio = card?.bio;
    final offset = card?.utcOffsetMinutes;
    final presence = PresenceScope.maybeOf(context)?.of(userId);
    final assignable = [...?roles?.roles.where((r) => !r.everyone)];
    final held = [...assignable.where((r) => r.members.contains(userId))];
    final addable = [...assignable.where((r) => !r.members.contains(userId))];
    final onSetRole = this.onSetRole;
    final rolesShown = held.isNotEmpty || (onSetRole != null && addable.isNotEmpty);

    Widget section(String title, Widget body) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
          ),
          const SizedBox(height: 4),
          body,
        ],
      ),
    );

    final details = [
      for (final p in card?.playing ?? const <PlayingNow>[])
        UntilGone(
          until: p.until?.toInt(),
          child: section(playingHeading(p), PlayingNowView(playing: p)),
        ),
      if (bio != null) section(context.l.aboutMe, SelectableText(bio, style: TextStyle(color: c.text, fontSize: 14))),
      if (card?.links case final links? when links.isNotEmpty)
        section(context.l.connections, LinkedAccountsView(userId: userId, links: links)),
      if (rolesShown)
        section(
          'ROLES',
          Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Their power in the room (Owner, Admin) when no role gives them one.
              if ((role, held.isEmpty) case (final role?, true)) RoleBadge(role: role),
              for (final r in held)
                ServerRoleChip(role: r, onRemove: onSetRole == null ? null : () => onSetRole(r, false)),
              if (onSetRole != null && addable.isNotEmpty)
                _AddRoleButton(roles: addable, onAdd: (r) => onSetRole(r, true)),
            ],
          ),
        ),
      if ((role, rolesShown) case (final role?, false))
        section(
          'ROLE',
          Align(
            alignment: Alignment.centerLeft,
            child: RoleBadge(role: role),
          ),
        ),
      if (offset != null)
        section(
          context.l.localTime,
          Text(
            card?.timeZone == null
                ? localTime(context, offset)
                : '${localTime(context, offset)}  ·  ${card!.timeZone!.replaceAll('_', ' ')}',
            style: TextStyle(color: c.text, fontSize: 14),
          ),
        ),
      if (memberSince case final since?)
        section(
          context.l.memberSince,
          Text(memberSinceText(context, since), style: TextStyle(color: c.text, fontSize: 14)),
        ),
      if (nowKnownAs case final now?)
        section(
          context.l.nowOnMiscord,
          Pressable(
            key: const ValueKey('profile-now-known-as'),
            onTap: onOpenNow,
            label: context.l.openProfileOf(now.name ?? now.userId),
            child: Row(
              children: [
                Icon(Icons.arrow_forward_rounded, size: 16, color: c.textMuted),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    now.name == null ? now.userId : '${now.name}  ·  ${now.userId}',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.link, fontSize: 14),
                  ),
                ),
              ],
            ),
          ),
        ),
      if (linked.isNotEmpty)
        section(
          context.l.alsoThem,
          Column(
            key: const ValueKey('profile-linked'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final id in linked)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Row(
                    children: [
                      Tooltip(
                        message: context.l.bothAccountsCarryAClaimSigned,
                        child: Icon(Icons.verified_rounded, size: 16, color: c.online),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: SelectableText(streamerId(context, id), style: TextStyle(color: c.text, fontSize: 14)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      if (tags case final tags?) section(context.l.tagsOnlyYouCanSeeThem, tags),
      if (note case final note?) section(context.l.noteOnlyYouCanSeeIt, note),
    ];

    // An open card plays its animated avatar and banner.
    return Playing(
      play: true,
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          width: sheet || panel ? null : profileCardWidth,
          clipBehavior: Clip.antiAlias,
          decoration: ShapeDecoration(
            shape: themed ? shape : shape.copyWith(side: BorderSide(color: accent?.withValues(alpha: 0.6) ?? c.border)),
            // The theme's colours edge the card; an accent alone tints its top.
            gradient: themed
                ? LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: theme)
                : LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color.alphaBlend((accent ?? c.panel).withValues(alpha: 0.28), c.panel), c.panel],
                  ),
            shadows: sheet || panel
                ? null
                : const [BoxShadow(color: Color(0x66000000), blurRadius: 24, offset: Offset(0, 8))],
          ),
          // Inside the edge, the theme shows through the card's own colour, so
          // the app's text still reads on it.
          padding: themed ? const EdgeInsets.all(3) : null,
          child: _ThemeWash(
            colors: themed ? theme : null,
            shape: shape,
            child: Stack(
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: _bannerHeight,
                      child: switch ((banner, bannerUrl)) {
                        (final ImageProvider image, _) => Image(image: image, fit: BoxFit.cover),
                        (null, final String url) => MxcImage(
                          mxc: url,
                          size: profileCardWidth * 2,
                          placeholder: ColoredBox(color: bannerColor),
                        ),
                        _ => ColoredBox(color: bannerColor),
                      },
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, _avatarSize / 2 + 8, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: SelectableText(
                                  shown,
                                  style: TextStyle(color: c.text, fontWeight: FontWeight.w800, fontSize: 20),
                                ),
                              ),
                              if (isDiscordGhost(userId)) ...[
                                const SizedBox(width: 8),
                                const DiscordTag(size: 12),
                              ] else if (card?.serverTag case final worn?) ...[
                                const SizedBox(width: 8),
                                ServerTagChip(tag: worn.tag, size: 12, tooltip: context.l.serverTag),
                              ],
                              // Their own words in this server, as beside their name there.
                              if (card?.label case final label? when label.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Tooltip(
                                    message: context.l.labelInThisServer,
                                    child: MemberLabel(key: const ValueKey('card-label'), label: label, size: 12),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              // A nickname in a server: their own name too.
                              if (card?.displayName case final global? when name != null && global != name)
                                Text('$global  ·  ', style: TextStyle(color: c.textMuted, fontSize: 13)),
                              Pressable(
                                onTap: () => Clipboard.setData(ClipboardData(text: userId)),
                                label: context.l.copyUserId(userId),
                                child: Tooltip(
                                  message: context.l.copyUserId2,
                                  child: Text(
                                    streamerId(context, userId),
                                    style: TextStyle(color: c.textMuted, fontSize: 13),
                                  ),
                                ),
                              ),
                              if (card?.pronouns case final pronouns?)
                                Text('  ·  $pronouns', style: TextStyle(color: c.textMuted, fontSize: 13)),
                              if (presence != null)
                                Text(
                                  '  ·  ${activityLabel(presence)}',
                                  style: TextStyle(color: c.textMuted, fontSize: 13),
                                ),
                            ],
                          ),
                          if (onSetStatus case final onSet?) ...[
                            const SizedBox(height: 10),
                            Tooltip(
                              message: status == null ? context.l.setACustomStatus : context.l.editCustomStatus,
                              child: _StatusBubble(status: status, onTap: onSet),
                            ),
                          ] else if (status != null) ...[
                            const SizedBox(height: 10),
                            _StatusBubble(status: status),
                          ],
                          if (details.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                              decoration: ShapeDecoration(
                                color: c.chat.withValues(alpha: 0.7),
                                shape: context.shapes.surface(8),
                              ),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: details),
                            ),
                          ],
                          if (onMessage != null || onEdit != null) ...[
                            const SizedBox(height: 14),
                            SizedBox(
                              width: double.infinity,
                              child: onEdit != null
                                  ? OutlinedButton.icon(
                                      onPressed: onEdit,
                                      icon: const Icon(Icons.edit_rounded, size: 18),
                                      label: Text(context.l.editProfile),
                                    )
                                  : FilledButton.icon(
                                      onPressed: onMessage,
                                      style: FilledButton.styleFrom(
                                        backgroundColor: buttonColor,
                                        foregroundColor: readableOn(buttonColor),
                                      ),
                                      icon: const Icon(Icons.chat_bubble_rounded, size: 18),
                                      label: Text(
                                        context.l.message(shown),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                            ),
                          ],
                          if (onEdit == null && blocking.canBlock(userId))
                            ListenableBuilder(
                              listenable: Listenable.merge([blocking, vips]),
                              builder: (context, _) => Wrap(
                                alignment: WrapAlignment.end,
                                children: [
                                  if (vips.canSet(userId) && !blocking.has(userId))
                                    TextButton.icon(
                                      key: const ValueKey('profile-vip'),
                                      style: TextButton.styleFrom(
                                        foregroundColor: vips.has(userId) ? c.accent : c.textMuted,
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      onPressed: () => toggleVip(context, userId, shown),
                                      icon: Icon(
                                        vips.has(userId) ? Icons.star_rounded : Icons.star_outline_rounded,
                                        size: 16,
                                      ),
                                      label: Text(vips.has(userId) ? 'VIP' : context.l.makeVip),
                                    ),
                                  TextButton.icon(
                                    key: const ValueKey('profile-block'),
                                    style: TextButton.styleFrom(
                                      foregroundColor: blocking.has(userId) ? c.textMuted : c.mention,
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    onPressed: () => toggleBlock(context, userId, shown),
                                    icon: const Icon(Icons.block_rounded, size: 16),
                                    label: Text(blocking.has(userId) ? context.l.unblock : context.l.block2),
                                  ),
                                ],
                              ),
                            ),
                          if (verified == true) ...[
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Icon(Icons.verified_user_rounded, size: 16, color: c.online),
                                const SizedBox(width: 6),
                                Text(
                                  context.l.verified,
                                  style: TextStyle(color: c.online, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ] else if (verified == false) ...[
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Icon(Icons.gpp_maybe_rounded, size: 16, color: c.textFaint),
                                const SizedBox(width: 6),
                                Text(
                                  context.l.notVerified,
                                  style: TextStyle(color: c.textMuted, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                            if (onVerify != null) ...[
                              const SizedBox(height: 8),
                              SizedBox(
                                width: double.infinity,
                                child: OutlinedButton.icon(
                                  onPressed: onVerify,
                                  icon: const Icon(Icons.verified_user_outlined, size: 18),
                                  label: Text(context.l.verifyByComparingEmoji),
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                Positioned(
                  left: 12,
                  top: _bannerHeight - _avatarSize / 2,
                  child: Container(
                    padding: const EdgeInsets.all(5),
                    decoration: ShapeDecoration(
                      shape: context.shapes.avatar(_avatarSize + 10),
                      color: Color.alphaBlend(
                        (themed ? theme.first : accent ?? c.panel).withValues(alpha: themed ? 0.35 : 0.2),
                        c.panel,
                      ),
                    ),
                    child: DecoratedAvatar(
                      decoration: chatLook(context).showsFlair(Flair.decorations) ? card?.avatarDecoration : null,
                      size: _avatarSize,
                      colors: decorationColors(
                        theme: card?.themeColors ?? const [],
                        accent: card?.accentColor,
                        fallback: c.accent,
                      ),
                      playOnShow: true,
                      dot: avatar != null ? null : presenceDotFor(context, userId, _avatarSize),
                      child: avatar != null
                          ? ShapeClip(
                              shape: context.shapes.avatar(_avatarSize),
                              child: Image(image: avatar!, width: _avatarSize, height: _avatarSize, fit: BoxFit.cover),
                            )
                          : PresenceAvatar(userId: userId, name: shown, mxc: avatarUrl, size: _avatarSize),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: ProfileEffectLayer(
                    effect: chatLook(context).showsFlair(Flair.effects) ? card?.profileEffect : null,
                    colors: decorationColors(
                      theme: card?.themeColors ?? const [],
                      accent: card?.accentColor,
                      fallback: c.accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The card's body over a profile theme: the card's colour, thinned so the
/// theme glows through it, top colour to bottom.
class _ThemeWash extends StatelessWidget {
  const _ThemeWash({required this.colors, required this.shape, required this.child});

  final List<Color>? colors;
  final ShapeBorder shape;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = this.colors;
    if (colors == null) return child;
    final c = context.colors;
    return DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [for (final color in colors) Color.alphaBlend(c.panel.withValues(alpha: 0.72), color)],
        ),
      ),
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: shape),
        child: child,
      ),
    );
  }
}

/// The "+" after someone's roles: a menu of the roles they don't have yet.
class _AddRoleButton extends StatelessWidget {
  const _AddRoleButton({required this.roles, required this.onAdd});

  final List<ServerRole> roles;
  final ValueChanged<ServerRole> onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: context.l.addRole,
      child: Material(
        color: c.elevated,
        shape: context.shapes.control(6),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTapUp: (d) => showContextMenu(context, d.globalPosition, [
            for (final r in roles)
              MenuItemButton(
                onPressed: () => onAdd(r),
                leadingIcon: Icon(Icons.circle, size: 12, color: serverRoleColor(context, r)),
                style: MenuItemButton.styleFrom(minimumSize: const Size(180, 36)),
                child: Text(
                  r.name,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
                ),
              ),
          ]),
          onTap: () {},
          child: SizedBox(width: 26, height: 26, child: Icon(Icons.add_rounded, size: 16, color: c.textMuted)),
        ),
      ),
    );
  }
}

/// Discord's speech-bubble status: an emoji and a few words. On our own
/// card it's a button ([onTap]), and asks for a status when there's none.
class _StatusBubble extends StatelessWidget {
  const _StatusBubble({required this.status, this.onTap});

  final UserStatus? status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final status = this.status;
    final shape = context.shapes.corners(
      const BorderRadius.only(
        topRight: Radius.circular(12),
        bottomLeft: Radius.circular(12),
        bottomRight: Radius.circular(12),
        topLeft: Radius.circular(3),
      ),
    );
    final emoji = status?.emoji ?? '';
    final text = status?.text ?? '';
    final bubble = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (status == null) ...[
            Icon(Icons.add_reaction_outlined, size: 18, color: c.textMuted),
            const SizedBox(width: 6),
            Flexible(
              child: Text(context.l.setAStatus, style: TextStyle(color: c.textMuted, fontSize: 14)),
            ),
          ] else ...[
            if (emoji.isNotEmpty) Text(emoji, style: const TextStyle(fontSize: 16)),
            if (emoji.isNotEmpty && text.isNotEmpty) const SizedBox(width: 6),
            if (text.isNotEmpty)
              Flexible(
                child: Text(text, style: TextStyle(color: c.text, fontSize: 14)),
              ),
            if (onTap != null) ...[const SizedBox(width: 8), Icon(Icons.edit_rounded, size: 14, color: c.textMuted)],
          ],
        ],
      ),
    );
    return Material(
      color: c.elevated,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? bubble : InkWell(onTap: onTap, child: bubble),
    );
  }
}

/// A status in one line, for the user panel: "🎮 raiding".
String statusLine(UserStatus status) => [status.emoji, status.text].where((s) => s.isNotEmpty).join(' ');

/// [child] until [until] (ms since the epoch), then nothing: what someone
/// was playing, dropped when it stops counting while the card's open.
class UntilGone extends StatefulWidget {
  const UntilGone({super.key, required this.until, required this.child});

  final int? until;
  final Widget child;

  @override
  State<UntilGone> createState() => _UntilGoneState();
}

class _UntilGoneState extends State<UntilGone> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _arm();
  }

  @override
  void didUpdateWidget(UntilGone old) {
    super.didUpdateWidget(old);
    if (old.until != widget.until) _arm();
  }

  void _arm() {
    _timer?.cancel();
    final until = widget.until;
    if (until == null) return;
    final left = until - clock().millisecondsSinceEpoch;
    if (left > 0) _timer = Timer(Duration(milliseconds: left), () => mounted ? setState(() {}) : null);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final until = widget.until;
    return until == null || until > clock().millisecondsSinceEpoch ? widget.child : const SizedBox.shrink();
  }
}
