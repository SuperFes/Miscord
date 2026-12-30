import 'package:material_ui/material_ui.dart';

import '../room_windows.dart';
import '../voice.dart';
import 'voice_widgets.dart' show voicePanelSpace;
import '../media.dart';
import '../presence.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'pressable.dart';
import 'avatar.dart';
import '../chat_folders.dart';
import 'catch_up.dart' show catchUpIcon;
import 'chat_folders.dart';
import 'channel_list.dart';
import 'dm_actions.dart';
import 'friends_view.dart' show friendsIcon, friendRequestsWaiting, friendStanding;
import 'notify_menu.dart';
import 'server_rail.dart' show MentionBadge, initials;
import '../session_store.dart' show AccountInfo;

import 'package:flutter/foundation.dart' show mergeSort;

import '../l10n.dart';
import '../streamer_mode.dart';

/// Home: invites, direct messages, and rooms that aren't in any server.
class HomeList extends StatelessWidget {
  const HomeList({
    super.key,
    required this.list,
    this.me,
    required this.selected,
    required this.onOpen,
    required this.onInvite,
    required this.onAccept,
    required this.onDecline,
    required this.onNewMessage,
    required this.notify,
    this.mentionsSelected = false,
    this.unreadMentions = 0,
    this.onMentions,
    this.unreadsSelected = false,
    this.unreadRooms = 0,
    this.onUnreads,
    this.banner,
    this.savedSelected = false,
    this.upcomingSelected = false,
    this.onUpcoming,
    this.onSaved,
    this.onSearch,
    this.onFind,
    this.dmActions,
    this.onAddPeople,
    this.onLeaveRoom,
    this.otherDms = const [],
    this.onOpenOther,
    this.friendsSelected = false,
    this.onFriends,
    this.chatFolders,
  });

  /// Folders of conversations, as chips above them; none without it.
  final ChatFolders? chatFolders;

  /// Opens Friends; no shortcut without it.
  final VoidCallback? onFriends;
  final bool friendsSelected;

  final ServerList list;

  /// Other accounts' direct messages, shown among ours when the merged
  /// view is on, each marked with its account.
  final List<OtherDm> otherDms;

  /// Opens one of [otherDms]: its account, then the conversation.
  final void Function(OtherDm dm)? onOpenOther;

  /// Our user ID, to tell the note to self.
  final String? me;
  final bool mentionsSelected;
  final int unreadMentions;

  /// Opens every mention; no shortcut without it.
  final VoidCallback? onMentions;

  /// Opens every unread message; no shortcut without it.
  final VoidCallback? onUnreads;

  /// Above everything, such as the welcome back after a long time away.
  final Widget? banner;
  final bool unreadsSelected;

  /// How many conversations are unread, beside the shortcut.
  final int unreadRooms;

  /// Opens the messages saved for later; no shortcut without it.
  final VoidCallback? onSaved;
  final bool savedSelected;

  /// Every server's events, together.
  final bool upcomingSelected;
  final VoidCallback? onUpcoming;

  /// Searches everything (on phones).
  final VoidCallback? onSearch;

  /// The open room or previewed invite.
  final String? selected;
  final ValueChanged<RoomSummary> onOpen;
  final ValueChanged<Invite> onInvite;
  final Future<void> Function(Invite invite) onAccept;
  final Future<void> Function(Invite invite) onDecline;
  final VoidCallback onNewMessage;

  /// The "Find or start a conversation" box: the quick switcher. Without
  /// it, the box starts a new message.
  final VoidCallback? onFind;
  final NotifyActions notify;

  /// Close, rename and leave in a DM's menu; not offered without them.
  final DmActions? dmActions;

  /// Invites people to a room or group DM; not offered without it.
  final ValueChanged<RoomSummary>? onAddPeople;

  /// Leaves one of the other rooms; not offered without it.
  final ValueChanged<RoomSummary>? onLeaveRoom;

