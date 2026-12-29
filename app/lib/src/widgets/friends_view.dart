import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../presence.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../timeline/room_view.dart' show RoomHeader;
import 'avatar.dart';
import '../l10n.dart';
import '../streamer_mode.dart';

const friendsIcon = Icons.people_alt_rounded;

/// What the Friends view asks of the client, so tests can stand in.
class FriendCalls {
  const FriendCalls({
    required this.add,
    required this.acceptInvite,
    required this.remove,
    required this.declineInvite,
    required this.search,
  });

  factory FriendCalls.of(MiscordClient client) => FriendCalls(
    add: (userId) => client.addFriend(userId: userId),
    acceptInvite: (roomId) => client.acceptFriendInvite(roomId: roomId),
    remove: (userId) => client.removeFriend(userId: userId),
    declineInvite: (roomId) => client.declineInvite(roomId: roomId, block: false),
    search: (term) => client.searchUsers(term: term),
  );

  /// Asks, or accepts their asking; gives the DM.
  final Future<String> Function(String userId) add;
  final Future<void> Function(String roomId) acceptInvite;

  /// Removes, declines or cancels.
  final Future<void> Function(String userId) remove;
  final Future<void> Function(String roomId) declineInvite;
  final Future<List<Profile>> Function(String term) search;
}

/// A friend or a request, with what's shown of them.
typedef FriendRow = ({
  String userId,
  String name,
  String? avatar,
  FriendStanding standing,
  String? roomId,

  /// A request that came as an invite, not yet accepted.
  Invite? invite,
});

/// Everyone in [list]'s friends and friend requests, named after their DM.
List<FriendRow> friendRows(ServerList list) {
  final dms = {
    for (final dm in [...list.directMessages, ...list.closedDirectMessages]) dm.roomId: dm,
  };
  final rows = <FriendRow>[
    for (final f in list.friends)
      (
        userId: f.userId,
        name: dms[f.roomId]?.name ?? f.userId,
        avatar: dms[f.roomId]?.avatarUrl,
        standing: f.standing,
        roomId: f.roomId,
        invite: null,
      ),
  ];
  final known = {for (final r in rows) r.userId};
  for (final i in list.invites.where((i) => i.friendRequest && !i.filtered)) {
    final who = i.inviterId;
    if (who == null || known.contains(who)) continue;
    rows.add((
      userId: who,
      name: i.inviterName ?? who,
      avatar: i.inviterAvatar,
      standing: FriendStanding.received,
      roomId: null,
      invite: i,
    ));
  }
  return rows;
}

/// How many friend requests wait for us.
int friendRequestsWaiting(ServerList list) =>
    friendRows(list).where((r) => r.standing == FriendStanding.received).length;

/// Where we stand with [userId], if anywhere.
FriendStanding? friendStanding(ServerList list, String userId) =>
    list.friends.where((f) => f.userId == userId).firstOrNull?.standing;

enum _Tab { online, all, pending, add }

/// Discord's Friends page: who's online first, everyone, requests either
/// way, and asking someone new.
class FriendsView extends StatefulWidget {
  const FriendsView({
    super.key,
    required this.list,
    required this.calls,
    required this.onMessage,
    this.onBack,
    this.activeNow,
  });

  final ServerList list;
  final FriendCalls calls;

  /// Opens our DM with someone: its room ID and their name.
  final void Function(String roomId, String name) onMessage;
  final VoidCallback? onBack;

  /// What friends are up to: beside the list on wide screens, over who's
  /// online on narrow ones.
  final Widget Function({required bool inline})? activeNow;

  @override
  State<FriendsView> createState() => _FriendsViewState();
}

class _FriendsViewState extends State<FriendsView> {
  late _Tab _tab = friendRequestsWaiting(widget.list) > 0 ? _Tab.pending : _Tab.online;
  final _busy = <String>{};
  PresenceStore? _presence;

