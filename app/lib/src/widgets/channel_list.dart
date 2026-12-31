import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../room_windows.dart';

import '../followed_threads.dart';
import '../errors.dart';
import '../own_groups.dart';
import 'own_groups.dart';
import '../channel_symbols.dart';
import '../media.dart';
import '../server_folders.dart'
    show collapsedCategories, loadCollapsedCategories, loadOpenedForums, openedForums, toggleCategory, toggleForum;
import '../rust/api/types.dart';
import '../theme.dart';
import 'pressable.dart';
import '../themes.dart';
import 'avatar.dart' show parseHexColor;
import 'moved_banner.dart';
import 'notify_menu.dart';
import 'server_setup.dart';
import 'server_rail.dart' show MentionBadge;
import 'voice_widgets.dart';
import '../voice.dart';
import '../l10n.dart';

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
    this.eventsSelected = false,
    this.onEvents,
    this.upcomingEvents = 0,
    this.liveEvent = false,
    this.guideSelected = false,
    this.onGuide,
    this.counts,
    this.onSearch,
    this.notify,
    this.onEmoji,
    this.actions,
    this.flair,
    this.followed,
    this.shownThread,
    this.onOpenThread,
    this.onJoinNewVersion,
    this.ownGroups,
  });

  final Server server;

  /// Groups of our own for channels, on servers we can't arrange.
  final OwnGroups? ownGroups;

  /// The server was upgraded: joins its new version and opens it.
  final Future<void> Function()? onJoinNewVersion;

  /// The threads we follow, listed under their channels.
  final FollowedThreads? followed;

  /// The thread open beside its channel, whose row is highlighted.
  final ValueListenable<ShownThread?>? shownThread;

  /// Opens a followed thread: its channel, its root and title.
  final void Function(Channel channel, String rootId, String title)? onOpenThread;

  /// Our own colour, which meets the server's at the bottom of the list.
  final Color? flair;
  final String? selected;
  final ValueChanged<Channel> onSelect;
  final bool activitySelected;
  final VoidCallback onActivity;
  final bool mentionsSelected;

  /// The server's events: the row, how many are coming, whether one's on.
  final bool eventsSelected;
  final VoidCallback? onEvents;
  final int upcomingEvents;
  final bool liveEvent;

  /// Under the server's name: who's online and how many are in it.
  final Widget? counts;

  /// Opens the server's guide; no row without it, or when it has none.
  final VoidCallback? onGuide;
  final bool guideSelected;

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
  Set<String> get _collapsed => collapsedCategories.value;

  @override
  void initState() {
    super.initState();
    collapsedCategories.addListener(_collapsedChanged);
    widget.ownGroups?.addListener(_collapsedChanged);
    loadCollapsedCategories();
    loadOpenedForums();
  }

  void _collapsedChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(ChannelList old) {
    super.didUpdateWidget(old);
    if (old.ownGroups != widget.ownGroups) {
      old.ownGroups?.removeListener(_collapsedChanged);
      widget.ownGroups?.addListener(_collapsedChanged);
    }
  }

  @override
  void dispose() {
    widget.ownGroups?.removeListener(_collapsedChanged);
    collapsedCategories.removeListener(_collapsedChanged);
    super.dispose();
  }

  /// The layout after drags still on their way to the server.
  Server? _moved;
  int _moving = 0;

  Server get _server {
    final base = switch (_moved) {
      final moved? when moved.spaceId == widget.server.spaceId => moved,
      _ => widget.server,
    };
    final groups = _ownGroupsHere(base);
    if (groups == null) return base;
    // Laid over once for each change, not for each row.
    final cached = _grouped;
    if (cached != null && identical(cached.base, base) && identical(cached.groups, groups)) return cached.server;
    final server = withOwnGroups(base, groups);
    _grouped = (base: base, groups: groups, server: server);
    return server;
  }

  ({Server base, List<OwnGroup> groups, Server server})? _grouped;

  /// Our groups on [server], where its categories aren't ours to arrange.
  List<OwnGroup>? _ownGroupsHere(Server server) =>
      server.canManage ? null : widget.ownGroups?.value[server.spaceId] ?? const [];

  /// Dragging is for mice; on touch, a long press opens the menu instead.
  bool get _canDrag => widget.actions?.arrange != null && (_desktop || _arranging);

  bool get _desktop => switch (Theme.of(context).platform) {
    TargetPlatform.linux || TargetPlatform.macOS || TargetPlatform.windows => true,
    _ => false,
  };

  /// On a phone, where long press opens menus: channels and categories are
  /// dragged in an arrange mode of their own, from the server menu.
  bool _arranging = false;

  Future<void> _renameOwnGroup(Category cat) async {
    final name = await askOwnGroupName(context, current: cat.name ?? '');
    if (name == null || name.isEmpty || !mounted) return;
    await _run(() => widget.ownGroups!.rename(_server.spaceId, ownGroupId(cat.spaceId)!, name));
  }

  /// [change] to our groups, saying so when it can't be kept.
  Future<void> _run(Future<void> Function() change) async {
    try {
      await change();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l.channelGroupFailed(errorText(e)))));
      }
    }
  }

  Future<void> _drop(String item, {String? into, String? before}) async {
    final s = _server;
    if (before == item) return;
    final moved = rearrange(s, item, into: into, before: before);
    if (_layout(moved) == _layout(s)) return;
    setState(() {
      _moved = moved;
      _moving++;
    });
    try {
      await widget.actions!.arrange!(widget.server, item, into: into, before: before);
    } finally {
      if (mounted) {
        setState(() {
          if (--_moving == 0) _moved = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // A server's accent colour tints its channel list, Armada-style, in
    // a shade that suits our theme, and washes into our own colour.
    final raw = parseHexColor(widget.server.accentColor);
    if (raw == null) return _list(context);
    final c = context.colors;
    final accent = serverColor(raw, c);
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        extensions: [c.withAccent(accent), context.shapes],
        colorScheme: theme.colorScheme.copyWith(primary: accent),
      ),
      child: CustomPaint(
        painter: FlairWash(accent, widget.flair ?? c.accent),
        child: Builder(builder: _list),
      ),
    );
  }

  Widget _list(BuildContext context) {
    final c = context.colors;
    final s = _server;
    final drag = _canDrag;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ServerHeader(
          server: s,
          subtitle: widget.counts,
          onActivity: widget.onActivity,
          notify: widget.notify,
          onEmoji: widget.onEmoji,
          actions: widget.actions,
          onArrange: !_desktop && widget.actions?.arrange != null && s.canManage && !_arranging
              ? () => setState(() => _arranging = true)
              : null,
        ),
        if (_arranging)
          Container(
            color: c.elevated,
            padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
            child: Row(
              children: [
                Icon(Icons.drag_indicator_rounded, size: 18, color: c.textMuted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.l.pressAndDragChannelsAndCategories,
                    style: TextStyle(color: c.textMuted, fontSize: 13),
                  ),
                ),
                TextButton(onPressed: () => setState(() => _arranging = false), child: Text(context.l.done)),
              ],
            ),
          ),
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(
              8,
              8,
              8,
              88 + (VoiceScope.maybeOf(context)?.state == null ? 0 : voicePanelSpace),
            ),
            children: [
              if ((s.movedTo, widget.onJoinNewVersion) case (_?, final join?))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: MovedBanner(what: 'server', joined: false, go: join),
                ),
              if (s.bannerUrl case final banner?) ServerBanner(mxc: banner),
              if (widget.actions?.joinRequests case final review? when s.canInvite && s.joinRequests > 0)
                JoinRequestsBanner(count: s.joinRequests, onReview: () => review(s)),
              if (widget.onGuide case final onGuide? when s.hasGuide)
                ShortcutRow(
                  icon: Icons.signpost_outlined,
                  label: context.l.serverGuide2,
                  selected: widget.guideSelected,
                  onTap: onGuide,
                ),
              ShortcutRow(
                icon: Icons.notifications_none_rounded,
                label: context.l.activity,
                selected: widget.activitySelected,
                onTap: widget.onActivity,
              ),
              if (widget.onEvents case final onEvents?)
                ShortcutRow(
                  icon: Icons.event_rounded,
                  label: context.l.events,
                  selected: widget.eventsSelected,
                  onTap: onEvents,
                  note: widget.liveEvent
                      ? context.l.live2
                      : (widget.upcomingEvents > 0 ? '${widget.upcomingEvents}' : null),
                  noteColor: widget.liveEvent ? c.online : null,
                ),
              if (widget.onMentions case final onMentions?)
                ShortcutRow(
                  icon: Icons.alternate_email_rounded,
                  label: context.l.mentions,
                  selected: widget.mentionsSelected,
                  onTap: onMentions,
                  badge: s.unread.highlights.toInt(),
                ),
              if (widget.onSearch case final onSearch?)
                ShortcutRow(icon: Icons.search_rounded, label: context.l.search, selected: false, onTap: onSearch),
              _DropZone(
                // Dropping under the divider puts a channel at the top, out of any category.
                accepts: (item) => drag && !item.category && s.canManage,
                below: true,
                onDrop: (item, _) => _drop(item.id, before: s.channels.firstOrNull?.roomId),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: Divider(height: 1, color: c.border),
                ),
              ),
              for (final ch in s.channels) _row(ch, null, drag),
              for (final (i, cat) in s.categories.indexed) ...[
                _draggable(
                  drag && s.canManage,
                  _Dragged(cat.spaceId, category: true),
                  _DragLabel(icon: Icons.folder_outlined, label: cat.name ?? context.l.unnamed),
                  _DropZone(
                    accepts: (item) => drag && (item.category ? s.canManage : cat.canManage),
                    // A channel goes to the top of the category; a category before or after it.
                    below: null,
                    belowFor: (item) => item.category ? null : true,
                    onDrop: (item, above) => item.category
                        ? _drop(item.id, before: above ? cat.spaceId : s.categories.elementAtOrNull(i + 1)?.spaceId)
                        : _drop(item.id, into: cat.spaceId, before: cat.channels.firstOrNull?.roomId),
                    child: _CategoryHeader(
                      name: cat.name ?? context.l.unnamed,
                      private: cat.private,
                      collapsed: _collapsed.contains(cat.spaceId),
                      onTap: () => toggleCategory(cat.spaceId),
                      onAdd: switch (widget.actions) {
                        final actions? when cat.canManage => () => actions.createChannel(s, cat),
                        _ => null,
                      },
                      onMenu: switch (widget.actions) {
                        _ when ownGroupId(cat.spaceId) != null && widget.ownGroups != null =>
                          (position) => showContextMenu(context, position, [
                            menuItem(
                              context,
                              context.l.channelGroupRename,
                              Icons.edit_rounded,
                              () => _renameOwnGroup(cat),
                            ),
                            menuItem(
                              context,
                              context.l.channelGroupUngroup,
                              Icons.folder_off_outlined,
                              () => _run(() => widget.ownGroups!.ungroup(s.spaceId, ownGroupId(cat.spaceId)!)),
                              danger: true,
                            ),
                          ]),
                        final actions? when cat.canManage && s.canManage => (position) => showContextMenu(
                          context,
                          position,
                          [
                            menuItem(
                              context,
                              context.l.editCategory,
                              Icons.settings_rounded,
                              () => actions.editCategory(s, cat),
                            ),
                            menuItem(
                              context,
                              context.l.createChannel,
                              Icons.add_rounded,
                              () => actions.createChannel(s, cat),
                            ),
                            if (cat.private && actions.addMembers != null)
                              menuItem(
                                context,
                                context.l.addMembers,
                                Icons.person_add_alt_1_rounded,
                                () => actions.addMembers!(s, cat.spaceId, cat.name ?? 'the category'),
                              ),
                            menuItem(
                              context,
                              context.l.deleteCategory,
                              Icons.delete_outline_rounded,
                              () => actions.deleteCategory(s, cat),
                              danger: true,
                            ),
                          ],
                        ),
                        _ => null,
                      },
                    ),
                  ),
                ),
                // Like Discord, a collapsed category still shows the selected and unread channels.
                for (final ch in cat.channels)
                  if (!_collapsed.contains(cat.spaceId) || ch.roomId == widget.selected || _isUnread(ch))
                    _row(ch, cat, drag),
              ],
              if (s.channels.isEmpty && s.categories.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(context.l.noChannelsYet, style: TextStyle(color: c.textFaint)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  bool _isUnread(Channel ch) => isUnread(ch.joined, ch.unread, ch.notify);

  /// [child], picked up as [item] when [enabled].
  Widget _draggable(bool enabled, _Dragged item, Widget feedback, Widget child) {
    if (!enabled) return child;
    if (_arranging) {
      // A short press picks it up; a swipe still scrolls the list.
      return LongPressDraggable<_Dragged>(
        data: item,
        delay: const Duration(milliseconds: 150),
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: Transform.translate(offset: const Offset(-16, -40), child: feedback),
        childWhenDragging: Opacity(opacity: 0.4, child: child),
        child: Row(
          children: [
            Expanded(child: child),
            Icon(Icons.drag_handle_rounded, size: 20, color: context.colors.textFaint),
          ],
        ),
      );
    }
    return Draggable<_Dragged>(
      data: item,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: Transform.translate(offset: const Offset(-16, -17), child: feedback),
      childWhenDragging: Opacity(opacity: 0.4, child: child),
      child: child,
    );
  }

  /// A channel's row; [category] is the one it's in, if any.
  Widget _row(Channel ch, Category? category, bool drag) {
    final notify = widget.notify;
    final voice = VoiceScope.maybeOf(context);
    final s = _server;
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
          onMarkUnread: notify.markUnread == null ? null : () => notify.markUnread!(ch.roomId),
          onLevel: (level) => notify.setLevel(ch.roomId, level),
          onLinkPreviews: notify.linkPreviews == null || ch.kind == ChannelKind.voice
              ? null
              : () => notify.linkPreviews!(ch.roomId, '#${ch.name ?? ch.roomId}'),
          onBackground: notify.background == null || ch.kind == ChannelKind.voice
              ? null
              : () => notify.background!(ch.roomId, '#${ch.name ?? ch.roomId}'),
          cadence: notify.ownCadence(ch.roomId),
          inherited: context.l.asTheServer,
          onCadence: notify.setCadence == null ? null : (c) => notify.setCadence!(ch.roomId, false, c),
          vipId: ch.roomId,
          readAloudId: ch.roomId,
          readAloudName: ch.name == null ? null : '#${ch.name}',
        ),
      if ((notify?.inDms?.call(ch.roomId), notify?.showInDms) case (final shown?, final show?) when ch.joined)
        menuItem(
          context,
          shown ? context.l.hideFromDirectMessages : context.l.showInDirectMessages,
          shown ? Icons.visibility_off_outlined : Icons.forum_outlined,
          () => show(ch.roomId, !shown),
        ),
      if (ch.joined && RoomWindows.instance.canOpenFromMenu) ...[
        if (notify != null) menuDivider(context),
        menuItem(
          context,
          context.l.openInNewWindow,
          Icons.open_in_new_rounded,
          () => RoomWindows.instance.opener!(ch.roomId),
        ),
      ],
      if (ch.joined && !ch.private && s.canInvite && actions?.inviteToChannel != null) ...[
        if (notify != null) menuDivider(context),
        menuItem(
          context,
          context.l.invitePeople,
          Icons.person_add_alt_1_rounded,
          () => actions!.inviteToChannel!(s, ch),
        ),
      ],
      if (ch.kind == ChannelKind.voice && voice != null && voice.roomId == ch.roomId) ...[
        if (notify != null) menuDivider(context),
        menuItem(
          context,
          context.l.setAChannelStatus,
          Icons.edit_note_rounded,
          () => editVoiceStatus(context, voice, ch.roomId),
        ),
      ],
      if (ch.joined &&
          ch.kind == ChannelKind.voice &&
          actions?.streamFromObs != null &&
          (actions?.canGoLive?.call() ?? false)) ...[
        if (notify != null) menuDivider(context),
        menuItem(context, context.l.streamFromObs, Icons.cast_rounded, () => actions!.streamFromObs!(s, ch)),
      ],
      if (ch.joined &&
          ch.kind == ChannelKind.voice &&
          actions?.callLink != null &&
          (actions?.canMakeCallLinks?.call() ?? false)) ...[
        if (notify != null) menuDivider(context),
        menuItem(context, context.l.getACallLink, Icons.add_link_rounded, () => actions!.callLink!(s, ch)),
      ],
      if (widget.ownGroups case final groups? when !s.canManage) ...[
        if (notify != null) menuDivider(context),
        menuItem(
          context,
          context.l.channelGroupPut,
          Icons.create_new_folder_outlined,
          () => pickOwnGroup(context, groups, s.spaceId, ch.roomId),
        ),
      ],
      if (ch.joined && actions?.leaveChannel != null) ...[
        if (notify != null) menuDivider(context),
        menuItem(
          context,
          context.l.leaveChannel,
          Icons.logout_rounded,
          () => actions!.leaveChannel!(s, ch),
          danger: true,
        ),
      ],
      if (deletable) ...[
        if (notify != null && ch.joined) menuDivider(context),
        if (ch.joined)
          menuItem(context, context.l.editChannel, Icons.settings_rounded, () => actions.editChannel(s, category, ch)),
        if (ch.joined && ch.kind == ChannelKind.text && actions.turnIntoForum != null)
          menuItem(context, context.l.turnIntoForum, Icons.forum_outlined, () => actions.turnIntoForum!(s, ch)),
        if (ch.joined && ch.private && actions.addMembers != null)
          menuItem(
            context,
            context.l.addMembers,
            Icons.person_add_alt_1_rounded,
            () => actions.addMembers!(
              s,
              ch.roomId,
              ch.kind != ChannelKind.voice ? '#${ch.name}' : ch.name ?? 'the channel',
            ),
          ),
        menuItem(
          context,
          context.l.deleteChannel,
          Icons.delete_outline_rounded,
          () => actions.deleteChannel(s, category, ch),
          danger: true,
        ),
      ],
    ];
    final siblings = category?.channels ?? s.channels;
    final manageable = category?.canManage ?? s.canManage;
    ChannelRow rowWith({Widget? trailing}) => ChannelRow(
      trailing: trailing,
      channel: ch,
      selected: ch.roomId == widget.selected,
      unread: _isUnread(ch),
      // While arranging, a press picks it up instead.
      onTap: _arranging ? () {} : () => widget.onSelect(ch),
      onMenu: items.isEmpty || _arranging ? null : (position) => showContextMenu(context, position, items),
      onSettings: deletable && ch.joined && !_arranging ? () => actions.editChannel(s, category, ch) : null,
    );
    final row = rowWith();
    final followed = widget.followed;
    final shown = switch (ch.kind) {
      ChannelKind.voice => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row,
          VoiceChannelMembers(roomId: ch.roomId),
        ],
      ),
      _ when followed != null && ch.joined && !_arranging => ListenableBuilder(
        listenable: Listenable.merge([followed, widget.shownThread, openedForums]),
        builder: (context, _) {
          final all = followed.of(ch.roomId);
          if (all.isEmpty) return row;
          final shown = widget.shownThread?.value;
          bool active(FollowedThread t) =>
              widget.selected == ch.roomId && shown?.roomId == ch.roomId && shown?.rootId == t.rootId;
          // A forum's posts are folded away until opened from its row, but
          // for the one open beside it, as a folded category keeps the
          // selected channel.
          final forum = ch.kind == ChannelKind.forum;
          final open = !forum || openedForums.value.contains(ch.roomId);
          final threads = open
              ? all
              : [
                  for (final t in all)
                    if (active(t)) t,
                ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (forum)
                rowWith(
                  trailing: _ForumFold(roomId: ch.roomId, count: all.length, open: open),
                )
              else
                row,
              for (final (i, t) in threads.indexed)
                FollowedThreadRow(
                  thread: t,
                  last: i == threads.length - 1,
                  // Not once the channel's gone, which leaves its thread said.
                  active: active(t),
                  onTap: () => widget.onOpenThread?.call(ch, t.rootId, t.title),
                ),
            ],
          );
        },
      ),
      _ => row,
    };
    return _draggable(
      drag && manageable,
      _Dragged(ch.roomId),
      _DragLabel(icon: channelGlyph(ch.kind, ch.symbol), label: ch.name ?? context.l.unknownChannel),
      _DropZone(
        accepts: (item) => drag && !item.category && manageable,
        onDrop: (item, above) {
          final at = siblings.indexWhere((c) => c.roomId == ch.roomId);
          final before = above ? ch.roomId : siblings.elementAtOrNull(at + 1)?.roomId;
          _drop(item.id, into: category?.spaceId, before: before);
        },
        child: shown,
      ),
    );
  }
}