  @override
  Widget build(BuildContext context) {
    final folders = chatFolders;
    if (folders == null) return _build(context, const [], null);
    return ListenableBuilder(
      listenable: Listenable.merge([folders, openChatFolder]),
      builder: (context, _) {
        final open = folders.value.where((f) => f.id == openChatFolder.value).firstOrNull;
        return _build(context, folders.value, open);
      },
    );
  }

  /// Every conversation a folder can take: DMs, then rooms in no server.
  List<RoomSummary> get _conversations => [...list.directMessages, ...list.orphans];

  int _unreadIn(ChatFolder f) => [
    for (final dm in list.directMessages)
      if (f.has(dm, chatKindOf(dm, orphan: false)) && unread(dm)) dm,
    for (final r in list.orphans)
      if (f.has(r, ChatKind.rooms) && unread(r)) r,
  ].length;

  Widget _build(BuildContext context, List<ChatFolder> folders, ChatFolder? open) {
    final c = context.colors;
    final dms = open == null
        ? mergeDms(list.directMessages, otherDms)
        : [
            for (final dm in list.directMessages)
              if (open.has(dm, chatKindOf(dm, orphan: false))) dm,
          ];
    final orphans = open == null ? list.orphans : [...list.orphans.where((r) => open.has(r, ChatKind.rooms))];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FindBar(onTap: onFind ?? onNewMessage),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              8,
              0,
              8,
              88 + (VoiceScope.maybeOf(context)?.state == null ? 0 : voicePanelSpace),
            ),
            children: [
              ?banner,
              if (onFriends case final onFriends?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: ShortcutRow(
                    icon: friendsIcon,
                    label: context.l.friends,
                    selected: friendsSelected,
                    onTap: onFriends,
                    badge: friendRequestsWaiting(list),
                  ),
                ),
              if (onMentions case final onMentions?)
                Padding(
                  padding: EdgeInsets.only(top: onFriends == null ? 8 : 0),
                  child: ShortcutRow(
                    icon: Icons.alternate_email_rounded,
                    label: context.l.mentions,
                    selected: mentionsSelected,
                    onTap: onMentions,
                    badge: unreadMentions,
                  ),
                ),
              // Only while there's something to catch up on, or it's open.
              if (onUnreads case final onUnreads? when unreadRooms > 0 || unreadsSelected)
                ShortcutRow(
                  icon: catchUpIcon,
                  label: context.l.catchUp,
                  selected: unreadsSelected,
                  onTap: onUnreads,
                  note: unreadRooms == 0 ? null : '$unreadRooms',
                ),
              if (onSaved case final onSaved?)
                ShortcutRow(
                  icon: Icons.bookmark_rounded,
                  label: context.l.saved,
                  selected: savedSelected,
                  onTap: onSaved,
                ),
              if (onUpcoming case final onUpcoming? when list.servers.isNotEmpty)
                ShortcutRow(
                  icon: Icons.event_rounded,
                  label: context.l.upcoming,
                  selected: upcomingSelected,
                  onTap: onUpcoming,
                ),
              if (onSearch case final onSearch?)
                ShortcutRow(icon: Icons.search_rounded, label: context.l.search, selected: false, onTap: onSearch),
              if (list.invites.where((i) => !i.request && !_inFriends(i)).toList() case final invites
                  when invites.isNotEmpty) ...[
                SectionTitle(title: context.l.invites2(invites.length)),
                for (final invite in invites)
                  InviteRow(
                    invite: invite,
                    selected: invite.roomId == selected,
                    onTap: () => onInvite(invite),
                    onAccept: () => onAccept(invite),
                    onDecline: () => onDecline(invite),
                  ),
              ],
              if (list.invites.where((i) => i.request && !_inFriends(i)).toList() case final requests
                  when requests.isNotEmpty) ...[
                SectionTitle(title: context.l.messageRequests(requests.length)),
                for (final invite in requests)
                  InviteRow(
                    invite: invite,
                    selected: invite.roomId == selected,
                    onTap: () => onInvite(invite),
                    onAccept: () => onAccept(invite),
                    onDecline: () => onDecline(invite),
                  ),
              ],
              if (chatFolders case final store? when folders.isNotEmpty)
                ChatFolderBar(
                  folders: folders,
                  open: open?.id,
                  unreadIn: _unreadIn,
                  onOpen: setOpenChatFolder,
                  onEdit: (f) => editChatFolder(context, store, folder: f, conversations: _conversations),
                ),
              SectionTitle(
                title: open == null ? context.l.directMessages : open.name,
                action: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (chatFolders case final store? when folders.isEmpty && _conversations.length > 1)
                      IconButton(
                        key: const ValueKey('folder-new'),
                        tooltip: context.l.makeAFolder,
                        onPressed: () => editChatFolder(context, store, conversations: _conversations),
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        icon: Icon(Icons.create_new_folder_outlined, color: c.textMuted),
                      ),
                    IconButton(
                      tooltip: context.l.newMessage,
                      onPressed: onNewMessage,
                      visualDensity: VisualDensity.compact,
                      iconSize: 18,
                      icon: Icon(Icons.add_rounded, color: c.textMuted),
                    ),
                  ],
                ),
              ),
              for (final entry in dms)
                if (entry case (:AccountInfo account, :RoomSummary room))
                  DirectMessageRow(
                    key: ValueKey('other-dm-${account.id}-${room.roomId}'),
                    room: room,
                    me: account.userId,
                    account: account,
                    selected: false,
                    onTap: () => onOpenOther?.call((account: account, room: room)),
                  )
                else if (entry case final RoomSummary dm)
                  DirectMessageRow(
                    room: dm,
                    me: me,
                    selected: dm.roomId == selected,
                    onTap: () => onOpen(dm),
                    onMenu: (position) => _menu(context, position, dm, 'conversation'),
                  ),
              if (dms.isEmpty && (open == null || orphans.isEmpty))
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                  child: Text(
                    open == null
                        ? context.l.noConversationsYetStartOneWith
                        : context.l.nothingInNowPutConversationsIn(open.name),
                    style: TextStyle(color: c.textFaint, fontSize: 13),
                  ),
                ),
              if (orphans.isNotEmpty) ...[
                SectionTitle(title: context.l.otherRooms),
                for (final r in orphans)
                  ChannelRow(
                    leading: Avatar(userId: r.roomId, name: r.name ?? r.roomId, mxc: r.avatarUrl, size: 24),
                    channel: Channel(
                      roomId: r.roomId,
                      name: r.name,
                      kind: ChannelKind.text,
                      joined: true,
                      suggested: false,
                      via: const [],
                      unread: r.unread,
                      notify: r.notify,
                      private: false,
                      announcement: false,
                      nsfw: false,
                      stage: false,
                    ),
                    selected: r.roomId == selected,
                    unread: isUnread(true, r.unread, r.notify),
                    onTap: () => onOpen(r),
                    onMenu: (position) => _menu(context, position, r, 'room'),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  /// A friend request waits in Friends, when it's there.
  bool _inFriends(Invite i) => onFriends != null && i.friendRequest && !i.filtered;

  void _menu(BuildContext context, Offset position, RoomSummary r, String noun) => showContextMenu(context, position, [
    if (onAddPeople case final add? when noun == 'room' || isGroupDm(r)) ...[
      MenuItemButton(
        onPressed: () => add(r),
        leadingIcon: const SizedBox(width: 18),
        trailingIcon: Icon(Icons.person_add_alt_1_rounded, size: 18, color: context.colors.accent),
        style: MenuItemButton.styleFrom(minimumSize: const Size(220, 36)),
        child: Text(
          context.l.invitePeople,
          style: TextStyle(color: context.colors.accent, fontWeight: FontWeight.w600),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Divider(height: 1, color: context.colors.border),
      ),
    ],
    if (RoomWindows.instance.canOpenFromMenu) ...[
      menuItem(
        context,
        context.l.openInNewWindow,
        Icons.open_in_new_rounded,
        () => RoomWindows.instance.opener!(r.roomId),
      ),
      menuDivider(context),
    ],
    ...notifyMenuItems(
      context,
      noun: noun,
      level: r.notify,
      unread: isUnread(true, r.unread, r.notify) || r.unread.highlights > BigInt.zero,
      onMarkRead: () => notify.markRead(r.roomId),
      onMarkUnread: notify.markUnread == null ? null : () => notify.markUnread!(r.roomId),
      onLevel: (level) => notify.setLevel(r.roomId, level),
      onLinkPreviews: notify.linkPreviews == null ? null : () => notify.linkPreviews!(r.roomId, r.name ?? r.roomId),
      onBackground: notify.background == null ? null : () => notify.background!(r.roomId, r.name ?? r.roomId),
      cadence: notify.ownCadence(r.roomId),
      onCadence: notify.setCadence == null ? null : (c) => notify.setCadence!(r.roomId, false, c),
      vipId: r.roomId,
      readAloudId: r.roomId,
      readAloudName: r.name,
    ),
    if (dmActions case final actions? when noun == 'conversation')
      ...dmMenuItems(
        context,
        r,
        actions,
        friend: switch (r.dmPartner) {
          final partner? when !isGroupDm(r) && partner != me => (standing: friendStanding(list, partner)),
          _ => null,
        },
      ),
    if (chatFolders case final store?) ...[
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Divider(height: 1, color: context.colors.border),
      ),
      for (final f in store.value)
        MenuItemButton(
          key: ValueKey('in-folder-${f.id}'),
          onPressed: () => store.put(f.withRoom(r.roomId, !f.rooms.contains(r.roomId))).catchError((Object e) {
            debugPrint('chat folders: $e');
          }),
          leadingIcon: SizedBox(
            width: 18,
            child: f.rooms.contains(r.roomId)
                ? Icon(Icons.check_rounded, size: 18, color: context.colors.accent)
                : null,
          ),
          style: MenuItemButton.styleFrom(minimumSize: const Size(220, 36)),
          child: Text(f.rooms.contains(r.roomId) ? context.l.inLabel(f.name) : context.l.putIn(f.name)),
        ),
      if (store.value.length < ChatFolder.most)
        MenuItemButton(
          onPressed: () => editChatFolder(context, store, conversations: _conversations, putIn: r.roomId),
          leadingIcon: const SizedBox(width: 18),
          trailingIcon: Icon(Icons.create_new_folder_outlined, size: 18, color: context.colors.textMuted),
          style: MenuItemButton.styleFrom(minimumSize: const Size(220, 36)),
          child: Text(context.l.newFolderWithIt),
        ),
    ],
    if (onLeaveRoom case final leave? when noun == 'room') ...[
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Divider(height: 1, color: context.colors.border),
      ),
      MenuItemButton(
        onPressed: () => leave(r),
        leadingIcon: const SizedBox(width: 18),
        trailingIcon: Icon(Icons.logout_rounded, size: 18, color: context.colors.mention),
        style: MenuItemButton.styleFrom(minimumSize: const Size(220, 36)),
        child: Text(
          context.l.leaveRoom,
          style: TextStyle(color: context.colors.mention, fontWeight: FontWeight.w500),
        ),
      ),
    ],
  ]);
}

