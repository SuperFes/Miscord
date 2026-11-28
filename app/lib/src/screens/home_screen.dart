import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../background.dart';
import '../links.dart';
import '../media.dart';
import '../notifications.dart';
import '../rust/api/client.dart';
import '../rust/api/timeline_types.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../timeline/room_view.dart';
import '../widgets/emoji_picker.dart';
import '../widgets/avatar.dart';
import '../widgets/channel_list.dart';
import 'settings_screen.dart';
import '../widgets/notify_menu.dart';
import '../widgets/server_rail.dart';
import '../widgets/user_panel.dart';
import '../widgets/verify_session.dart';

/// Width below which the layout switches to the mobile two-screen flow.
const _mobileBreakpoint = 640.0;

/// Rail plus channel sidebar.
const _sidebarWidth = 72.0 + 256.0;

/// What's open in the conversation pane.
class _OpenRoom {
  const _OpenRoom({
    required this.roomId,
    required this.name,
    required this.kind,
    this.voice = false,
    this.topic,
    this.serverId,
  });

  final String roomId;
  final String name;
  final TimelineKind kind;
  final bool voice;
  final String? topic;
  final String? serverId;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.client,
    required this.onSessionChanged,
    required this.onLogout,
    this.media,
    this.initialServer,
    this.initialRoom,
    this.notifications,
  });

  final MiscordClient client;

  /// Tokens may have rotated; save the session again.
  final VoidCallback onSessionChanged;
  final VoidCallback onLogout;

  /// Where images come from; defaults to the client.
  final MediaLoader? media;

  /// Open this server and channel on start (used by screenshot tests).
  final String? initialServer;
  final String? initialRoom;

  /// Sets up system notifications; it gets the handler for a tapped one.
  /// None without it.
  final Future<Notifier?> Function({required ValueChanged<String> onOpen})? notifications;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  StreamSubscription<ServerList>? _serversSub;
  StreamSubscription<SyncStatus>? _syncSub;
  StreamSubscription<Security>? _securitySub;
  StreamSubscription<MessageNotification>? _notificationSub;
  Notifier? _notifier;

  /// Rooms with a notification showing, to clear once they're read.
  final _notified = <String>{};

  /// Whether Miscord is in front: focused on desktop, open on a phone.
  bool _foreground = true;
  late final AppLifecycleListener _lifecycle;

  late final _notify = NotifyActions(
    setLevel: (room, level) => _try(() => widget.client.setNotifyLevel(roomId: room, level: level)),
    markRead: (room) => _try(() => widget.client.markRead(roomId: room)),
    setServerLevel: (space, level) => _try(() => widget.client.setServerNotifyLevel(spaceId: space, level: level)),
    markServerRead: (space) => _try(() => widget.client.markServerRead(spaceId: space)),
  );

  Future<void> _try(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      _toast('$e');
    }
  }

  Security? _security;
  Profile? _profile;
  ServerList? _list;
  late final _media = MediaCache(widget.media ?? ClientMediaLoader(widget.client));
  SyncStatus _sync = const SyncStatus.running();

  /// Selected server, or null for home (DMs and loose rooms).
  String? _serverId;
  _OpenRoom? _room;

  /// On mobile: whether the conversation is showing instead of the sidebar.
  bool _mobileChat = false;

  @override
  void initState() {
    super.initState();
    EmojiGlyph.warmUp();
    _serverId = widget.initialServer;
    _serversSub = widget.client.watchServers().listen((list) {
      setState(() => _list = list);
      _openInitialRoom();
      _openLaunchRoom();
      _clearReadNotifications();
    });
    _lifecycle = AppLifecycleListener(onStateChange: (state) => _foreground = state == AppLifecycleState.resumed);
    _startNotifications();
    _securitySub = widget.client.watchSecurity().listen((s) => setState(() => _security = s));
    _syncSub = widget.client.startSync().listen((status) {
      setState(() => _sync = status);
      // Tokens may have rotated during sync; keep the keychain copy current.
      widget.onSessionChanged();
    });
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final profile = await widget.client.profile();
      if (mounted) setState(() => _profile = profile);
    } catch (e) {
      debugPrint('profile: $e');
    }
  }

  bool _initialOpened = false;

  void _openInitialRoom() {
    final id = widget.initialRoom;
    if (_initialOpened || id == null) return;
    for (final ch in [...?_server?.channels, ...?_server?.categories.expand((c) => c.channels)]) {
      if (ch.roomId == id) {
        _initialOpened = true;
        _openChannel(ch);
      }
    }
  }

  Future<void> _startNotifications() async {
    final create = widget.notifications;
    if (create == null) return;
    unawaited(resumeDelivery(widget.client).catchError((Object e) => debugPrint('background delivery: $e')));
    final notifier = await create(onOpen: _openRoomById);
    if (notifier == null || !mounted) return;
    _notifier = notifier;
    _notificationSub = widget.client.watchNotifications().listen(_onNotification);
    // Shown by a background check while the app was closed.
    _notified.addAll(await notifier.showing());
    _launchRoom = await notifier.launchRoom();
    _openLaunchRoom();
    _clearReadNotifications();
  }

  /// The room whose notification launched the app, opened once the server
  /// list has arrived.
  String? _launchRoom;

  void _openLaunchRoom() {
    final room = _launchRoom;
    if (room == null || _list == null) return;
    _launchRoom = null;
    _openRoomById(room);
  }

  Future<void> _onNotification(MessageNotification n) async {
    // Already looking at it.
    if (_foreground && _room?.roomId == n.roomId) return;
    final notifier = _notifier;
    if (notifier == null) return;
    Uint8List? avatar;
    if (n.senderAvatar case final mxc? when defaultTargetPlatform == TargetPlatform.android) {
      try {
        avatar = await _media.loader.thumbnail(mxc, 96);
      } catch (_) {}
    }
    _notified.add(n.roomId);
    await notifier.show(n, _placeOf(n.roomId), avatar: avatar);
  }

  /// The channel and server names for a room's notification.
  RoomPlace _placeOf(String roomId) {
    for (final s in _list?.servers ?? const <Server>[]) {
      for (final ch in [...s.channels, ...s.categories.expand((c) => c.channels)]) {
        if (ch.roomId == roomId) return (channel: ch.name, server: s.name);
      }
    }
    return (channel: null, server: null);
  }

  /// Drops notifications for rooms read since, here or on another device.
  void _clearReadNotifications() {
    final notifier = _notifier;
    if (notifier == null || _notified.isEmpty) return;
    final list = _list;
    if (list == null) return;
    final unread = <String>{
      for (final s in list.servers)
        for (final ch in [...s.channels, ...s.categories.expand((c) => c.channels)])
          if (_hasNotifications(ch.unread)) ch.roomId,
      for (final r in [...list.directMessages, ...list.orphans])
        if (_hasNotifications(r.unread)) r.roomId,
    };
    for (final room in _notified.difference(unread).toList()) {
      _notified.remove(room);
      notifier.clear(room);
    }
  }

  static bool _hasNotifications(Unread u) => u.notifications > BigInt.zero || u.highlights > BigInt.zero || u.hasUnread;

  /// Opens a room wherever it is: a server's channel, a DM or a loose room.
  void _openRoomById(String roomId) {
    if (_openServerRoom(roomId)) return;
    for (final r in [...?_list?.directMessages, ...?_list?.orphans]) {
      if (r.roomId == roomId) {
        setState(() => _serverId = null);
        _openRoom(_OpenRoom(roomId: r.roomId, name: r.name ?? r.roomId, kind: TimelineKind.standalone));
        return;
      }
    }
  }

  @override
  void dispose() {
    _notificationSub?.cancel();
    _lifecycle.dispose();
    _serversSub?.cancel();
    _syncSub?.cancel();
    _securitySub?.cancel();
    super.dispose();
  }

  /// Name of any room in the server tree.
  String? _roomName(String roomId) {
    for (final s in _list?.servers ?? const <Server>[]) {
      if (s.spaceId == roomId) return s.name;
      for (final ch in [...s.channels, ...s.categories.expand((c) => c.channels)]) {
        if (ch.roomId == roomId) return ch.name;
      }
      for (final cat in s.categories) {
        if (cat.spaceId == roomId) return cat.name;
      }
    }
    return null;
  }

  /// Every channel of a server, for `#` suggestions.
  List<Channel> _channelsOf(String? serverId) {
    for (final s in _list?.servers ?? const <Server>[]) {
      if (s.spaceId == serverId) return [...s.channels, ...s.categories.expand((c) => c.channels)];
    }
    return const [];
  }

  /// Opens the server or channel a message links to, if it's one of ours.
  /// Aliases and people aren't looked up yet, so they open in the browser.
  bool _openMatrixLink(MatrixLink link) => link.kind == MatrixKind.room && _openServerRoom(link.id);

  /// Shows a server, or a server's channel, by room ID.
  bool _openServerRoom(String id) {
    for (final s in _list?.servers ?? const <Server>[]) {
      if (s.spaceId == id) {
        setState(() => _serverId = s.spaceId);
        return true;
      }
      for (final ch in [...s.channels, ...s.categories.expand((c) => c.channels)]) {
        if (ch.roomId == id) {
          setState(() => _serverId = s.spaceId);
          _openChannel(ch);
          return true;
        }
      }
    }
    return false;
  }

  Server? get _server {
    for (final s in _list?.servers ?? const <Server>[]) {
      if (s.spaceId == _serverId) return s;
    }
    return null;
  }

  void _openRoom(_OpenRoom room) {
    setState(() {
      _room = room;
      _mobileChat = true;
    });
    _notified.remove(room.roomId);
    _notifier?.clear(room.roomId);
  }

  Future<void> _openChannel(Channel ch) async {
    if (!ch.joined) {
      try {
        await widget.client.joinRoom(room: ch.roomId, via: ch.via);
      } catch (e) {
        _toast('Couldn\'t join ${ch.name ?? 'channel'}: $e');
        return;
      }
    }
    _openRoom(
      _OpenRoom(
        roomId: ch.roomId,
        name: ch.name ?? 'channel',
        kind: TimelineKind.serverChannel,
        voice: ch.kind == ChannelKind.voice,
        topic: ch.topic,
        serverId: _serverId,
      ),
    );
  }

  Future<void> _joinServerDialog() async {
    final controller = TextEditingController();
    final address = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.colors.sidebar,
        title: const Text('Join a server'),
        content: SizedBox(
          width: 400,
          child: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Space address', hintText: '#community:example.org'),
            onSubmitted: (v) => Navigator.pop(context, v),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text('Join'),
          ),
        ],
      ),
    );
    controller.dispose();
    final space = address?.trim();
    if (space == null || space.isEmpty) return;
    try {
      await widget.client.joinServer(space: space, via: const []);
    } catch (e) {
      _toast('Couldn\'t join $space: $e');
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  void _verify() => showDialog<void>(
    context: context,
    builder: (_) => VerifyDialog(client: widget.client),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return MediaScope(
      cache: _media,
      child: Scaffold(
        backgroundColor: c.rail,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final mobile = constraints.maxWidth < _mobileBreakpoint;
              final sidebar = Stack(
                children: [
                  Row(
                    children: [
                      ServerRail(
                        servers: _list?.servers ?? const [],
                        selected: _serverId,
                        onSelect: (id) => setState(() => _serverId = id),
                        onAddServer: _joinServerDialog,
                      ),
                      Expanded(
                        child: Container(
                          decoration: BoxDecoration(
                            color: c.sidebar,
                            borderRadius: mobile ? null : const BorderRadius.only(topLeft: Radius.circular(12)),
                            border: Border(
                              left: BorderSide(color: c.border),
                              top: BorderSide(color: c.border),
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: _sidebarContent(),
                        ),
                      ),
                    ],
                  ),
                  Positioned(
                    left: 8,
                    right: 8,
                    bottom: 8,
                    child: UserPanel(
                      userId: widget.client.userId() ?? '',
                      profile: _profile,
                      verified: _security?.verified ?? true,
                      onVerify: _verify,
                      onLogout: widget.onLogout,
                      onSettings: () =>
                          Navigator.of(context)
                              .push(MaterialPageRoute<void>(builder: (_) => SettingsScreen(client: widget.client))),
                    ),
                  ),
                ],
              );
              final chat = _Conversation(
                client: widget.client,
                room: _room,
                channels: _channelsOf(_room?.serverId),
                resolveRoom: _roomName,
                onMatrixLink: _openMatrixLink,
                onBack: mobile ? () => setState(() => _mobileChat = false) : null,
              );

              return Column(
                children: [
                  if (_sync case SyncStatus_Failed(:final message)) _SyncBanner(message: message),
                  if (_security case final security? when !security.verified && security.recovery != Recovery.unknown)
                    VerifyBanner(client: widget.client, security: security),
                  Expanded(
                    child: mobile
                        ? AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            child: _mobileChat && _room != null
                                ? KeyedSubtree(key: const ValueKey('chat'), child: chat)
                                : KeyedSubtree(key: const ValueKey('sidebar'), child: sidebar),
                          )
                        : Row(
                            children: [
                              SizedBox(width: _sidebarWidth, child: sidebar),
                              Expanded(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    border: Border(top: BorderSide(color: c.border)),
                                  ),
                                  child: chat,
                                ),
                              ),
                            ],
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _sidebarContent() {
    final list = _list;
    if (list == null) return const Center(child: CircularProgressIndicator());
    final server = _server;
    if (server != null) {
      final activity = _room?.kind == TimelineKind.serverActivity && _room?.roomId == server.spaceId;
      return ChannelList(
        server: server,
        selected: activity ? null : _room?.roomId,
        onSelect: _openChannel,
        activitySelected: activity,
        notify: _notify,
        onActivity: () => _openRoom(
          _OpenRoom(
            roomId: server.spaceId,
            name: 'Activity',
            kind: TimelineKind.serverActivity,
            serverId: server.spaceId,
          ),
        ),
      );
    }
    return _HomeList(list: list, selected: _room?.roomId, onOpen: _openRoom, notify: _notify);
  }
}

/// Home: direct messages and rooms that aren't in any server.
class _HomeList extends StatelessWidget {
  const _HomeList({required this.list, required this.selected, required this.onOpen, required this.notify});

  final ServerList list;
  final String? selected;
  final ValueChanged<_OpenRoom> onOpen;
  final NotifyActions notify;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget section(String title, List<RoomSummary> rooms) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 16, 8, 4),
          child: Text(
            title.toUpperCase(),
            style: TextStyle(color: c.textFaint, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.4),
          ),
        ),
        for (final r in rooms)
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
            ),
            selected: r.roomId == selected,
            unread: isUnread(true, r.unread, r.notify),
            onTap: () => onOpen(_OpenRoom(roomId: r.roomId, name: r.name ?? r.roomId, kind: TimelineKind.standalone)),
            onMenu: (position) => showContextMenu(
              context,
              position,
              notifyMenuItems(
                context,
                noun: 'conversation',
                level: r.notify,
                unread: _HomeScreenState._hasNotifications(r.unread),
                onMarkRead: () => notify.markRead(r.roomId),
                onLevel: (level) => notify.setLevel(r.roomId, level),
              ),
            ),
          ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SidebarHeader(title: 'Home'),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 88),
            children: [
              section('Direct messages', list.directMessages),
              if (list.orphans.isNotEmpty) section('Other rooms', list.orphans),
            ],
          ),
        ),
      ],
    );
  }
}