/// The order of everything in [s], to tell whether a drag changed it.
String _layout(Server s) => [
  ...s.channels.map((c) => c.roomId),
  for (final cat in s.categories) ...[cat.spaceId, '{', ...cat.channels.map((c) => c.roomId), '}'],
].join(' ');

/// [s] with [item] dragged somewhere: a category among the categories, or
/// a channel into the category [into] (loose when null); just before
/// [before], or last.
Server rearrange(Server s, String item, {String? into, String? before}) {
  List<T> place<T>(List<T> list, T moving, String Function(T) id) {
    final rest = [
      for (final x in list)
        if (id(x) != item) x,
    ];
    final at = before == null ? -1 : rest.indexWhere((x) => id(x) == before);
    return rest..insert(at < 0 ? rest.length : at, moving);
  }

  List<Channel> without(List<Channel> channels) => [
    for (final c in channels)
      if (c.roomId != item) c,
  ];
  Server copy({required List<Channel> channels, required List<Category> categories}) => Server(
    spaceId: s.spaceId,
    name: s.name,
    avatarUrl: s.avatarUrl,
    channels: channels,
    categories: categories,
    unread: s.unread,
    muted: s.muted,
    canManage: s.canManage,
    canInvite: s.canInvite,
    shareable: s.shareable,
    joinRequests: s.joinRequests,
    bannerUrl: s.bannerUrl,
    accentColor: s.accentColor,
    welcomeChannel: s.welcomeChannel,
    tagline: s.tagline,
    hasGuide: s.hasGuide,
  );

  if (s.categories.where((c) => c.spaceId == item).firstOrNull case final category?) {
    return copy(channels: s.channels, categories: place(s.categories, category, (c) => c.spaceId));
  }
  final all = s.channels.followedBy(s.categories.expand((c) => c.channels));
  final channel = all.where((c) => c.roomId == item).firstOrNull;
  if (channel == null) return s;
  String id(Channel c) => c.roomId;
  return copy(
    channels: into == null ? place(s.channels, channel, id) : without(s.channels),
    categories: [
      for (final cat in s.categories)
        Category(
          spaceId: cat.spaceId,
          name: cat.name,
          channels: cat.spaceId == into ? place(cat.channels, channel, id) : without(cat.channels),
          unread: cat.unread,
          canManage: cat.canManage,
          private: cat.private,
        ),
    ],
  );
}