/// Discord's "Find or start a conversation" box at the top of Home.
class _FindBar extends StatelessWidget {
  const _FindBar({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Material(
        color: c.rail,
        shape: context.shapes.control(6),
        child: InkWell(
          onTap: onTap,
          customBorder: context.shapes.control(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.l.findOrStartAConversation,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.textFaint, fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                ),
                Icon(Icons.search_rounded, size: 16, color: c.textFaint),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// An uppercase sidebar heading, with an optional button at the end.
class SectionTitle extends StatelessWidget {
  const SectionTitle({super.key, required this.title, this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: EdgeInsets.fromLTRB(10, 16, action == null ? 8 : 0, action == null ? 4 : 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title.toUpperCase(),
              style: TextStyle(color: c.textFaint, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.4),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

/// How many unread messages a DM badge shows: in a DM every message
/// counts, as on Discord. Muted ones show none.
int dmBadgeCount(RoomSummary dm) {
  if (dm.notify == NotifyLevel.mute) return 0;
  final u = dm.unread;
  return (u.notifications > u.highlights ? u.notifications : u.highlights).toInt();
}

/// A group DM: more than the two of you.
bool isGroupDm(RoomSummary dm) => dm.memberCount > BigInt.two;

/// The note to self: a DM whose only person is us.
bool isNoteToSelf(RoomSummary dm, String? me) => me != null && dm.dmPartner == me;

/// The avatar for a DM: the person's picture, or a group icon.
class DmAvatar extends StatelessWidget {
  const DmAvatar({super.key, required this.room, this.size = 32, this.me});

  final RoomSummary room;
  final double size;

  /// Our user ID: the note to self shows our picture, without a presence dot.
  final String? me;

  @override
  Widget build(BuildContext context) {
    if (isGroupDm(room) && room.avatarUrl == null) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: userColor(room.roomId), shape: BoxShape.circle),
        child: Icon(Icons.group_rounded, color: Colors.white, size: size * 0.6),
      );
    }
    if (isNoteToSelf(room, me)) {
      return Avatar(userId: me!, name: room.name ?? me!, mxc: room.avatarUrl, size: size);
    }
    if (room.dmPartner case final partner? when !isGroupDm(room)) {
      return PresenceAvatar(userId: partner, name: room.name ?? partner, mxc: room.avatarUrl, size: size);
    }
    return Avatar(userId: room.roomId, name: room.name ?? room.roomId, mxc: room.avatarUrl, size: size);
  }
}

/// The second line of a DM row: the newest message, "You: …" for ours and
/// "Name: …" in a group.
String dmPreview(RoomSummary dm, {bool selfNote = false}) {
  final last = dm.lastMessage;
  if (last == null) return isGroupDm(dm) ? '${dm.memberCount} members' : '';
  // Emotes already start with "* Name", and every note to self is ours.
  if (last.body.startsWith('* ') || selfNote) return last.body;
  if (last.own) return 'You: ${last.body}';
  return isGroupDm(dm) ? '${last.senderName}: ${last.body}' : last.body;
}

/// When the newest message came: a time today, then "Yesterday", the
/// weekday for the last week, and a date before that.
String dmTime(BuildContext context, DateTime time, {DateTime? now}) {
  final l10n = MaterialLocalizations.of(context);
  now ??= DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(time.year, time.month, time.day);
  final days = today.difference(day).inDays;
  if (days <= 0) return l10n.formatTimeOfDay(TimeOfDay.fromDateTime(time));
  if (days == 1) return 'Yesterday';
  if (days < 7) return const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][time.weekday - 1];
  return l10n.formatShortMonthDay(time) + (time.year == now.year ? '' : ', ${time.year}');
}

/// A conversation in the DM list: avatar, name, newest message and when.
/// A direct message of another account on this device.
typedef OtherDm = ({AccountInfo account, RoomSummary room});

/// Ours (pinned first, as they come) with [others] put in by when their
/// last message was: one list, newest first below the pinned.
List<Object> mergeDms(List<RoomSummary> ours, List<OtherDm> others) {
  if (others.isEmpty) return ours;
  int when(RoomSummary r) => r.lastMessage?.timestamp.toInt() ?? 0;
  final pinned = ours.where((r) => r.pinned).toList();
  final rest = <(int, Object)>[
    for (final r in ours.where((r) => !r.pinned)) (when(r), r),
    for (final o in others) (when(o.room), o),
  ];
  // Stable, so ours keep their order among themselves.
  mergeSort(rest, compare: (a, b) => b.$1.compareTo(a.$1));
  return [...pinned, for (final (_, e) in rest) e];
}

class DirectMessageRow extends StatelessWidget {
  const DirectMessageRow({
    super.key,
    required this.room,
    required this.selected,
    required this.onTap,
    this.onMenu,
    this.me,
    this.account,
  });

  /// The account it's in, when it isn't the one open.
  final AccountInfo? account;

  final RoomSummary room;
  final String? me;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onMenu;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final unread = isUnread(true, room.unread, room.notify);
    final badge = dmBadgeCount(room);
    // Streaming, what they said stays out of sight.
    final preview = StreamerScope.hides(context, StreamerHides.messages)
        ? ''
        : dmPreview(room, selfNote: isNoteToSelf(room, me));
    final last = room.lastMessage;
    return RowShell(
      selected: selected,
      unread: unread,
      onTap: onTap,
      onMenu: onMenu,
      height: 48,
      builder: (fg, hover) {
        final muted = room.notify == NotifyLevel.mute && !selected && !hover;
        final secondary = selected ? fg.withValues(alpha: 0.8) : c.textFaint;
        return Row(
          children: [
            Opacity(
              opacity: muted ? 0.5 : 1,
              child: switch (account) {
                null => DmAvatar(room: room, me: me),
                final account => Tooltip(
                  message: context.l.onLabel2(account.userId),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      DmAvatar(room: room, me: me),
                      // Top left: bottom right is where presence goes.
                      Positioned(
                        left: -3,
                        top: -3,
                        child: Container(
                          key: const ValueKey('dm-account-badge'),
                          width: 16,
                          height: 16,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: userColor(account.userId),
                            shape: BoxShape.circle,
                            border: Border.all(color: c.sidebar, width: 2),
                          ),
                          child: Text(
                            initials(account.name ?? account.userId.substring(1)),
                            style: const TextStyle(color: Colors.white, fontSize: 6.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              },
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          room.name ?? context.l.conversation,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: muted ? c.textFaint : fg,
                            fontSize: 15,
                            height: 1.25,
                            fontWeight: unread || selected ? FontWeight.w600 : FontWeight.w500,
                          ),
                        ),
                      ),
                      if (last != null)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Text(
                            dmTime(context, DateTime.fromMillisecondsSinceEpoch(last.timestamp.toInt())),
                            style: TextStyle(color: secondary, fontSize: 11.5),
                          ),
                        ),
                    ],
                  ),
                  if (preview.isNotEmpty)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: unread && !selected ? c.textMuted : secondary,
                              fontSize: 13,
                              height: 1.3,
                              fontWeight: unread ? FontWeight.w500 : FontWeight.w400,
                            ),
                          ),
                        ),
                        if (badge > 0)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: MentionBadge(count: badge),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A server icon, rounded like the rail's, for invites and previews.
class ServerIcon extends StatelessWidget {
  const ServerIcon({super.key, required this.id, required this.name, this.mxc, this.size = 32});

  final String id;
  final String name;
  final String? mxc;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ShapeClip(
      shape: context.shapes.icon(size, active: true),
      child: SizedBox.square(
        dimension: size,
        child: MxcImage(
          mxc: mxc,
          size: size,
          placeholder: Container(
            color: c.elevated,
            alignment: Alignment.center,
            child: Text(
              initials(name),
              style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: size * 0.34),
            ),
          ),
        ),
      ),
    );
  }
}

/// The picture for an invite: a server icon, the inviter for a DM, or the room's.
class InviteAvatar extends StatelessWidget {
  const InviteAvatar({super.key, required this.invite, this.size = 32});

  final Invite invite;
  final double size;

  @override
  Widget build(BuildContext context) {
    final name = inviteName(invite);
    // A stranger's picture stays hidden until it's accepted.
    if (invite.request) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: context.colors.elevated, shape: BoxShape.circle),
        child: Icon(Icons.person_outline_rounded, size: size * 0.6, color: context.colors.textMuted),
      );
    }
    if (invite.isServer) return ServerIcon(id: invite.roomId, name: name, mxc: invite.avatarUrl, size: size);
    if (invite.isDirect) {
      return Avatar(
        userId: invite.inviterId ?? invite.roomId,
        name: name,
        mxc: invite.avatarUrl ?? invite.inviterAvatar,
        size: size,
      );
    }
    return Avatar(userId: invite.roomId, name: name, mxc: invite.avatarUrl, size: size);
  }
}

String inviteName(Invite invite) => invite.name ?? invite.inviterName ?? invite.inviterId ?? words.unnamedRoom;

String _inviter(Invite invite) => displayName(invite.inviterId ?? '', invite.inviterName);

/// What an invite is, in a few words.
String inviteSummary(Invite invite) {
  final from = invite.inviterId == null ? null : _inviter(invite);
  if (invite.isDirect) return words.wantsToMessageYou;
  if (invite.isServer) return from == null ? words.serverInvite : words.serverInviteFrom(from);
  return from == null ? words.roomInvite : words.invitedBy(from);
}

/// A pending invite, with accept and decline buttons.
class InviteRow extends StatefulWidget {
  const InviteRow({
    super.key,
    required this.invite,
    required this.selected,
    required this.onTap,
    required this.onAccept,
    required this.onDecline,
  });