  List<FriendRow> get _rows => friendRows(widget.list);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _presence = PresenceScope.maybeOf(context);
    _follow();
  }

  @override
  void didUpdateWidget(FriendsView old) {
    super.didUpdateWidget(old);
    _follow();
  }

  void _follow() => _presence?.follow(#friends, [for (final r in _rows) r.userId]);

  @override
  void dispose() {
    _presence?.unfollow(#friends);
    super.dispose();
  }

  Future<void> _do(String userId, Future<void> Function() call, String failed) async {
    setState(() => _busy.add(userId));
    try {
      await call();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text('$failed: ${errorText(e)}')));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(userId));
    }
  }

  Future<void> _remove(FriendRow row) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: dialog.colors.sidebar,
        title: Text(context.l.remove4(row.name)),
        content: Text(context.l.youllStopBeingFriendsOnBoth),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(context.l.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: dialog.colors.mention),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(context.l.removeFriend),
          ),
        ],
      ),
    );
    if (ok == true) await _do(row.userId, () => widget.calls.remove(row.userId), words.couldntRemoveThem);
  }

  VoidCallback? _accept(FriendRow r) {
    if (r.standing != FriendStanding.received) return null;
    final invite = r.invite;
    return () => _do(
      r.userId,
      () => invite != null ? widget.calls.acceptInvite(invite.roomId) : widget.calls.add(r.userId),
      context.l.couldntAccept,
    );
  }

  VoidCallback? _decline(FriendRow r) {
    if (r.standing == FriendStanding.friends) return null;
    final invite = r.invite;
    return () => _do(
      r.userId,
      () => invite != null ? widget.calls.declineInvite(invite.roomId) : widget.calls.remove(r.userId),
      r.standing == FriendStanding.sent ? context.l.couldntCancelIt : context.l.couldntIgnoreIt,
    );
  }

  bool _online(FriendRow r) {
    final p = _presence?.of(r.userId);
    return p != null && p.activity != Activity.offline;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final rows = _rows;
    final friends = rows.where((r) => r.standing == FriendStanding.friends).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final presenceWorks = _presence?.works ?? false;
    final online = presenceWorks ? friends.where(_online).toList() : friends;
    final pending = rows.where((r) => r.standing != FriendStanding.friends).toList();
    final waiting = pending.where((r) => r.standing == FriendStanding.received).length;
    final list = switch (_tab) {
      _Tab.online => online,
      // Online first, as Home shows them.
      _Tab.all => [...friends.where(_online), ...friends.where((r) => !_online(r))],
      _Tab.pending => [
        ...pending.where((r) => r.standing == FriendStanding.received),
        ...pending.where((r) => r.standing == FriendStanding.sent),
      ],
      _Tab.add => const <FriendRow>[],
    };
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    final inline = wide || _tab != _Tab.online ? null : widget.activeNow?.call(inline: true);
    final body = _tab == _Tab.add
        ? _AddFriend(calls: widget.calls, rows: rows)
        : list.isEmpty
        ? _Empty(tab: _tab)
        : ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              ?inline,
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                child: Text(
                  switch (_tab) {
                    _Tab.online when !presenceWorks => 'Friends — ${list.length}',
                    _Tab.online => 'Online — ${list.length}',
                    _Tab.all => context.l.allFriends(list.length),
                    _ => 'Pending — ${list.length}',
                  }.toUpperCase(),
                  style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
                ),
              ),
              for (final r in list)
                _FriendTile(
                  key: ValueKey('friend-${r.userId}'),
                  row: r,
                  busy: _busy.contains(r.userId),
                  onMessage: r.roomId == null ? null : () => widget.onMessage(r.roomId!, r.name),
                  onAccept: _accept(r),
                  onDecline: _decline(r),
                  onRemove: r.standing == FriendStanding.friends ? () => _remove(r) : null,
                ),
            ],
          );
    return Container(
      color: c.chatFill,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RoomHeader(name: 'Friends', icon: friendsIcon, onBack: widget.onBack),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
            child: Row(
              children: [
                for (final (tab, label) in [
                  (_Tab.online, 'Online'),
                  (_Tab.all, 'All'),
                  (_Tab.pending, waiting > 0 ? 'Pending · $waiting' : context.l.pending),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(label),
                      selected: _tab == tab,
                      onSelected: (_) => setState(() => _tab = tab),
                    ),
                  ),
                FilledButton.tonal(
                  onPressed: () => setState(() => _tab = _Tab.add),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    backgroundColor: _tab == _Tab.add ? null : c.online.withValues(alpha: 0.85),
                  ),
                  child: Text(context.l.addFriend, style: TextStyle(color: _tab == _Tab.add ? c.online : Colors.white)),
                ),
              ],
            ),
          ),
          Expanded(
            child: switch (widget.activeNow) {
              final activeNow? when wide => Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: body),
                  VerticalDivider(width: 1, color: c.border),
                  SizedBox(width: 340, child: activeNow(inline: false)),
                ],
              ),
              _ => body,
            },
          ),
        ],
      ),
    );
  }
}

class _FriendTile extends StatelessWidget {
  const _FriendTile({
    super.key,
    required this.row,
    required this.busy,
    this.onMessage,
    this.onAccept,
    this.onDecline,
    this.onRemove,
  });