/// What's being dragged in the channel list.
class _Dragged {
  const _Dragged(this.id, {this.category = false});

  final String id;
  final bool category;
}

/// What follows the pointer while dragging.
class _DragLabel extends StatelessWidget {
  const _DragLabel({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      type: MaterialType.transparency,
      child: Container(
        width: 220,
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: ShapeDecoration(
          color: c.panel,
          shape: context.shapes.control().copyWith(side: BorderSide(color: c.border)),
          shadows: const [BoxShadow(color: Color(0x40000000), blurRadius: 16, offset: Offset(0, 4))],
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: c.textFaint),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.text, fontSize: 15, fontWeight: FontWeight.w500),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Where a drag can land: a line above or below [child] shows which side
/// it goes, from the pointer's half unless [below] (or [belowFor]) fixes it.
class _DropZone extends StatefulWidget {
  const _DropZone({required this.accepts, required this.onDrop, required this.child, this.below, this.belowFor});

  final bool Function(_Dragged item) accepts;

  /// Dropped, above the middle or not.
  final void Function(_Dragged item, bool above) onDrop;
  final bool? below;
  final bool? Function(_Dragged item)? belowFor;
  final Widget child;

  @override
  State<_DropZone> createState() => _DropZoneState();
}

class _DropZoneState extends State<_DropZone> {
  bool? _above;

  bool _side(_Dragged item, Offset pointer) {
    final fixed = widget.belowFor?.call(item) ?? widget.below;
    if (fixed != null) return !fixed;
    final box = context.findRenderObject()! as RenderBox;
    return box.globalToLocal(pointer).dy < box.size.height / 2;
  }

  @override
  Widget build(BuildContext context) => DragTarget<_Dragged>(
    onWillAcceptWithDetails: (d) => widget.accepts(d.data),
    onMove: (d) {
      if (!widget.accepts(d.data)) return;
      final above = _side(d.data, d.offset);
      if (above != _above) setState(() => _above = above);
    },
    onLeave: (_) => setState(() => _above = null),
    onAcceptWithDetails: (d) {
      final above = _side(d.data, d.offset);
      setState(() => _above = null);
      widget.onDrop(d.data, above);
    },
    builder: (context, candidates, _) => Stack(
      clipBehavior: Clip.none,
      children: [
        widget.child,
        if (_above case final above? when candidates.isNotEmpty)
          Positioned(
            left: 0,
            right: 0,
            top: above ? -1 : null,
            bottom: above ? null : -1,
            height: 2,
            child: IgnorePointer(child: ColoredBox(color: context.colors.accent)),
          ),
      ],
    ),
  );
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
        child: HoverPlay(
          child: MxcImage(
            mxc: mxc,
            size: 480,
            placeholder: ColoredBox(color: context.colors.elevated),
          ),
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
  const SidebarHeader({super.key, required this.title, this.subtitle, this.menu, this.badge = 0});

  final String title;

  /// A small line under the title.
  final Widget? subtitle;
  final List<Widget>? menu;

  /// Something in the menu waiting for us, such as requests to join.
  final int badge;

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
          height: MediaQuery.textScalerOf(context).scale(48),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 15),
                    ),
                    if (subtitle case final subtitle?)
                      FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: subtitle),
                  ],
                ),
              ),
              if (badge > 0) ...[MentionBadge(count: badge), const SizedBox(width: 6)],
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
    this.onArrange,
    this.subtitle,
  });

  final Server server;
  final VoidCallback onActivity;

  /// Under the name: who's online and how many are in it.
  final Widget? subtitle;
  final ServerActions? actions;

  /// Starts arranging channels by dragging, on a phone.
  final VoidCallback? onArrange;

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
      subtitle: subtitle,
      badge: actions?.joinRequests != null && server.canInvite ? server.joinRequests : 0,
      menu: [
        if (actions != null && server.canInvite)
          MenuItemButton(
            onPressed: () => actions.invite(server),
            trailingIcon: Icon(Icons.person_add_alt_1_rounded, size: 18, color: c.accent),
            style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
            child: Text(
              context.l.invitePeople,
              style: TextStyle(color: c.accent, fontWeight: FontWeight.w600),
            ),
          ),
        if (actions?.share case final share? when server.shareable)
          item(
            sharesLinks(context) ? Icons.share_rounded : Icons.link_rounded,
            sharesLinks(context) ? context.l.shareServer : context.l.copyServerLink,
            () => share(server),
          ),
        if (actions?.joinRequests case final requests? when server.canInvite && server.joinRequests > 0)
          MenuItemButton(
            onPressed: () => requests(server),
            trailingIcon: MentionBadge(count: server.joinRequests),
            style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
            child: Text(
              context.l.requestsToJoin,
              style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
            ),
          ),
        if (actions != null && server.canManage) ...[
          item(Icons.add_circle_outline_rounded, context.l.createChannel, () => actions.createChannel(server, null)),
          item(Icons.create_new_folder_outlined, context.l.createCategory, () => actions.createCategory(server)),
          if (onArrange case final onArrange?) item(Icons.swap_vert_rounded, context.l.arrangeChannels, onArrange),
          if (actions.editGuide case final editGuide?)
            item(Icons.signpost_outlined, context.l.serverGuide, () => editGuide(server)),
          item(Icons.settings_rounded, context.l.serverSettings, () => actions.settings(server)),
        ],
        if (actions != null && (server.canInvite || server.canManage)) menuDivider(context),
        item(Icons.notifications_none_rounded, context.l.serverActivity, onActivity),
        if (actions?.serverProfile case final edit?)
          item(Icons.badge_outlined, context.l.serverProfile, () => edit(server)),
        if (actions?.privacy case final privacy?) item(Icons.shield_outlined, 'Privacy', () => privacy(server)),
        if (onEmoji case final onEmoji?) item(Icons.emoji_emotions_outlined, context.l.emojiAndStickers, onEmoji),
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
            cadence: notify.ownCadence(server.spaceId, server: true),
            onCadence: notify.setCadence == null ? null : (c) => notify.setCadence!(server.spaceId, true, c),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Divider(height: 1, color: c.border),
          ),
        ],
        item(Icons.copy_rounded, context.l.copyServerId, () => Clipboard.setData(ClipboardData(text: server.spaceId))),
        if (actions != null) ...[
          menuDivider(context),
          menuItem(context, context.l.leaveServer, Icons.logout_rounded, () => actions.leave(server), danger: true),
        ],
      ],
    );
  }
}