/// The conversation pane, or a prompt when nothing is open.
class _Conversation extends StatelessWidget {
  const _Conversation({
    required this.client,
    required this.room,
    required this.resolveRoom,
    this.channels = const [],
    this.onMatrixLink,
    this.onBack,
  });

  final MiscordClient client;
  final _OpenRoom? room;
  final List<Channel> channels;
  final bool Function(MatrixLink link)? onMatrixLink;
  final String? Function(String roomId) resolveRoom;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final room = this.room;
    if (room == null) {
      final c = context.colors;
      return Container(
        color: c.chat,
        child: Column(
          children: [
            const RoomHeader(name: null),
            Expanded(
              child: Center(
                child: Text('Pick a channel to start chatting', style: TextStyle(color: c.textFaint)),
              ),
            ),
          ],
        ),
      );
    }
    return RoomView(
      client: client,
      roomId: room.roomId,
      name: room.name,
      topic: room.topic,
      serverId: room.serverId,
      voice: room.voice,
      kind: room.kind,
      resolveRoom: resolveRoom,
      channels: channels,
      onMatrixLink: onMatrixLink,
      onBack: onBack,
    );
  }
}

class _SyncBanner extends StatelessWidget {
  const _SyncBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: double.infinity,
      color: c.mention,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Text(
        'Sync stopped: $message',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Colors.white),
      ),
    );
  }
}
