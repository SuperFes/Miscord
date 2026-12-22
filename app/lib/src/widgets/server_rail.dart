import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../media.dart';
import '../rust/api/types.dart';
import '../server_folders.dart';
import '../theme.dart';
import '../voice.dart';
import 'pressable.dart';
import 'avatar.dart' show userColor;
import 'dm_actions.dart';
import 'folder_settings.dart';
import 'home_list.dart' show dmBadgeCount;
import 'notify_menu.dart' show showContextMenu;
import 'server_setup.dart' show ServerActions, sharesLinks;
import '../errors.dart';
import '../l10n.dart';

/// Most unread DMs shown under Home before the servers.
const _maxRailDms = 5;

/// The far-left column: home, pinned and unread DMs, one icon per server,
/// and "add a server".
class ServerRail extends StatefulWidget {
  const ServerRail({
    super.key,
    required this.servers,
    required this.selected,
    required this.onSelect,
    required this.onAddServer,
    this.directMessages = const [],
    this.pinnedDms = const [],
    this.dmActions,
    this.invites = 0,
    this.catchUp = 0,
    this.onOpenDm,
    this.onDiscover,
    this.actions,
    this.onMoveServer,
    this.folders = const [],
    this.onFoldersChanged,
    this.account,
  });

  /// Above Home, with several accounts signed in: the open one's, to
  /// switch from.
  final Widget? account;

  final List<Server> servers;

  /// Servers grouped into folders, and how to keep a change to them; no
  /// folders made without it.
  final List<ServerFolder> folders;
  final Future<void> Function(List<ServerFolder> folders)? onFoldersChanged;

  /// Puts a server just before another in the list, or last when `before`
  /// is null: dragged with the mouse, or in "Arrange servers" on a phone.
  final Future<void> Function(String serverId, String? before)? onMoveServer;

  /// What a server icon's menu (right-click, or long press) offers.
  final ServerActions? actions;

  /// DMs with unread messages show under Home, as on Discord, after the
  /// pinned ones (room IDs, in order), which always show.
  final List<RoomSummary> directMessages;
  final List<String> pinnedDms;
  final ValueChanged<RoomSummary>? onOpenDm;

  /// What a DM icon's menu offers; no menu without it.
  final DmActions? dmActions;

  /// Pending invites, counted on the Home icon.
  final int invites;

  /// Conversations Catch up has, shown on the Home icon as a server with
  /// something unread is, since Catch up is found there.
  final int catchUp;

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

  bool get _canFold => widget.onFoldersChanged != null;

  List<Server> get _servers {
    final moved = _moved;
    if (moved == null) return widget.servers;
    final byId = {for (final s in widget.servers) s.spaceId: s};
    return [for (final id in moved) ?byId[id], ...widget.servers.where((s) => !moved.contains(s.spaceId))];
  }