/// People asking to join, said where whoever can let them in will see it:
/// at the top of the server's channels, with a way to answer them.
class JoinRequestsBanner extends StatelessWidget {
  const JoinRequestsBanner({super.key, required this.count, required this.onReview});

  final int count;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      key: const ValueKey('join-requests-banner'),
      margin: const EdgeInsets.fromLTRB(0, 4, 0, 6),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: ShapeDecoration(
        color: Color.alphaBlend(c.accent.withValues(alpha: 0.16), c.sidebar),
        shape: context.shapes.surface(8).copyWith(side: BorderSide(color: c.accent)),
      ),
      child: Row(
        children: [
          Icon(Icons.person_add_alt_1_rounded, size: 20, color: c.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              context.l.peopleAskingToJoin(count),
              style: TextStyle(color: c.text, fontWeight: FontWeight.w600, fontSize: 14),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 12),
            ),
            onPressed: onReview,
            child: Text(context.l.review),
          ),
        ],
      ),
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
    this.note,
    this.noteColor,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// A mention count on the right, when there is one.
  final int badge;

  /// A quiet word on the right instead, such as how many events are coming.
  final String? note;
  final Color? noteColor;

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
        if (badge == 0 && note != null) ...[
          const Spacer(),
          Text(
            note!,
            style: TextStyle(
              color: noteColor ?? (selected ? color : context.colors.textFaint),
              fontSize: 12,
              fontWeight: noteColor == null ? FontWeight.w500 : FontWeight.w700,
            ),
          ),
        ],
      ],
    ),
  );
}