  final Invite invite;
  final bool selected;
  final VoidCallback onTap;
  final Future<void> Function() onAccept;
  final Future<void> Function() onDecline;

  @override
  State<InviteRow> createState() => _InviteRowState();
}

class _InviteRowState extends State<InviteRow> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final invite = widget.invite;
    return RowShell(
      selected: widget.selected,
      unread: true,
      onTap: widget.onTap,
      height: 48,
      builder: (fg, hover) => Row(
        children: [
          InviteAvatar(invite: invite),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  inviteName(invite),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: fg, fontSize: 15, height: 1.25, fontWeight: FontWeight.w600),
                ),
                Text(
                  inviteSummary(invite),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: widget.selected ? fg.withValues(alpha: 0.8) : c.textFaint,
                    fontSize: 13,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          if (_busy)
            const Padding(
              padding: EdgeInsets.all(8),
              child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else ...[
            // A request is looked at first, not accepted from the list.
            if (!invite.request) ...[
              _RoundButton(
                tooltip: context.l.accept,
                icon: Icons.check_rounded,
                color: c.online,
                onPressed: () => _run(widget.onAccept),
              ),
              const SizedBox(width: 4),
            ],
            _RoundButton(
              tooltip: invite.request ? context.l.delete2 : context.l.decline,
              icon: Icons.close_rounded,
              color: c.mention,
              onPressed: () => _run(widget.onDecline),
            ),
          ],
        ],
      ),
    );
  }
}

/// Discord's round accept/decline buttons: grey, coloured on hover.
class _RoundButton extends StatefulWidget {
  const _RoundButton({required this.tooltip, required this.icon, required this.color, required this.onPressed});

  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;

  @override
  State<_RoundButton> createState() => _RoundButtonState();
}

class _RoundButtonState extends State<_RoundButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Pressable(
        onTap: widget.onPressed,
        shape: const CircleBorder(),
        child: Tooltip(
          message: widget.tooltip,
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: c.rail, shape: BoxShape.circle),
            child: Icon(widget.icon, size: 18, color: _hover ? widget.color : c.textMuted),
          ),
        ),
      ),
    );
  }
}