  void _toast(String text) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));

  /// Puts [ids] together, in turn, just before [before] in the order, or
  /// last.
  Future<void> _move(List<String> ids, String? before) async {
    final order = [for (final s in _servers) s.spaceId];
    final next = [...order]..removeWhere(ids.contains);
    final at = before == null ? next.length : next.indexOf(before);
    if (at < 0) return;
    next.insertAll(at, ids);
    if (listEquals(next, order)) return;
    setState(() => _moved = next);
    try {
      for (final id in ids) {
        await widget.onMoveServer!(id, before);
      }
    } catch (e) {
      if (mounted) _toast(context.l.couldntMoveIt(errorText(e)));
    } finally {
      if (mounted && identical(_moved, next)) setState(() => _moved = null);
    }
  }

  Future<void> _fold(List<ServerFolder> folders) async {
    try {
      await widget.onFoldersChanged!(folders);
    } catch (e) {
      if (mounted) _toast(context.l.couldntChangeTheFolder(errorText(e)));
    }
  }

  /// What [dragged] is: its servers, as the order has them.
  List<String> _draggedIds(Object dragged, List<RailItem> items) => switch (dragged) {
    final String server => [server],
    final ServerFolder f => [
      for (final i in items)
        if (i case RailFolder(:final folder, :final inOrder) when folder.id == f.id) ...inOrder,
    ],
    _ => const [],
  };

  /// Where [ids] go to land beside the item keyed [key]: before it, or
  /// before the one after it, as the rail is without them.
  String? _beside(List<String> ids, List<ServerFolder> folders, String key, {required bool above}) {
    final rest = railItems([..._servers.where((s) => !ids.contains(s.spaceId))], folders);
    final at = rest.indexWhere((i) => i.key == key);
    if (at < 0) return null;
    return above ? rest[at].anchor : rest.elementAtOrNull(at + 1)?.anchor;
  }

  /// Something dropped on the rail's item [key]: above it, below it, or
  /// into it (into a folder, or into a new one with a server).
  void _dropOn(Object dragged, String key, _Zone zone) {
    final folders = widget.folders;
    final items = railItems(_servers, folders);
    final ids = _draggedIds(dragged, items);
    final target = items.where((i) => i.key == key).firstOrNull;
    if (ids.isEmpty || target == null) return;
    if (zone == _Zone.into && dragged is String && _canFold) {
      switch (target) {
        case RailServer(:final server) when server.spaceId != dragged:
          final next = foldersMerging(folders, dragged, server.spaceId);
          _fold(next);
          // Just after it, so the folder's where it was.
          _move(ids, _beside(ids, next, 'folder:${folderOf(next, server.spaceId)!.id}', above: false));
        case RailFolder(:final folder):
          final next = foldersWithServerIn(folders, dragged, folder.id);
          _fold(next);
          _move(ids, _beside(ids, next, key, above: true));
        case RailServer():
      }
      return;
    }
    if (target is RailFolder && dragged is ServerFolder && target.folder.id == dragged.id) return;
    if (target is RailServer && dragged == target.server.spaceId) return;
    final next = dragged is String && folderOf(folders, dragged) != null ? foldersWithout(folders, dragged) : folders;
    if (!identical(next, folders)) _fold(next);
    _move(ids, _beside(ids, next, key, above: zone == _Zone.above));
  }

  /// A server dropped beside [member], one of [folder]'s, while it's open.
  void _dropInFolder(String dragged, ServerFolder folder, String member, {required bool above}) {
    if (dragged == member) return;
    final listed = [...folder.servers]..remove(dragged);
    final at = listed.indexOf(member);
    final before = above ? member : listed.elementAtOrNull(at + 1);
    final next = foldersWithServerIn(widget.folders, dragged, folder.id, before: before);
    _fold(next);
    _move([dragged], _beside([dragged], next, 'folder:${folder.id}', above: true));
  }

  /// Takes [server] out of its folder, to just after it.
  void _outOfFolder(Server server) {
    final next = foldersWithout(widget.folders, server.spaceId);
    final folder = folderOf(widget.folders, server.spaceId);
    _fold(next);
    if (folder == null || widget.onMoveServer == null) return;
    // The folder may be gone with it; then it stays where the folder was.
    final key = folderOf(next, folder.servers.firstWhere((id) => id != server.spaceId))?.id;
    if (key != null) _move([server.spaceId], _beside([server.spaceId], next, 'folder:$key', above: false));
  }

  Future<void> _folderSettings(RailFolder f) async {
    final changed = await showFolderSettings(context, f.folder, servers: _folderNames(f));
    if (changed == null || changed == f.folder || !mounted) return;
    await _fold([for (final x in widget.folders) x.id == changed.id ? changed : x]);
  }

  void _showMenu(BuildContext context, Offset at, List<(String, IconData, VoidCallback)> items) {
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
                Flexible(
                  child: Text(label, style: TextStyle(color: c.text)),
                ),
              ],
            ),
          ),
      ],
    );
  }

  (String, IconData, VoidCallback)? get _arrangeItem => !_desktop && widget.onMoveServer != null
      ? (context.l.arrangeServers, Icons.swap_vert_rounded, () => setState(() => _arranging = true))
      : null;

  void _menu(BuildContext context, Server server, Offset at) {
    final actions = widget.actions;
    final share = actions?.share;
    _showMenu(context, at, [
      if (actions != null && server.canInvite)
        (context.l.invitePeople, Icons.person_add_alt_1_rounded, () => actions.invite(server)),
      if (share != null && server.shareable)
        (
          sharesLinks(context) ? context.l.shareServer : context.l.copyServerLink,
          sharesLinks(context) ? Icons.share_rounded : Icons.link_rounded,
          () => share(server),
        ),
      if (_canFold && folderOf(widget.folders, server.spaceId) != null)
        (context.l.removeFromFolder, Icons.drive_file_move_rtl_outlined, () => _outOfFolder(server)),
      ?_arrangeItem,
    ]);
  }

  void _folderMenu(BuildContext context, RailFolder f, Offset at) => _showMenu(context, at, [
    if (_canFold) ...[
      (context.l.folderSettings, Icons.edit_outlined, () => _folderSettings(f)),
      (
        context.l.ungroupFolder,
        Icons.folder_off_outlined,
        () => _fold([...widget.folders.where((x) => x.id != f.folder.id)]),
      ),
    ],
    ?_arrangeItem,
  ]);

  /// A server's picture, or its initials.
  Widget _picture(Server s, {double size = 48, double fontSize = 16}) => SizedBox.expand(
    child: HoverPlay(
      child: MxcImage(
        mxc: s.avatarUrl,
        size: size,
        placeholder: Center(
          child: Text(
            initials(s.name ?? s.spaceId),
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: fontSize),
          ),
        ),
      ),
    ),
  );

  String _folderNames(RailFolder f) => f.servers.map((s) => s.name ?? s.spaceId).join(', ');

  Color _folderColor(ServerFolder f) => f.color == null ? context.colors.accent : Color(0xFF000000 | f.color!);

  /// A closed folder: its first four servers, small, on its colour.
  Widget _folderPicture(RailFolder f) {
    final c = context.colors;
    return ColoredBox(
      color: Color.alphaBlend(_folderColor(f.folder).withValues(alpha: 0.3), c.elevated),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final s in f.servers.take(4))
              ShapeClip(
                shape: context.shapes.icon(16, active: true),
                child: SizedBox.square(
                  dimension: 16,
                  child: ColoredBox(color: c.sidebar, child: _picture(s, size: 16, fontSize: 7)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// [icon], to be dragged as [data] while arranging.
  Widget _draggable(Object data, Widget icon, Widget picture) {
    if (!_canDrag) return icon;
    final feedback = Material(
      color: Colors.transparent,
      child: ShapeClip(
        shape: context.shapes.icon(48, active: true),
        child: SizedBox.square(
          dimension: 48,
          child: ColoredBox(color: context.colors.sidebar, child: picture),
        ),
      ),
    );
    final dragged = Opacity(opacity: 0.4, child: icon);
    return _arranging
        // A short press picks it up; a swipe still scrolls the rail.
        ? LongPressDraggable<Object>(
            data: data,
            delay: const Duration(milliseconds: 150),
            dragAnchorStrategy: pointerDragAnchorStrategy,
            feedback: Transform.translate(offset: const Offset(-24, -48), child: feedback),
            childWhenDragging: dragged,
            child: icon,
          )
        : Draggable<Object>(
            data: data,
            dragAnchorStrategy: pointerDragAnchorStrategy,
            feedback: Transform.translate(offset: const Offset(-24, -24), child: feedback),
            childWhenDragging: dragged,
            child: icon,
          );
  }

  Widget _dmIcon(RoomSummary dm) => RailIcon(
    key: ValueKey('dm:${dm.roomId}'),
    tooltip: dm.name ?? context.l.directMessage,
    selected: false,
    mentions: dmBadgeCount(dm),
    onTap: () => widget.onOpenDm?.call(dm),
    onMenu: switch (widget.dmActions) {
      // Its divider leads into the rest of a longer menu; here it's alone.
      final actions? => (at) => showContextMenu(context, at, dmMenuItems(context, dm, actions).skip(1).toList()),
      null => null,
    },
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
  );

  Widget _serverIcon(Server s) {
    final voice = VoiceScope.maybeOf(context);
    return RailIcon(
      tooltip: s.name ?? s.spaceId,
      selected: widget.selected == s.spaceId,
      unread: s.unread.hasUnread || s.unread.notifications > BigInt.zero,
      mentions: railBadge(s),
      inCall: peopleInCalls(s, voice?.calls ?? const {}),
      ours: voice?.roomId != null && serverRooms(s).contains(voice!.roomId),
      onTap: _arranging ? () {} : () => widget.onSelect(s.spaceId),
      onMenu: _arranging ? null : (at) => _menu(context, s, at),
      child: _picture(s),
    );
  }

  /// One of the rail's top-level items, servers and folders.
  Widget _item(RailItem item) {
    final canDrag = _canDrag;
    switch (item) {
      case RailServer(:final server):
        final tile = _draggable(server.spaceId, _serverIcon(server), _picture(server));
        if (!canDrag) return tile;
        return _DropZone(
          key: ValueKey(item.key),
          canInto: (d) => _canFold && d is String && d != server.spaceId,
          onDrop: (d, zone) => _dropOn(d, item.key, zone),
          child: tile,
        );
      case RailFolder(:final folder, :final servers):
        final open = openFolders.value.contains(folder.id);
        final color = _folderColor(folder);
        final unread = servers.any((s) => s.unread.hasUnread || s.unread.notifications > BigInt.zero);
        final mentions = servers.fold(0, (n, s) => n + railBadge(s));
        final voice = VoiceScope.maybeOf(context);
        final calls = voice?.calls ?? const <String, List<String>>{};
        final inCall = servers.fold(0, (n, s) => n + peopleInCalls(s, calls));
        final ours = voice?.roomId != null && servers.any((s) => serverRooms(s).contains(voice!.roomId));
        final head = RailIcon(
          key: ValueKey('folder:${folder.id}'),
          tooltip: folder.name ?? _folderNames(item),
          selected: !open && servers.any((s) => s.spaceId == widget.selected),
          unread: !open && unread,
          mentions: open ? 0 : mentions,
          inCall: open ? 0 : inCall,
          ours: !open && ours,
          onTap: _arranging ? () {} : () => setFolderOpen(folder.id, !open),
          onMenu: _arranging ? null : (at) => _folderMenu(context, item, at),
          child: open
              ? ColoredBox(
                  color: context.colors.elevated,
                  child: Icon(Icons.folder_rounded, size: 26, color: color),
                )
              : SizedBox.expand(child: _folderPicture(item)),
        );
        Widget top = _draggable(folder, head, _folderPicture(item));
        if (canDrag) {
          top = _DropZone(
            key: ValueKey(item.key),
            canInto: (d) => _canFold && d is String && !folder.servers.contains(d),
            onDrop: (d, zone) => _dropOn(d, item.key, zone),
            child: top,
          );
        }
        if (!open) return top;
        return Stack(
          children: [
            Positioned(
              top: 4,
              bottom: 4,
              left: 12,
              right: 12,
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: color.withValues(alpha: 0.18),
                  shape: context.shapes.icon(48, active: true),
                ),
              ),
            ),
            Column(
              children: [
                top,
                for (final s in servers)
                  if (canDrag)
                    _DropZone(
                      key: ValueKey('in:${s.spaceId}'),
                      canInto: (_) => false,
                      accepts: (d) => d is String,
                      onDrop: (d, zone) => _dropInFolder(d as String, folder, s.spaceId, above: zone == _Zone.above),
                      child: _draggable(s.spaceId, _serverIcon(s), _picture(s)),
                    )
                  else
                    _serverIcon(s),
              ],
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ServerRail(:selected, :invites, :catchUp, :onSelect, :directMessages, :onOpenDm, :onAddServer, :onDiscover) =
        widget;
    final items = railItems(_servers, widget.folders);
    final byId = {for (final d in directMessages) d.roomId: d};
    final pinned = [for (final id in widget.pinnedDms) ?byId[id]];
    final unread = directMessages.where((d) => !d.pinned && dmBadgeCount(d) > 0).take(_maxRailDms);
    return Container(
      width: 72,
      color: c.railFill,
      child: Column(
        children: [
          const SizedBox(height: 12),
          if (widget.account case final account?) ...[
            account,
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 8),
              child: SizedBox(width: 32, child: Divider(height: 1, thickness: 2, color: c.elevated)),
            ),
          ],
          RailIcon(
            tooltip: context.l.home,
            selected: selected == null,
            unread: catchUp > 0,
            mentions: invites,
            onTap: () => onSelect(null),
            child: const Icon(Icons.forum_rounded, size: 26),
          ),
          for (final dm in [...pinned, ...unread]) _dmIcon(dm),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SizedBox(width: 32, child: Divider(height: 1, thickness: 2, color: c.elevated)),
          ),
          Expanded(
            child: ValueListenableBuilder(
              valueListenable: openFolders,
              builder: (context, _, _) => ListView(
                padding: EdgeInsets.zero,
                children: [
                  if (_arranging)
                    RailIcon(
                      tooltip: context.l.doneArranging,
                      selected: false,
                      accentIdle: true,
                      onTap: () => setState(() => _arranging = false),
                      child: const Icon(Icons.check_rounded, size: 26),
                    ),
                  for (final item in items) _item(item),
                  RailIcon(
                    tooltip: context.l.addAServer,
                    selected: false,
                    accentIdle: true,
                    onTap: onAddServer,
                    child: const Icon(Icons.add_rounded, size: 26),
                  ),
                  if (onDiscover case final onDiscover?)
                    RailIcon(
                      tooltip: context.l.discover,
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
          ),
        ],
      ),
    );
  }
}

/// Where on an icon something dropped goes.
enum _Zone { above, into, below }

/// A rail icon things can be dropped on: its top quarter goes before it,
/// its bottom quarter after, and its middle into it when [canInto] says
/// so (else halves), shown with a line or a ring.
class _DropZone extends StatefulWidget {
  const _DropZone({super.key, required this.onDrop, required this.canInto, this.accepts, required this.child});

  final void Function(Object dragged, _Zone zone) onDrop;
  final bool Function(Object dragged) canInto;

  /// What can be dropped here at all; anything, when null.
  final bool Function(Object dragged)? accepts;
  final Widget child;

  @override
  State<_DropZone> createState() => _DropZoneState();
}

class _DropZoneState extends State<_DropZone> {
  _Zone? _zone;

  _Zone _at(Object data, Offset pointer) {
    final box = context.findRenderObject()! as RenderBox;
    final y = box.globalToLocal(pointer).dy / box.size.height;
    if (!widget.canInto(data)) return y < 0.5 ? _Zone.above : _Zone.below;
    return y < 0.25
        ? _Zone.above
        : y > 0.75
        ? _Zone.below
        : _Zone.into;
  }

  @override
  Widget build(BuildContext context) => DragTarget<Object>(
    onWillAcceptWithDetails: (d) => widget.accepts?.call(d.data) ?? true,
    onMove: (d) {
      final zone = _at(d.data, d.offset);
      if (zone != _zone) setState(() => _zone = zone);
    },
    onLeave: (_) => setState(() => _zone = null),
    onAcceptWithDetails: (d) {
      final zone = _at(d.data, d.offset);
      setState(() => _zone = null);
      widget.onDrop(d.data, zone);
    },
    builder: (context, candidates, _) {
      final c = context.colors;
      return Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          widget.child,
          if (candidates.isNotEmpty)
            switch (_zone) {
              _Zone.into => IgnorePointer(
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: ShapeDecoration(
                    shape: context.shapes.icon(56, active: true).copyWith(side: BorderSide(color: c.accent, width: 3)),
                  ),
                ),
              ),
              final zone? => Positioned(
                left: 16,
                right: 16,
                top: zone == _Zone.above ? 0 : null,
                bottom: zone == _Zone.above ? null : 0,
                height: 3,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(2)),
                  ),
                ),
              ),
              null => const SizedBox.shrink(),
            },
        ],
      );
    },
  );
}