  final FriendRow row;
  final bool busy;
  final VoidCallback? onMessage;
  final VoidCallback? onAccept;
  final VoidCallback? onDecline;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final p = PresenceScope.maybeOf(context)?.of(row.userId);
    final line = switch (row.standing) {
      FriendStanding.received => context.l.wantsToBeFriends,
      FriendStanding.sent => context.l.friendRequestSent,
      FriendStanding.friends =>
        p?.statusMsg?.trim().isNotEmpty == true
            ? p!.statusMsg!.trim()
            : p == null
            ? row.userId
            : activityLabel(p),
    };
    Widget button(String tip, IconData icon, VoidCallback? onPressed, {Color? color}) => Padding(
      padding: const EdgeInsets.only(left: 6),
      child: IconButton.filledTonal(
        tooltip: tip,
        onPressed: busy ? null : onPressed,
        icon: Icon(icon, size: 20, color: color ?? c.textMuted),
      ),
    );
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onMessage,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          child: Row(
            children: [
              PresenceAvatar(userId: row.userId, name: row.name, mxc: row.avatar, size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      row.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.text, fontSize: 15, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      line,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.textMuted, fontSize: 13),
                    ),
                  ],
                ),
              ),
              if (onMessage != null && row.standing == FriendStanding.friends)
                button('Message', Icons.chat_bubble_rounded, onMessage),
              if (onAccept != null) button('Accept', Icons.check_rounded, onAccept, color: c.online),
              if (onDecline != null)
                button(
                  row.standing == FriendStanding.sent ? context.l.cancel : context.l.ignore,
                  Icons.close_rounded,
                  onDecline,
                ),
              if (onRemove != null)
                MenuAnchor(
                  menuChildren: [
                    MenuItemButton(
                      onPressed: onRemove,
                      child: Text(context.l.removeFriend, style: TextStyle(color: c.mention)),
                    ),
                  ],
                  builder: (context, menu, _) =>
                      button('More', Icons.more_vert_rounded, () => menu.isOpen ? menu.close() : menu.open()),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.tab});

  final _Tab tab;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (title, line) = switch (tab) {
      _Tab.online => (context.l.nobodysAround, context.l.friendsWhoAreOnlineShowUp),
      _Tab.pending => (context.l.noFriendRequests, context.l.requestsYouSendOrGetWait),
      _ => (context.l.noFriendsYet, context.l.addSomeoneByTheirMatrixId),
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(color: c.panel, shape: BoxShape.circle),
              child: Icon(friendsIcon, size: 36, color: c.textFaint),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: TextStyle(color: c.text, fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              line,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.textMuted, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asking someone: by their Matrix ID, or picked from who the homeserver
/// finds.
class _AddFriend extends StatefulWidget {
  const _AddFriend({required this.calls, required this.rows});

  final FriendCalls calls;
  final List<FriendRow> rows;

  @override
  State<_AddFriend> createState() => _AddFriendState();
}

class _AddFriendState extends State<_AddFriend> {
  final _field = TextEditingController();
  Timer? _debounce;
  List<Profile> _found = const [];
  String? _said;
  bool _failed = false;
  final _sending = <String>{};

  @override
  void dispose() {
    _debounce?.cancel();
    _field.dispose();
    super.dispose();
  }

  void _changed(String text) {
    _debounce?.cancel();
    setState(() => _said = null);
    final term = text.trim();
    if (term.length < 2) {
      setState(() => _found = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final found = await widget.calls.search(term);
        if (mounted && _field.text.trim() == term) setState(() => _found = found);
      } catch (_) {
        // Searching is a help; the ID can still be sent as typed.
      }
    });
  }

  void _tell(String said, {required bool failed}) {
    if (!mounted) return;
    setState(() {
      _said = said;
      _failed = failed;
    });
  }

  Future<void> _send(String userId, String name) async {
    setState(() => _sending.add(userId));
    try {
      await widget.calls.add(userId);
      _tell(words.friendRequestSentTo(name), failed: false);
    } catch (e) {
      _tell(words.couldntSendIt(errorText(e)), failed: true);
    } finally {
      if (mounted) setState(() => _sending.remove(userId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final typed = _field.text.trim();
    final validId = RegExp(r'^@[^:\s]+:\S+$').hasMatch(typed);
    final standing = {for (final r in widget.rows) r.userId: r.standing};
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        Text(
          context.l.addFriend2,
          style: TextStyle(color: c.text, fontSize: 15, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(context.l.askSomeoneByTheirMatrixId, style: TextStyle(color: c.textMuted, fontSize: 14)),
        const SizedBox(height: 12),
        TextField(
          controller: _field,
          autofocus: true,
          onChanged: _changed,
          onSubmitted: validId ? (_) => _send(typed, typed) : null,
          decoration: InputDecoration(
            hintText: '@name:server',
            suffixIcon: Padding(
              padding: const EdgeInsets.all(6),
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
                onPressed: validId && !_sending.contains(typed) ? () => _send(typed, typed) : null,
                child: Text(context.l.sendFriendRequest),
              ),
            ),
          ),
        ),
        if (_said case final said?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(said, style: TextStyle(color: _failed ? c.mention : c.online, fontSize: 13)),
          ),
        const SizedBox(height: 12),
        for (final p in _found)
          ListTile(
            key: ValueKey('found-${p.userId}'),
            contentPadding: EdgeInsets.zero,
            leading: Avatar(userId: p.userId, name: p.displayName ?? p.userId, mxc: p.avatarUrl, size: 36),
            title: Text(p.displayName ?? streamerId(context, p.userId), style: TextStyle(color: c.text)),
            subtitle: Text(streamerId(context, p.userId), style: TextStyle(color: c.textMuted)),
            trailing: switch (standing[p.userId]) {
              FriendStanding.friends => Text(context.l.friends, style: TextStyle(color: c.textMuted)),
              FriendStanding.sent => Text(context.l.sent, style: TextStyle(color: c.textMuted)),
              final s => TextButton(
                onPressed: _sending.contains(p.userId) ? null : () => _send(p.userId, p.displayName ?? p.userId),
                child: Text(s == FriendStanding.received ? context.l.accept : context.l.add2),
              ),
            },
          ),
      ],
    );
  }
}