class _CategoryHeader extends StatefulWidget {
  const _CategoryHeader({
    required this.name,
    required this.collapsed,
    required this.onTap,
    this.private = false,
    this.onAdd,
    this.onMenu,
  });

  final String name;

  /// Only people added to it see it: a lock before the name.
  final bool private;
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
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Pressable(
        onTap: widget.onTap,
        onMenu: widget.onMenu,
        child: Padding(
          padding: EdgeInsets.fromLTRB(4, 18, widget.onAdd == null ? 8 : 0, 4),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    if (widget.private) ...[Icon(Icons.lock_rounded, size: 11, color: color), const SizedBox(width: 3)],
                    Flexible(
                      child: Text(
                        widget.name,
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
                  message: context.l.createChannel,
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
    this.active = false,
    this.onMenu,
    this.height = 34,
  });

  final bool selected;

  /// Open alongside what's selected: greyed, as hovering, not in the accent.
  final bool active;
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
    final foreground = widget.selected ? c.onAccent : (widget.unread || widget.active || _hover ? c.text : c.textMuted);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Pressable(
          onTap: widget.onTap,
          onMenu: widget.onMenu,
          selected: widget.selected,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                // At least its height, taller with larger text.
                constraints: BoxConstraints(minHeight: widget.height),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: ShapeDecoration(
                  color: widget.selected
                      ? c.accent
                      : widget.active
                      ? c.selected
                      : (_hover ? c.hover : Colors.transparent),
                  shape: context.shapes.control(),
                  shadows: widget.selected
                      ? [BoxShadow(color: c.accent.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 2))]
                      : null,
                ),
                child: Playing(play: _hover, child: widget.builder(foreground, _hover)),
              ),
              // Discord's white notch at the sidebar edge for unread channels.
              if (widget.unread && !widget.selected)
                Positioned(
                  left: -8,
                  top: 0,
                  bottom: 0,
                  child: Center(
                    child: Container(
                      width: 4,
                      height: 8,
                      decoration: BoxDecoration(
                        color: c.text,
                        borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
                      ),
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
    this.trailing,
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

  /// Shown at the row's end, before its gear.
  final Widget? trailing;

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
                switch (ch.avatarUrl) {
                  // A channel with its own icon shows it, small and rounded,
                  // in the glyph's square whatever its shape, so names line up.
                  final mxc? => SizedBox.square(
                    dimension: 20,
                    child: ShapeClip(
                      shape: context.shapes.icon(20, active: true),
                      child: MxcImage(
                        mxc: mxc,
                        size: 20,
                        placeholder: ChannelIcon(
                          kind: ch.kind,
                          symbol: ch.symbol,
                          private: ch.private,
                          color: c.textFaint,
                        ),
                      ),
                    ),
                  ),
                  null => ChannelIcon(
                    kind: ch.kind,
                    symbol: ch.symbol,
                    private: ch.private,
                    color: selected ? fg : c.textFaint,
                  ),
                },
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                ch.name ?? context.l.unknownChannel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: color,
                  fontSize: 15,
                  fontWeight: unread || selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
            if (ch.nsfw)
              Tooltip(
                message: context.l.ageRestricted,
                child: Container(
                  key: ValueKey('nsfw-${ch.roomId}'),
                  margin: const EdgeInsets.only(left: 4, right: 2),
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(
                    border: Border.all(color: c.textFaint),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '18+',
                    style: TextStyle(color: c.textFaint, fontSize: 10, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            if (ch.expires case final ends?)
              Tooltip(
                message: context.l.temporaryChannelEnds(
                  formatEnd(context, DateTime.fromMillisecondsSinceEpoch(ends.toInt())),
                ),
                child: Padding(
                  key: ValueKey('temporary-${ch.roomId}'),
                  padding: const EdgeInsets.only(left: 4, right: 2),
                  child: Icon(Icons.timer_outlined, size: 14, color: c.textFaint),
                ),
              ),
            if (!ch.joined && hover)
              Text(
                context.l.join,
                style: TextStyle(color: selected ? fg : c.accent, fontWeight: FontWeight.w700, fontSize: 12),
              ),
            if (ch.joined && ch.notify == NotifyLevel.mute && hover)
              Icon(Icons.notifications_off_outlined, size: 16, color: c.textFaint),
            ?trailing,
            if (onSettings case final onSettings? when hover || selected)
              Tooltip(
                message: context.l.editChannel,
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

/// A channel's icon: # or a speaker, or the symbol it was given, with a
/// lock when it's private.
class ChannelIcon extends StatelessWidget {
  const ChannelIcon({
    super.key,
    required this.kind,
    required this.color,
    this.symbol,
    this.private = false,
    this.size = 20,
  });

  final ChannelKind kind;

  /// Its symbol's name (see [channelSymbols]).
  final String? symbol;
  final Color color;
  final bool private;
  final double size;

  @override
  Widget build(BuildContext context) {
    final glyph = channelGlyph(kind, symbol);
    if (!private) return Icon(glyph, size: size, color: color);
    // Discord's private channel: a smaller # with a lock at its top right.
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            bottom: 0,
            child: Icon(glyph, size: size * 0.8, color: color),
          ),
          Positioned(
            right: -size * 0.1,
            top: -size * 0.1,
            child: Icon(Icons.lock_rounded, size: size * 0.5, color: color),
          ),
        ],
      ),
    );
  }
}

/// Opens or folds a forum's followed posts under it: how many, and an arrow.
class _ForumFold extends StatelessWidget {
  const _ForumFold({required this.roomId, required this.count, required this.open});

  final String roomId;
  final int count;
  final bool open;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: open ? context.l.hideFollowedPosts : context.l.showFollowedPosts(count),
      child: InkWell(
        key: ValueKey('forum-fold-$roomId'),
        onTap: () => toggleForum(roomId),
        customBorder: context.shapes.control(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!open)
                Text(
                  '$count',
                  style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              AnimatedRotation(
                turns: open ? 0 : -0.25,
                duration: const Duration(milliseconds: 150),
                child: Icon(Icons.expand_more_rounded, size: 16, color: c.textMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A thread we follow, under its channel, as Discord's: a line branching
/// from the channel, its name bold while it has replies we haven't read,
/// and a mention count. Highlighted while it's open beside the channel.
class FollowedThreadRow extends StatelessWidget {
  const FollowedThreadRow({
    super.key,
    required this.thread,
    required this.last,
    required this.onTap,
    this.active = false,
  });

  final FollowedThread thread;

  /// The channel's last, where its line ends.
  final bool last;

  /// Open beside the channel.
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final news = thread.news;
    return Row(
      children: [
        SizedBox(
          width: 28,
          height: 32,
          child: CustomPaint(
            painter: _Branch(color: c.textFaint.withValues(alpha: 0.6), last: last),
          ),
        ),
        Expanded(
          child: RowShell(
            selected: false,
            active: active,
            height: 30,
            onTap: onTap,
            builder: (fg, hover) => Row(
              children: [
                Expanded(
                  child: Text(
                    thread.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: news.unread || active || hover ? c.text : c.textMuted,
                      fontSize: 14,
                      fontWeight: news.unread ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
                if (news.mentions > 0) MentionBadge(count: news.mentions),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The line from a channel to one of its threads: down from above, curving
/// into the thread, and on down to the next unless it's the last.
class _Branch extends CustomPainter {
  const _Branch({required this.color, required this.last});

  final Color color;
  final bool last;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    // Under the channel's icon.
    const x = 18.0;
    final mid = size.height / 2;
    const r = 8.0;
    final path = Path()
      ..moveTo(x, 0)
      ..lineTo(x, mid - r)
      ..quadraticBezierTo(x, mid, x + r, mid)
      ..lineTo(size.width, mid);
    if (!last) {
      path
        ..moveTo(x, mid - r)
        ..lineTo(x, size.height);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_Branch old) => old.color != color || old.last != last;
}