// Made once: initials are worked out for every avatar built.
final _wordGap = RegExp(r'[\s:]+');
final _leadingMarks = RegExp(r'^[^\p{L}\p{N}]+', unicode: true);

/// Up to three initials, from words that start with a letter or digit, so
/// "Nieminen (Joseph, he/him)" gives "NJ" rather than "N(".
String initials(String name) {
  final words = name.split(_wordGap).map((w) => w.replaceAll(_leadingMarks, '')).where((w) => w.isNotEmpty);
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
    this.inCall = 0,
    this.ours = false,
  });

  final String tooltip;
  final bool selected;
  final bool unread;
  final int mentions;

  /// How many people are in the server's calls, shown as a speaker badge
  /// as Discord does; [ours] when one of them is the call we're in.
  final int inCall;
  final bool ours;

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
            MouseRegion(
              onEnter: (_) => setState(() => _hover = true),
              onExit: (_) => setState(() => _hover = false),
              child: Pressable(
                onTap: widget.onTap,
                onMenu: widget.onMenu,
                selected: widget.selected,
                shape: context.shapes.icon(48, active: active),
                child: Tooltip(
                  message: widget.tooltip,
                  preferBelow: false,
                  // A long press is the menu's; the tooltip is the pointer's.
                  triggerMode: TooltipTriggerMode.manual,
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
            if (widget.inCall > 0)
              Positioned(
                key: const ValueKey('rail-in-call'),
                right: 10,
                top: -2,
                child: Tooltip(
                  message: context.l.peopleInVoice(widget.inCall),
                  child: InCallBadge(ours: widget.ours, border: c.rail),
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

/// The green speaker on a server whose calls have people in them; filled
/// when we're in one of them.
class InCallBadge extends StatelessWidget {
  const InCallBadge({super.key, required this.ours, this.border});

  final bool ours;
  final Color? border;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: 22,
      height: 22,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: ours ? c.online : c.rail,
        shape: BoxShape.circle,
        border: Border.all(color: ours ? (border ?? c.rail) : c.online, width: ours ? 3 : 2),
      ),
      child: Icon(Icons.volume_up_rounded, size: 12, color: ours ? Colors.white : c.online),
    );
  }
}

/// Every room of [s]: its channels and those in its categories.
Iterable<String> serverRooms(Server s) => [
  for (final ch in s.channels) ch.roomId,
  for (final cat in s.categories)
    for (final ch in cat.channels) ch.roomId,
];

/// How many people are in [s]'s calls, by [calls] from [Voice.calls].
int peopleInCalls(Server s, Map<String, List<String>> calls) =>
    {for (final room in serverRooms(s)) ...?calls[room]}.length;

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
        color: c.mentionFill,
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

/// A server's red count on the rail: mentions, and people asking to join
/// for whoever can let them in, as that waits on them too.
int railBadge(Server s) => s.unread.highlights.toInt() + (s.canInvite ? s.joinRequests : 0);
