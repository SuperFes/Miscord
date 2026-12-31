import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../read_aloud.dart';
import '../connections.dart' show linkChecksEnabled;
import '../disappearing.dart';
import '../app_lock.dart';
import '../blocking.dart';
import '../vip.dart';
import '../away.dart';
import '../call_drawing.dart';
import '../call_window.dart';
import '../room_windows.dart';
import '../streamer_mode.dart';
import '../sailfish.dart' show SailfishCover, coverLines, isSailfish, sailfishWakers;
import '../about.dart' show AppVersion;
import '../appearance_sync.dart' show ClientAccountSettings;
import '../appearance.dart' show AppearanceScope;
import '../window_title.dart';
import '../event_reminders.dart';
import '../quiet_hours.dart';
import '../rust/api/server_events.dart';
import '../followed_threads.dart';
import '../chat_folders.dart';
import '../own_groups.dart';
import '../server_folders.dart';
import '../share_accounts.dart';
import '../shortcuts.dart';
import 'server_guide.dart';
import '../widgets/activity_settings.dart' show ActivityChoices, ServerActivityDialog, activitySettingsKind;
import '../widgets/account_switcher.dart';
import '../widgets/verification_dock.dart';
import '../widgets/server_counts.dart';
import '../updates.dart';
import '../whats_new.dart';
import '../background.dart';
import '../background_accounts.dart' show Waiting;
import '../badge.dart';
import '../call_platform.dart';
import '../desktop.dart';
import '../taskbar_buttons.dart';
import '../rust/api/desktop.dart' show DesktopState;
import '../any_app_key.dart';
import '../global_shortcut.dart';
import '../incoming.dart';
import '../clock.dart';
import '../last_place.dart';
import '../links.dart';
import '../media.dart';
import '../notifications.dart';
import '../rust/api/calls.dart' show IncomingCall;
import '../presence.dart';
import '../profiles.dart';
import '../recent_emoji.dart';
import '../rust/api/client.dart';
import '../rust/api/timeline_types.dart';
import '../rust/api/types.dart';
import '../rust/api/verification.dart';
import '../theme.dart';
import '../timeline/composer.dart' show activeComposer;
import '../timeline/message_list.dart' show Reveal, RustReadingSync, readingPositions;
import '../timeline/room_view.dart';
import '../timeline/search.dart';
import '../widgets/panel_sizes.dart';
import '../widgets/discord_moving.dart';
import '../widgets/invite_links.dart';
import '../widgets/dm_actions.dart';
import '../widgets/emoji_picker.dart';
import '../widgets/follow_channel.dart';
import '../themes.dart' show serverColor;
import '../widgets/avatar.dart' show displayName, parseHexColor, userColor;
import '../widgets/channel_list.dart';
import '../widgets/home_list.dart';
import '../widgets/linked_room_dialog.dart';
import '../knocks.dart';
import '../timeline/now_playing.dart' show MiniPlayer, NowPlaying;
import '../widgets/join_requests.dart';
import '../widgets/link_preview_choice.dart';
import '../timeline/timeline_controller.dart' show privacyVersion;
import '../widgets/mentions_inbox.dart';
import '../widgets/new_message_dialog.dart';
import 'discover_screen.dart';
import 'emoji_manager.dart';
import 'invite_view.dart';
import 'profile_editor.dart';
import 'audit_log.dart';
import 'room_settings.dart';
import 'roles_screen.dart';
import '../widgets/profile_card.dart';
import '../widgets/quick_switcher.dart';
import 'sessions_screen.dart';
import 'settings_screen.dart';
import '../widgets/notify_menu.dart';
import '../widgets/server_rail.dart';
import '../widgets/server_profile.dart';
import '../widgets/ownership.dart';
import '../widgets/server_setup.dart';
import '../widgets/stream_key_dialog.dart';
import '../widgets/server_events.dart' show ServerEventsView, UpcomingEventsView, upcomingOf;
import '../widgets/share_picker.dart';
import '../widgets/swipe_panes.dart';
import '../widgets/user_panel.dart';
import '../user_tags.dart' show UserTagStore, UserTagScope;
import '../widgets/status_dialog.dart' show showStatusDialog, messageStatusKind;
import '../watch_together.dart';
import '../widgets/call_stage.dart' show CallPopOut, CallStage, CallWindowView, SidewaysCall, callWindowTitle, onPhone;
import '../widgets/voice_widgets.dart';
import '../voice.dart';
import '../widgets/emoji_verification.dart';
import '../timeline/drafts.dart';
import '../widgets/verify_session.dart';
import '../widgets/handoff_banner.dart';
import '../widgets/history_ask_banner.dart';
import '../merged_dms.dart';
import '../rust/api/history.dart' show HistoryAsk;
import '../rust/api/identity.dart' show Handoff;
import '../timeline/super_reactions.dart';
import '../tray.dart';
import '../saved.dart';
import '../widgets/saved_view.dart';
import '../widgets/active_now.dart';
import '../widgets/friends_view.dart';
import '../widgets/catch_up.dart';
import '../widgets/forward_dialog.dart';
import '../widgets/call_link_dialog.dart';
import '../favourite_gifs.dart';
import '../errors.dart';
import '../channel_backgrounds.dart';
import '../l10n.dart';
import '../limits.dart';
import '../timeline/transcripts.dart';

/// Width below which the layout switches to the mobile two-screen flow.
const _mobileBreakpoint = 640.0;

/// Rail plus channel sidebar.
/// The server rail beside the channel list.
const _railWidth = 72.0;

/// What's open in the conversation pane.
class _OpenRoom {
  const _OpenRoom({
    required this.roomId,
    required this.name,
    required this.kind,
    this.voice = false,
    this.forum = false,
    this.docs = false,
    this.topic,
    this.serverId,
    this.direct = false,
    this.group = false,
    this.selfNote = false,
    this.thread,
    this.reveal,
    this.mentions = false,
    this.guide = false,
    this.saved = false,
    this.events = false,
    this.upcoming = false,
    this.unreads = false,
    this.friends = false,
  });

  /// Friends, from Home.
  _OpenRoom.friends() : this(roomId: '', name: words.friends, kind: TimelineKind.standalone, friends: true);

  /// Every server's events, from Home.
  _OpenRoom.upcoming() : this(roomId: '', name: words.upcoming, kind: TimelineKind.standalone, upcoming: true);

  /// A server's events; [roomId] is the server's ID.
  _OpenRoom.events(String server)
    : this(roomId: server, name: words.events, kind: TimelineKind.standalone, serverId: server, events: true);

  /// Every unread message, from Home.
  _OpenRoom.unreads() : this(roomId: '', name: words.catchUp, kind: TimelineKind.standalone, unreads: true);

  /// Messages saved for later.
  _OpenRoom.saved() : this(roomId: '', name: words.saved, kind: TimelineKind.standalone, saved: true);

  /// A server's guide; [roomId] is the server's ID.
  _OpenRoom.guide(String server)
    : this(roomId: server, name: words.serverGuide2, kind: TimelineKind.standalone, serverId: server, guide: true);

  /// The mentions inbox for a server, or for everything; [roomId] is the
  /// server's ID or [_allMentions].
  _OpenRoom.mentions(String scope)
    : this(roomId: scope, name: words.mentions, kind: TimelineKind.standalone, mentions: true);

  final String roomId;
  final String name;
  final TimelineKind kind;

  /// A server's events, not a room.
  final bool events;

  /// Every server's events.
  final bool upcoming;
  final bool voice;

  /// A forum channel: its board, not its messages.
  final bool forum;

  /// A docs channel: its pages, not its messages.
  final bool docs;
  final String? topic;
  final String? serverId;
  final bool direct;
  final bool group;

  /// The note to self.
  final bool selfNote;

  /// A thread to open beside the channel.
  final String? thread;

  /// A message to scroll to.
  final Reveal? reveal;
  final bool mentions;
  final bool guide;
  final bool saved;
  final bool unreads;
  final bool friends;
}

/// Before the server list's in.
const _noServers = ServerList(
  servers: [],
  orphans: [],
  directMessages: [],
  closedDirectMessages: [],
  pinnedDms: [],
  invites: [],
  friends: [],
  appChats: [],
);

/// [_OpenRoom.roomId] of the inbox covering every room.
const _allMentions = '';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.client,
    required this.onSessionChanged,
    required this.onLogout,
    this.onAccountDeleted,
    this.media,
    this.initialServer,
    this.initialRoom,
    this.notifications,
    this.places,
    this.accounts,
  });

  final MiscordClient client;

  /// The accounts signed in here, to switch between from the profile box
  /// and Settings.
  final AccountChoices? accounts;

  /// Tokens may have rotated; save the session again.
  final VoidCallback onSessionChanged;
  final VoidCallback onLogout;

  /// The account's been deleted, from Settings.
  final VoidCallback? onAccountDeleted;

  /// Where images come from; defaults to the client.
  final MediaLoader? media;

  /// Open this server and channel on start (used by screenshot tests).
  final String? initialServer;
  final String? initialRoom;

  /// Sets up system notifications; it gets the handler for a tapped one.
  /// None without it.
  final Future<Notifier?> Function({
    required ValueChanged<NotificationTarget> onOpen,
    ValueChanged<NotificationTarget>? onMarkRead,
    void Function(NotificationTarget target, String text)? onReply,
    ValueChanged<RingResponse>? onRing,
  })?
  notifications;

  /// Remembers where the user was, to open there next time. Without it,
  /// the app opens on Home.
  final PlaceStore? places;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  StreamSubscription<ServerList>? _serversSub;
  StreamSubscription<SyncStatus>? _syncSub;
  StreamSubscription<Security>? _securitySub;
  StreamSubscription<MessageNotification>? _notificationSub;

  /// Messages to read aloud, as they come; see [ReadAloud].
  StreamSubscription<SpokenMessage>? _spokenSub;
  StreamSubscription<CatchingUp>? _catchingUpSub;
  Notifier? _notifier;

  /// Rooms with a notification showing, to clear once they're read.
  final _notified = ShownNotifications();

  /// Whether Miscord is in front: focused on desktop, open on a phone.
  bool _foreground = true;

  /// How long we were away, while Home welcomes us back.
  Duration? _welcomeAway;
  Timer? _hereTimer;
  static const _lastHereKey = 'last_here_ms';

  /// Notes that we're here; after a long time away, Home welcomes us back.
  Future<void> _checkAway() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getInt(_lastHereKey);
      final now = clock();
      await prefs.setInt(_lastHereKey, now.millisecondsSinceEpoch);
      if (last == null || !mounted) return;
      final away = now.difference(DateTime.fromMillisecondsSinceEpoch(last));
      if (away >= welcomeBackAfter) setState(() => _welcomeAway = away);
    } catch (e) {
      debugPrint('away: $e');
    }
  }

  Future<void> _stillHere() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_lastHereKey, clock().millisecondsSinceEpoch);
    } catch (e) {
      debugPrint('here: $e');
    }
  }

  /// What's new, for the welcome back: DMs, channels and the servers with
  /// the most of them first.
  NewSince get _newSince {
    final list = _list;
    if (list == null) return (dms: 0, channels: 0, mentions: 0, servers: const []);
    var channels = 0;
    final servers = <(String, int)>[];
    for (final s in list.servers) {
      final n = [
        ...s.channels,
        ...s.categories.expand((c) => c.channels),
      ].where((ch) => isUnread(ch.joined, ch.unread, ch.notify)).length;
      if (n == 0) continue;
      channels += n;
      servers.add((s.name ?? 'a server', n));
    }
    channels += list.orphans.where((r) => isUnread(true, r.unread, r.notify)).length;
    servers.sort((a, b) => b.$2.compareTo(a.$2));
    return (
      dms: list.directMessages.where((r) => isUnread(true, r.unread, r.notify)).length,
      channels: channels,
      mentions: _unreadMentions,
      servers: [for (final (name, _) in servers) name],
    );
  }

  void _openCatchUp() {
    _welcomeAway = null;
    _openRoom(_OpenRoom.unreads());
  }

  late final AppLifecycleListener _lifecycle;

  late final _notify = NotifyActions(
    setLevel: (room, level) => _try(() => widget.client.setNotifyLevel(roomId: room, level: level)),
    markRead: (room) => _try(() => widget.client.markRead(roomId: room)),
    markUnread: (room) => _try(() => widget.client.markUnread(roomId: room)),
    setServerLevel: (space, level) => _try(() => widget.client.setServerNotifyLevel(spaceId: space, level: level)),
    markServerRead: (space) => _try(() => widget.client.markServerRead(spaceId: space)),
    inDms: (room) {
      final list = _list;
      if (list == null || !list.appChats.any((c) => c.roomId == room)) return null;
      return list.directMessages.any((dm) => dm.roomId == room);
    },
    showInDms: (room, shown) => _try(() => widget.client.showAppChatInDms(roomId: room, shown: shown)),
    linkPreviews: (room, name) => _try(() => _chooseLinkPreviews(room, name)),
    background: (room, name) => editBackground(
      context,
      roomId: room,
      roomName: name,
      everyone: false,
      calls: BackgroundCalls.of(widget.client),
    ),
    cadence: _cadence,
    setCadence: (id, server, cadence) => _try(() async {
      await widget.client.setCadence(target: id, server: server, cadence: cadence);
      await _loadCadence();
    }),
  );

  /// How often conversations alert, as chosen; see [NotifyActions.cadence].
  final _cadence = ValueNotifier<CadenceSettings?>(null);

  Future<void> _loadCadence() async {
    try {
      _cadence.value = await widget.client.cadenceSettings();
    } catch (e) {
      debugPrint('cadence: $e');
    }
  }

  /// Asks whether to preview links in [room], and has open timelines follow.
  Future<void> _chooseLinkPreviews(String room, String name) async {
    final current = await widget.client.ownLinkPreviews(roomId: room);
    if (!mounted) return;
    final picked = await showDialog<PreviewChoice>(
      context: context,
      builder: (_) => LinkPreviewChoiceDialog(room: name, current: current),
    );
    if (picked == null) return;
    await widget.client.setOwnLinkPreviews(
      roomId: room,
      enabled: switch (picked) {
        PreviewDefault() => null,
        PreviewOn() => true,
        PreviewOff() => false,
      },
    );
    privacyVersion.value++;
  }

  Future<void> _try(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      _toast(errorText(e));
    }
  }

  Security? _security;

  /// Asked this run already: the security's watched, and comes again.
  bool _recoveryOffered = false;

  /// Signed up, or in to an account with no recovery key: it's offered by
  /// itself, once per account, rather than only by the banner, so nobody
  /// finds out there was one after they've lost their only device.
  Future<void> _offerRecovery(Security security) async {
    if (_recoveryOffered || security.recovery != Recovery.disabled || !security.verified) return;
    _recoveryOffered = true;
    final key = 'recovery.offered.${widget.client.userId()}';
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(key) ?? false) return;
    await prefs.setBool(key, true);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => RecoveryDialog(client: widget.client, firstTime: true),
    );
  }

  Profile? _profile;

  /// Our profile card, for the status in the user panel.
  UserCard? _card;

  /// What all our devices say we're playing, and what of it the line under
  /// our name shows.
  List<PlayingNow> _playing = const [];
  ActivityChoices _activityChoices = const ActivityChoices();
  StreamSubscription<List<PlayingNow>>? _playingSub;
  StreamSubscription<String>? _activityChoicesSub;
  late final PresenceStore _presence = PresenceStore(widget.client);
  late final ProfileStore _profiles = ProfileStore(widget.client);
  late final RecentEmojiStore _recentEmoji = RecentEmojiStore.client(widget.client);
  late final SavedMessages _saved = SavedMessages.of(widget.client, onRemind: _remind);
  late final FavouriteGifs _favouriteGifs = FavouriteGifs.of(widget.client);
  late final UserTagStore _userTags = UserTagStore.of(widget.client);
  late final Voice _voice = Voice(
    RustVoiceBackend(widget.client),
    ownId: widget.client.userId() ?? '',
    platform: Platform.isAndroid
        ? AndroidCallPlatform()
        : Platform.isIOS
        ? IOSCallPlatform()
        : isSailfish
        ? SailfishCallPlatform()
        : null,
    shortcut: Platform.isLinux ? PortalGlobalShortcut() : null,
    anyAppKey: Platform.isWindows ? AnyAppKey() : null,
    ink: RustInkBackend(widget.client),
    watchBackend: RustWatchBackend(widget.client),
    watchPlayer: () => MediaKitWatchPlayer(
      _media,
      jellyfin: (source) => widget.client.jellyfinStream(serverId: source.serverId, item: source.item),
    ),
  );

  /// Our status says when we're in a meeting, by our calendar.
  late final MeetingStatus _meetings = MeetingStatus(widget.client);
  late final SuperReactions _supers = SuperReactions(widget.client.userId() ?? '');
  StreamSubscription<SuperReaction>? _superSub;
  StreamSubscription<SessionVerification>? _verificationSub;

  /// Requests between our own sessions shown in a dialog now, by flow.
  final _selfVerifying = <String>{};
  StreamSubscription<List<NewSession>>? _newSessionsSub;
  List<NewSession> _newSessions = const [];
  StreamSubscription<List<Handoff>>? _handoffSub;
  List<Handoff> _handoffs = const [];
  StreamSubscription<List<HistoryAsk>>? _historyAskSub;
  List<HistoryAsk> _historyAsks = const [];
  ServerList? _list;
  late final _media = MediaCache(widget.media ?? ClientMediaLoader(widget.client));
  late final _transcripts = Transcripts(ClientTranscripts(widget.client));
  late final _openedOnce = OpenedOnce(ClientOpenedOnce(widget.client));
  SyncStatus _sync = const SyncStatus.running();

  /// Brief drops come back by themselves; only say so once one lasts.
  static const _reconnectingGrace = Duration(seconds: 5);
  Timer? _reconnectingTimer;
  bool _showReconnecting = false;

  /// Selected server, or null for home (DMs and loose rooms).
  String? _serverId;
  _OpenRoom? _room;

  /// The server holds other keys for this session than it has.
  bool _keysChanged = false;

  /// An invite shown in the conversation pane instead of a room.
  String? _inviteId;

  Invite? get _invite {
    for (final i in _list?.invites ?? const <Invite>[]) {
      if (i.roomId == _inviteId) return i;
    }
    return null;
  }

  /// On mobile: whether the conversation is showing instead of the sidebar.
  bool _mobileChat = false;

  /// Rooms and servers visited lately, newest first, for the quick switcher.
  var _recent = <String>[];
  static const _maxRecent = 20;
  bool _switcherOpen = false;

  /// Stops links and shares from other apps coming here.
  VoidCallback? _stopIncoming;

  /// Those that came before the room list, to open once it has.
  final _incomingWaiting = <Incoming>[];

  /// Servers grouped on the rail, as the account keeps them.
  ServerFolders? _folders;
  ChatFolders? _chatFolders;
  OwnGroups? _ownGroups;

  /// The threads we follow, listed under their channels.
  FollowedThreads? _followed;

  /// A thread to open in the room already open, from the channel list.
  final _threadRequests = ValueNotifier<ThreadRequest?>(null);
  final _shownThread = ValueNotifier<ShownThread?>(null);
  static final _noFolders = ValueNotifier(const <ServerFolder>[]);

  /// The server takes streams from OBS into calls (going live).
  bool _canGoLive = false;
  bool _canMakeCallLinks = false;

  /// The other accounts signed in here: their mentions count on the app's
  /// badge too.
  int get _othersMentions => widget.accounts?.othersMentions ?? 0;

  /// The phone woke to check (Sailfish): sync asks the server afresh.
  void _wakeSync() => widget.client.wakeSync();

  @override
  void didUpdateWidget(HomeScreen old) {
    super.didUpdateWidget(old);
    final list = _list;
    if (old.accounts?.othersMentions != _othersMentions && list != null) {
      _showBadge();
      _showTray();
    }
  }

  @override
  void initState() {
    super.initState();
    sailfishWakers.add(_wakeSync);
    RoomWindows.instance.opener = _openInWindow;
    _spokenSub = widget.client.watchSpoken().listen(
      (m) => ReadAloud.instance.heard(m, open: _room?.roomId == m.roomId),
      onError: (Object e) => debugPrint('read aloud: $e'),
    );
    _meetings.start();
    _upcomingTick = Timer.periodic(const Duration(minutes: 1), (_) => _checkUpcoming());
    // Linked roles: a few minutes in (once the servers are known), then every few hours.
    _linkedRolesSoon = Timer(const Duration(minutes: 3), _applyLinkedRoles);
    _linkedRolesTick = Timer.periodic(const Duration(hours: 4), (_) => _applyLinkedRoles());
    _pickedRolesTick = Timer.periodic(const Duration(minutes: 2), (_) => _applyPickedRoles());
    EmojiGlyph.warmUp();
    loadSkinTone();
    // The server's limits, said as its own where they're met.
    unawaited(Future.sync(() => learnServerLimits(widget.client)).catchError((Object e) => debugPrint('limits: $e')));
    // Verifying offers to scan the other side's code where there's a camera.
    unawaited(
      // Future.sync: where it can't even ask (tests), it just can't scan.
      Future.sync(_voice.cameras)
          .then((cameras) => setCanScanQr(can: cameras.isNotEmpty))
          .catchError((Object e) => debugPrint('cameras: $e')),
    );
    // Future.sync: a client that can't say (throwing at once) just can't.
    Future.sync(widget.client.canGoLive).then((can) {
      if (can && mounted) setState(() => _canGoLive = true);
    }, onError: (Object e) => debugPrint('going live: $e'));
    Future.sync(widget.client.canMakeCallLinks).then((can) {
      if (can && mounted) setState(() => _canMakeCallLinks = true);
    }, onError: (Object e) => debugPrint('call links: $e'));
    _serverId = widget.initialServer;
    // Signed in with a Discord person's link: their server, theirs now.
    if (pendingDiscordClaim.value case final code?) {
      pendingDiscordClaim.value = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _claimDiscordLink(code));
    }
    // Signed in with an invite link: the server it's for.
    if (pendingInviteLink.value case final link?) {
      pendingInviteLink.value = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _useInviteLink(link));
    }
    try {
      _folders = ServerFolders(ClientAccountSettings(widget.client, ServerFolders.kind));
    } catch (e) {
      debugPrint('server folders: $e');
    }
    try {
      _chatFolders = ChatFolders(ClientAccountSettings(widget.client, ChatFolders.kind));
    } catch (e) {
      debugPrint('chat folders: $e');
    }
    try {
      _ownGroups = OwnGroups(ClientAccountSettings(widget.client, OwnGroups.kind));
    } catch (e) {
      debugPrint('channel groups: $e');
    }
    try {
      _followed = FollowedThreads(widget.client, ClientAccountSettings(widget.client, FollowedThreads.kind));
    } catch (e) {
      debugPrint('followed threads: $e');
    }
    try {
      _playingSub = widget.client.watchPlaying().listen((playing) {
        if (mounted) setState(() => _playing = playing);
      }, onError: (Object e) => debugPrint('playing: $e'));
      _activityChoicesSub = widget.client.watchAccountSettings(kind: activitySettingsKind).listen((json) {
        final choices = ActivityChoices.of(json);
        if (mounted && choices != _activityChoices) setState(() => _activityChoices = choices);
      }, onError: (Object e) => debugPrint('activity settings: $e'));
    } catch (e) {
      debugPrint('playing: $e');
    }
    try {
      _superSub = widget.client.watchSuperReactions().listen(_supers.add);
      unawaited(loadMergedDms());
      mergedDms.addListener(_mergedChanged);
      _newSessionsSub = widget.client.watchNewSessions().listen((sessions) {
        if (mounted) setState(() => _newSessions = sessions);
      });
      _handoffSub = widget.client.watchHandoffs().listen((handoffs) {
        if (mounted) setState(() => _handoffs = handoffs);
      });
      blocking.attach(widget.client);
      vips.attach(widget.client);
      unawaited(_loadCadence());
      _historyAskSub = widget.client.watchHistoryAsks().listen((asks) {
        if (mounted) setState(() => _historyAsks = asks);
      });
      // Keys made anew under this session's ID: it has to sign in again.
      widget.client.keysChanged().then((changed) {
        if (changed && mounted) setState(() => _keysChanged = true);
      }, onError: (Object e) => debugPrint('keys changed: $e'));
      // Another of our sessions asking to be verified.
      _verificationSub = widget.client.watchVerificationRequests().listen((request) {
        if (!mounted) return;
        // Someone else: to one side, so the chat stays usable meanwhile.
        if (!request.isSelfVerification()) {
          final who = request.otherUser();
          verificationDock.show(
            flow: Future.value(RustVerificationFlow(request)),
            other: displayName(who, _profiles.of(who)?.displayName),
            id: request.flowId(),
            userId: who,
          );
          return;
        }
        // The same request heard again isn't a second dialog.
        final flowId = request.flowId();
        if (!_selfVerifying.add(flowId)) return;
        showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => EmojiVerificationDialog(
            flow: Future.value(RustVerificationFlow(request)),
            canVouch: widget.client.canVouch(),
          ),
        ).whenComplete(() => _selfVerifying.remove(flowId));
      });
    } catch (e) {
      // Clients without them, such as in tests, just never say.
      debugPrint('super reactions, verification and new sign-ins: $e');
    }
    _serversSub = widget.client.watchServers().listen((list) {
      setState(() => _list = list);
      _threadsOfRead();
      _acceptAnswers(list.invites);
      _showBadge();
      _showTray();
      _desktop?.rooms(desktopRooms(list));
      _presence.follow(#dms, [
        for (final dm in list.directMessages)
          if (dm.dmPartner case final partner? when !isGroupDm(dm)) partner,
      ]);
      _openInitialRoom();
      _openLaunchRoom();
      _openJoined();
      _restorePlace();
      _restoreWindows();
      _startEventReminders();
      _clearReadNotifications();
      _takeWaitingIncoming();
      unawaited(_updateShareTargets());
    });
    _stopIncoming = IncomingHub.instance.listen(_onIncoming);
    ShareAccounts.off.addListener(_shareAccountsChanged);
    _presence
      ..addListener(_showTray)
      ..addListener(_presenceChanged);
    Tray.instance?.onBusy = (busy) => _presence.setStatus(busy ? PresenceStatus.busy : PresenceStatus.online);
    Tray.instance?.onMute = _voice.setMuted;
    Tray.instance?.onDeafen = _voice.setDeafened;
    AppWindow.onThumbButton = (button) => switch (button) {
      TaskbarButtons.mute => _voice.setMuted(!_voice.muted),
      TaskbarButtons.deafen => _voice.setDeafened(!_voice.deafened),
      TaskbarButtons.leave => unawaited(_voice.leave()),
      _ => null,
    };
    _voice.addListener(_showTray);
    _voice.addListener(_syncRings);
    _voice.addListener(_followScreenShare);
    _showTray();
    _showWhatsNew();
    _announce();
    if (UpdateCheck.supported) {
      _checkForUpdates();
      // Open for days, it still hears of one; the check itself is daily.
      _updateTimer = Timer.periodic(const Duration(hours: 6), (_) => _checkForUpdates());
    }
    _loadPlace();
    HardwareKeyboard.instance.addHandler(_shortcut);
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _foreground = state == AppLifecycleState.resumed;
        _syncRings();
      },
      // Phones may stop the app any time once it's out of sight.
      onHide: () {
        _savePositionsNow();
        _hidden = true;
        _setAway();
        unawaited(_stillHere());
      },
      onShow: () {
        _hidden = false;
        _setAway();
        unawaited(_checkAway());
        // Paused, resumed or busy from another device meanwhile.
        unawaited(_presence.reload());
      },
      // The connection usually dropped while away; don't sit out the wait.
      onResume: () {
        if (_sync is SyncStatus_Reconnecting) widget.client.retrySyncNow();
      },
    );
    _idle = InputIdle(onChange: (_) => _setAway());
    unawaited(_checkAway());
    // Killed rather than closed, the app still knows roughly when it was last used.
    _hereTimer = Timer.periodic(const Duration(minutes: 2), (_) {
      if (_foreground) unawaited(_stillHere());
    });
    _startNotifications();
    // Drafts follow us to our other devices, through this account.
    composerDrafts.sync = RustDraftSync(widget.client);
    readingPositions.sync = RustReadingSync(widget.client);
    _securitySub = widget.client.watchSecurity().listen((s) {
      setState(() => _security = s);
      unawaited(_offerRecovery(s));
    });
    _syncSub = widget.client.startSync().listen((status) {
      setState(() => _sync = status);
      if (status is! SyncStatus_Reconnecting) {
        _reconnectingTimer?.cancel();
        _reconnectingTimer = null;
        if (_showReconnecting) setState(() => _showReconnecting = false);
      } else {
        _reconnectingTimer ??= Timer(_reconnectingGrace, () => setState(() => _showReconnecting = true));
      }
      // Tokens may have rotated during sync; keep the keychain copy current.
      widget.onSessionChanged();
    });
    _loadProfile();
  }

  Future<void> _pauseNotifications(DateTime? until) async {
    try {
      await _presence.pause(until);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(errorText(e))));
      }
    }
  }

  /// Online shows as idle while the app is out of sight, or after a while
  /// without anyone using it.
  void _setAway() =>
      widget.client.setAway(away: _hidden || _idle.idle || _locked).catchError((Object e) => debugPrint('away: $e'));
  var _hidden = false;
  Timer? _statusEnds;
  final _badge = UnreadBadge();

  /// Our API for the desktop's scripts and shortcuts, on computers.
  late final DesktopApi? _desktop = desktopSupported ? DesktopApi(_HomeDesktop(this)) : null;

  /// The rings told of to the desktop's scripts.
  Set<String> _ringsTold = const {};

  /// The phone's calls, as chosen in Settings → Desktop.
  late final _phoneCalls = PhoneCalls(
    inCall: () => _voice.roomId != null,
    muted: () => _voice.muted,
    deafened: () => _voice.deafened,
    setMuted: _voice.setMuted,
    setDeafened: _voice.setDeafened,
    setStatus: _phoneStatus,
  );

  /// "On the phone", set and cleared one after the other.
  Future<void> _phoneStatusWork = Future.value();
  bool _phoneStatusSet = false;

  /// Ours following the desktop's Do Not Disturb.
  late final _quiet = QuietFollower(status: () => _presence.status, setStatus: _presence.setStatus);

  /// The screen's locked: idle at once, as chosen.
  bool _locked = false;
  late final InputIdle _idle;

  Future<void> _loadProfile() async {
    try {
      final profile = await widget.client.profile();
      if (mounted) setState(() => _profile = profile);
      final me = widget.client.userId();
      if (me == null) return;
      final card = await widget.client.userCard(userId: me);
      if (mounted) setState(() => _card = card);
      _statusEnds?.cancel();
      if (card.status?.expiresTs case final ends?) {
        // Gone once its time is up; the core clears it on the server.
        final left = DateTime.fromMillisecondsSinceEpoch(ends.toInt()).difference(clock());
        _statusEnds = Timer(left + const Duration(seconds: 1), _loadProfile);
      }
      _profiles.put(card);
    } catch (e) {
      debugPrint('profile: $e');
    }
  }

  Future<void> _editProfile() async {
    await Navigator.of(context)
        .push(mediaRoute<void>(context, cache: _media, (_) => ProfileEditor(client: widget.client)));
    _loadProfile();
  }

  /// The custom status box; [from] is the user panel's.
  Future<void> _setStatus(BuildContext from) async {
    await showStatusDialog(
      from,
      current: _card?.status,
      save: (status) => widget.client.editProfile(edit: ProfileEdit.status(status)),
      onMessages: ClientAccountSettings(widget.client, messageStatusKind),
    );
    _loadProfile();
  }

  /// Bumped after managing emoji, so the open room reloads its packs.
  int _packsVersion = 0;

  /// Bumped after changing roles, so the open room reloads its members.
  int _membersVersion = 0;

  Future<void> _manageEmoji(EmojiSource source) async {
    await Navigator.of(context).push(
      mediaRoute<void>(
        context,
        cache: _media,
        (_) => EmojiManager(client: widget.client, source: source),
      ),
    );
    if (mounted) setState(() => _packsVersion++);
  }

  /// [from] is under the media cache and presence, which HomeScreen's own
  /// context is above: the card takes its pictures from there.
  void _showOwnProfile(BuildContext from, Offset at) {
    final me = widget.client.userId();
    if (me == null) return;
    showProfileCard(
      from,
      client: widget.client,
      user: (userId: me, name: _profile?.displayName, avatarUrl: _profile?.avatarUrl, role: null),
      at: at,
      onEdit: _editProfile,
      onSetStatus: () => _setStatus(from),
    );
  }

  bool _initialOpened = false;

  /// Where the user was last time, until it's been put back.
  Place? _lastPlace;
  bool _placeLoaded = false;

  /// Done restoring (or nothing to restore): from now on, moves are saved.
  bool _placeSettled = false;

  /// Rooms arrive a few at a time; stop waiting for the last one after a while.
  Timer? _placeGiveUp;
  Place? _savedPlace;
  Timer? _positionsTimer;

  Future<void> _loadPlace() async {
    final store = widget.places;
    if (store == null) {
      _placeSettled = true;
      return;
    }
    readingPositions.restore(await store.loadPositions());
    final recent = await store.loadRecent();
    // Anything visited while loading comes first.
    _recent = [..._recent, ...recent.where((id) => !_recent.contains(id))].take(_maxRecent).toList();
    unawaited(_updateShareTargets());
    readingPositions.addListener(_positionsChanged);
    final place = await store.load();
    if (!mounted) return;
    _lastPlace = place;
    _savedPlace = place;
    _placeLoaded = true;
    _restorePlace();
  }

  void _settlePlace() {
    _placeSettled = true;
    _placeGiveUp?.cancel();
  }

  /// Opens where the user was last time, once the server list has it.
  void _restorePlace() {
    final list = _list;
    if (_placeSettled || !_placeLoaded || list == null) return;
    final place = _lastPlace;
    // Nothing to go back to, or something else (a notification) opened first.
    // A notification's room the list hasn't brought yet goes first.
    if (_launchTarget != null) return;
    if (place == null || _room != null || _inviteId != null) {
      _settlePlace();
      return;
    }
    if (_placeGiveUp == null) debugPrint('place: going back to where we were');
    _placeGiveUp ??= Timer(const Duration(seconds: 15), _settlePlace);
    final server = place.server;
    if (server != null) {
      if (!list.servers.any((s) => s.spaceId == server)) return;
      if (_serverId != server) setState(() => _serverId = server);
    }
    switch (place.view) {
      case PlaceView.mentions:
        _openRoom(_OpenRoom.mentions(server ?? _allMentions));
      case PlaceView.unreads when server == null:
        _openRoom(_OpenRoom.unreads());
      case PlaceView.guide when server != null:
        _openRoom(_OpenRoom.guide(server));
      case PlaceView.events when server != null:
        _openRoom(_OpenRoom.events(server));
      case PlaceView.activity when server != null:
        _openRoom(
          _OpenRoom(roomId: server, name: context.l.activity, kind: TimelineKind.serverActivity, serverId: server),
        );
      case PlaceView.room when place.room != null:
        if (!_knowsRoom(place.room!)) return;
        _openRoomById(place.room!);
      case _:
    }
    if (!place.chat) setState(() => _mobileChat = false);
    _settlePlace();
  }

  /// Whether [roomId] is a joined channel, DM or loose room in the list.
  bool _knowsRoom(String roomId) {
    final list = _list;
    if (list == null) return false;
    return [
          for (final s in list.servers) ...[...s.channels, ...s.categories.expand((c) => c.channels)],
        ].any((ch) => ch.roomId == roomId && ch.joined) ||
        [...list.directMessages, ...list.closedDirectMessages, ...list.orphans].any((r) => r.roomId == roomId);
  }

  /// Where the user is now; null while an invite is showing.
  Place? get _place {
    if (_inviteId != null) return null;
    final room = _room;
    final view = switch (room) {
      _OpenRoom(mentions: true) => PlaceView.mentions,
      _OpenRoom(unreads: true) => PlaceView.unreads,
      _OpenRoom(guide: true) => PlaceView.guide,
      _OpenRoom(events: true) => PlaceView.events,
      _OpenRoom(kind: TimelineKind.serverActivity) => PlaceView.activity,
      _ => PlaceView.room,
    };
    return (
      server: _serverId,
      room: view == PlaceView.room ? room?.roomId : null,
      view: view,
      chat: _mobileChat && room != null,
    );
  }

  /// Saves where the user is, if it's moved since last time.
  void _savePlace() {
    final store = widget.places;
    final place = _place;
    if (store == null || !_placeSettled || place == null || place == _savedPlace) return;
    _savedPlace = place;
    store.save(place).catchError((Object e) => debugPrint('save place: $e'));
  }

  void _positionsChanged() {
    _positionsTimer?.cancel();
    _positionsTimer = Timer(const Duration(seconds: 2), _savePositionsNow);
  }

  void _savePositionsNow() {
    _positionsTimer?.cancel();
    _positionsTimer = null;
    widget.places
        ?.savePositions(readingPositions.all)
        .catchError((Object e) => debugPrint('save reading positions: $e'));
  }

  void _openInitialRoom() {
    final id = widget.initialRoom;
    if (_initialOpened || id == null) return;
    _initialOpened = true;
    _openRoomById(id);
  }

  Future<void> _startNotifications() async {
    final create = widget.notifications;
    if (create == null) return;
    unawaited(resumeDelivery().catchError((Object e) => debugPrint('background delivery: $e')));
    final notifier = await create(
      onOpen: _openTapped,
      onMarkRead: (t) => _try(() => widget.client.markRead(roomId: t.room)),
      onReply: (t, text) => _try(() => answerNotification(widget.client, t, replyAction, text)),
      onRing: _onRing,
    );
    if (notifier == null || !mounted) return;
    _notifier = notifier;
    _notificationSub = widget.client.watchNotifications().listen(_onNotification);
    _catchingUpSub = widget.client.watchCatchingUp().listen(notifier.catchingUp);
    // Shown by a background check while the app was closed.
    (await notifier.showing()).forEach(_notified.shown);
    // Unless one was tapped since, while this was being asked.
    final launched = await notifier.launchTarget();
    _launchTarget ??= launched;
    final launchRing = await notifier.launchRing();
    // Which notification started us, if one did: a tap that should have
    // opened its room can be told from the log.
    if (launched case final t?) {
      debugPrint('notifications: launched by ${t.room} (event ${t.event != null}, thread ${t.thread != null})');
    }
    // Rings put up while Miscord was closed ring on in here, with the
    // incoming call's Accept and Decline.
    for (final call in await notifier.ringing()) {
      if (call.roomId == launchRing?.call.roomId) continue;
      unawaited(notifier.stopRinging(call.roomId));
      _try(() async => widget.client.restoreRing(call: call));
    }
    if (launchRing != null) _onRing(launchRing);
    _openLaunchRoom();
    _clearReadNotifications();
  }

  /// The room whose notification launched the app, opened once the server
  /// list has arrived.
  NotificationTarget? _launchTarget;

  /// The call a ring's Accept answered, and whether it was a video call,
  /// joined once the server list has arrived.
  ({String roomId, bool video})? _launchAnswer;

  void _openLaunchRoom() {
    if (_list == null) return;
    if (_launchAnswer case final answer?) {
      _launchAnswer = null;
      _launchTarget = null;
      _answer(answer.roomId, video: answer.video);
      return;
    }
    final target = _launchTarget;
    if (target == null) return;
    // The list comes in before all its rooms sometimes: the room's waited
    // for a while, as the last place is, rather than dropped for it.
    if (target.room != summaryRoom && !_canOpen(target.room) && !(_launchGaveUp?.isActive == false)) {
      _launchGaveUp ??= Timer(const Duration(seconds: 15), () {
        if (!mounted) return;
        debugPrint('notifications: ${target.room} never came, giving up');
        _openLaunchRoom();
        _restorePlace();
      });
      return;
    }
    _launchGaveUp?.cancel();
    _launchGaveUp = null;
    _launchTarget = null;
    _openTarget(target);
  }

  /// Gives up waiting for a notification's room to come in the list.
  Timer? _launchGaveUp;

  /// Whether the list has [roomId], as a channel, DM, room, server or invite.
  bool _canOpen(String roomId) =>
      _knowsRoom(roomId) || _serverById(roomId) != null || (_list?.invites.any((i) => i.roomId == roomId) ?? false);

  /// A notification was tapped: its room opens once the list has it.
  void _openTapped(NotificationTarget t) {
    // Over whatever was open, such as settings or someone's profile, as a
    // link from another app is: otherwise the room opens beneath it, and
    // what shows is where we were.
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    _launchGaveUp?.cancel();
    _launchGaveUp = null;
    _launchTarget = t;
    _openLaunchRoom();
  }

  /// A ring's notification, put up while Miscord was closed: Accept joins
  /// the call, Decline tells the caller, and a tap rings on in here.
  void _onRing(RingResponse response) {
    final call = response.call;
    _ringShown.remove(call.roomId);
    unawaited(_notifier?.stopRinging(call.roomId));
    if (response.action != RingAction.decline && (Platform.isLinux || Platform.isWindows)) {
      unawaited(AppWindow.show(SystemNotifier.takeActivationToken()));
    }
    switch (response.action) {
      case RingAction.answer:
        _launchAnswer = (roomId: call.roomId, video: call.video);
      case RingAction.decline:
        if (call.eventId case final eventId?) {
          _try(() => widget.client.declineRing(roomId: call.roomId, eventId: eventId));
        }
        return;
      case RingAction.open:
        _try(() async => widget.client.restoreRing(call: call));
        _launchTarget = (room: call.roomId, event: null, thread: null);
    }
    _openLaunchRoom();
  }

  Future<void> _onNotification(MessageNotification n) async {
    if (isSailfish) {
      debugPrint(
        'notification for ${n.isDirect ? 'a DM' : 'a room'}: foreground=$_foreground here=${_room?.roomId == n.roomId} quiet=${_presence.quiet} notifier=${_notifier != null}',
      );
    }
    if (n.highlight || n.isDirect) {
      // Who and where, never what: the desktop's scripts get no messages.
      _desktop?.event(n.highlight ? 'mention' : 'dm', {
        'room': n.roomId,
        'name': n.roomName ?? '',
        'from': n.senderId,
        'from_name': n.senderName,
      });
    }
    // Already looking at it.
    if (_foreground && _room?.roomId == n.roomId) return;
    // Do Not Disturb or paused: nothing pops up, as on Discord; it still
    // counts. VIPs get through.
    if (_presence.quiet && n.vip != true) return;
    final notifier = _notifier;
    if (notifier == null) return;
    Uint8List? avatar;
    // Android's conversations and desktop notifications show who wrote.
    if (n.senderAvatar case final mxc?
        when defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.linux ||
            defaultTargetPlatform == TargetPlatform.windows) {
      try {
        avatar = await _media.loader.thumbnail(mxc, 96);
      } catch (_) {}
    }
    _notified.shown(n.roomId);
    final place = _placeOf(n.roomId);
    await notifier.show(
      n,
      place,
      avatar: avatar,
      picture: await conversationPicture(n, place, (mxc) => _media.loader.thumbnail(mxc, 192)),
    );
  }

  /// Reminders of the events we answered, once there are servers to look in.
  EventReminders? _eventReminders;

  void _startEventReminders() {
    if (_eventReminders != null || widget.notifications == null) return;
    final me = widget.client.userId();
    final reminders = _eventReminders = EventReminders(
      servers: () => [for (final s in _list?.servers ?? const <Server>[]) s.spaceId],
      events: (id) async => (await widget.client.serverEvents(serverId: id, all: false)).events,
      mine: (server, id) async => (await widget.client.serverEventRsvps(
        serverId: server,
        id: id,
      )).where((r) => r.userId == me).firstOrNull?.going,
      remind: _remindOfEvent,
      schedule: _scheduleReminders,
    );
    unawaited(reminders.start());
  }

  /// An event we're going to or interested in is about to start.
  void _remindOfEvent(DueEvent due) {
    final notifier = _notifier;
    if (notifier == null || _presence.quiet) return;
    final server = _serverById(due.serverId);
    unawaited(notifier.show(_reminderOf(due, clock()), (channel: null, server: server?.name)));
  }

  /// [due]'s reminder, as given at [at].
  MessageNotification _reminderOf(DueEvent due, DateTime at) => eventReminder(due, at, _serverById(due.serverId));

  /// Hands the reminders of [coming] events to the system, but for those
  /// due while notifications are off here: Do Not Disturb, a pause, or
  /// quiet hours. Done again when those change.
  Future<bool> _scheduleReminders(List<DueEvent> coming) async {
    final notifier = _notifier;
    if (notifier == null) return false;
    final quietHours = await QuietHours.load();
    final paused = _presence.pausedUntil;
    final busy = _presence.status == PresenceStatus.busy;
    return notifier.scheduleReminders([
      for (final d in coming)
        if (reminderTime(d) case final at
            when !busy && !(paused != null && at.isBefore(paused)) && !quietHours.covers(at))
          (key: '${d.serverId} ${d.event.id} ${d.event.startMs}', at: at, n: _reminderOf(d, at)),
    ]);
  }

  /// Do Not Disturb and the pause as reminders were last scheduled with.
  (PresenceStatus, DateTime?)? _scheduledWith;

  void _presenceChanged() {
    final now = (
      _presence.status == PresenceStatus.busy ? PresenceStatus.busy : PresenceStatus.online,
      _presence.pausedUntil,
    );
    if (_scheduledWith == now) return;
    final first = _scheduledWith == null;
    _scheduledWith = now;
    if (!first) unawaited(_eventReminders?.check());
  }

  /// Each server's events as last loaded, and when, for its Events row:
  /// counted against the time as it's shown, so ended ones drop off.
  final _upcoming = <String, ({List<ServerEvent> events, DateTime at})>{};

  /// Loaded again after this long, for events made, changed or cancelled
  /// elsewhere.
  static const _upcomingFresh = Duration(minutes: 5);

  /// Checks the open server's Events row each minute.
  Timer? _upcomingTick;
  Timer? _linkedRolesSoon;
  Timer? _linkedRolesTick;
  Timer? _pickedRolesTick;

  /// Gives pickable roles to whoever picked them, and takes them from
  /// whoever dropped them, in servers whose roles we may change.
  Future<void> _applyPickedRoles() async {
    try {
      final changed = await widget.client.applyPickedRoles();
      if (changed > 0) debugPrint('picked roles: $changed given or taken');
    } catch (e) {
      debugPrint('picked roles: $e');
    }
  }

  /// Gives and takes the linked roles of servers whose roles we may change,
  /// unless checking Connections is turned off (it asks their sites).
  Future<void> _applyLinkedRoles() async {
    if (!linkChecksEnabled.value) return;
    try {
      final changed = await widget.client.applyLinkedRoles();
      if (changed > 0) debugPrint('linked roles: $changed given or taken');
    } catch (e) {
      debugPrint('linked roles: $e');
    }
  }

  /// What the open server's Events row last showed.
  ({int count, bool live})? _upcomingShown;

  Future<void> _loadUpcoming(String serverId) async {
    try {
      final events = await widget.client.serverEvents(serverId: serverId, all: false);
      _gotUpcoming(serverId, events.events);
    } catch (e) {
      debugPrint('events of $serverId: $e');
    }
  }

  void _gotUpcoming(String serverId, List<ServerEvent> events) {
    if (mounted) setState(() => _upcoming[serverId] = (events: events, at: clock()));
  }

  /// Each minute: the open server's events loaded again once they're old,
  /// or its row shown again if one has started or ended.
  void _checkUpcoming() {
    final id = _server?.spaceId;
    final loaded = id == null ? null : _upcoming[id];
    if (id == null || loaded == null) return;
    final now = clock();
    if (now.difference(loaded.at) >= _upcomingFresh) {
      unawaited(_loadUpcoming(id));
    } else if (upcomingOf(loaded.events, now) != _upcomingShown) {
      setState(() {});
    }
  }

  /// The channel and server names for a room's notification.
  RoomPlace _placeOf(String roomId) => placeIn(_list, roomId);

  /// Calls ringing whose desktop notification is up.
  final _ringShown = <String>{};

  /// A desktop rings out loud whatever's in front, but with Miscord hidden
  /// or behind other windows there was nothing to answer from: a call
  /// notification with Accept and Decline while it isn't in front, gone
  /// when the ring is.
  void _syncRings() {
    if (!(Platform.isLinux || Platform.isWindows)) return;
    final notifier = _notifier;
    if (notifier == null) return;
    final now = {for (final r in _voice.rings) r.roomId: r};
    for (final room in _ringShown.difference(now.keys.toSet()).toList()) {
      _ringShown.remove(room);
      unawaited(notifier.stopRinging(room));
    }
    if (_foreground) return;
    for (final call in now.values) {
      if (_ringShown.add(call.roomId)) unawaited(_ringOnDesktop(notifier, call));
    }
  }

  Future<void> _ringOnDesktop(Notifier notifier, IncomingCall call) async {
    var name = call.caller;
    try {
      name = (await widget.client.userCard(userId: call.caller)).displayName ?? name;
    } catch (_) {}
    if (!mounted || !_ringShown.contains(call.roomId)) return;
    final channel = _placeOf(call.roomId).channel;
    // The app's own ringtone is already playing.
    await notifier.ring(call, name, place: channel == null ? null : '#$channel', quiet: true);
  }

  /// A saved message's reminder is due: a notification of it, which
  /// opens it.
  Future<void> _remind(SavedItem item) async {
    final notifier = _notifier;
    if (notifier == null) return;
    final found = await widget.client.describeMessages(
      ids: [MessageRef(roomId: item.roomId, eventId: item.eventId)],
    );
    final m = found.firstOrNull;
    await notifier.show(
      MessageNotification(
        roomId: item.roomId,
        eventId: item.eventId,
        senderId: m?.senderId ?? '',
        senderName: m == null ? words.reminder : 'Reminder: ${m.senderName}',
        senderAvatar: m?.senderAvatar,
        roomName: m?.roomName,
        isDirect: m?.isDirect ?? false,
        body: m?.body ?? words.aMessageYouSaved,
        highlight: true,
        invite: false,
        timestamp: BigInt.from(clock().millisecondsSinceEpoch),
        threadRoot: m?.threadRoot,
        serverName: m?.serverName,
      ),
      _placeOf(item.roomId),
    );
  }

  /// Where a saved message is, for its line in the saved list.
  String _savedMessagePlace(String roomId, MessageNotification? m) {
    final place = _placeOf(roomId);
    if (place.channel case final channel?) return '#$channel · ${place.server ?? ''}';
    return m?.roomName ?? _roomName(roomId) ?? 'A conversation';
  }

  /// Drops notifications for rooms read since, here or on another device.
  void _clearReadNotifications() {
    final notifier = _notifier;
    if (notifier == null || _notified.isEmpty) return;
    final list = _list;
    if (list == null) return;
    for (final room in _notified.read(roomsStillUnread(list))) {
      notifier.clear(room);
    }
  }

  /// Opens a room wherever it is: a server's channel, a DM, a loose room,
  /// or an invite to one.
  void _openRoomById(String roomId) {
    if (_openServerRoom(roomId)) return;
    for (final r in [...?_list?.directMessages, ...?_list?.closedDirectMessages, ...?_list?.orphans]) {
      if (r.roomId == roomId) {
        _openHomeRoom(r);
        return;
      }
    }
    for (final i in _list?.invites ?? const <Invite>[]) {
      if (i.roomId == roomId) {
        _showInvite(i);
        return;
      }
    }
  }

  /// A DM or loose room, shown under Home.
  void _openHomeRoom(RoomSummary r) {
    if (_wantsWindow && _openInWindow(r.roomId)) return;
    final closed = _list?.closedDirectMessages.any((d) => d.roomId == r.roomId) ?? false;
    // Opening a closed DM puts it back on the list.
    if (closed) _try(() => widget.client.reopenDm(roomId: r.roomId));
    final direct = closed || (_list?.directMessages.any((d) => d.roomId == r.roomId) ?? false);
    setState(() => _serverId = null);
    _openRoom(
      _OpenRoom(
        roomId: r.roomId,
        name: r.name ?? r.roomId,
        kind: TimelineKind.standalone,
        direct: direct,
        group: direct && isGroupDm(r),
        selfNote: direct && isNoteToSelf(r, widget.client.userId()),
      ),
    );
  }

  void _showInvite(Invite invite) {
    _settlePlace();
    setState(() {
      _serverId = null;
      _inviteId = invite.roomId;
      _room = null;
      _mobileChat = true;
    });
    _notified.gone(invite.roomId);
    _notifier?.clear(invite.roomId);
  }

  /// Invites to rooms we asked to join, being accepted.
  final _answered = <String>{};

  /// Accepts the invites that let us into rooms we asked to join.
  Future<void> _acceptAnswers(List<Invite> invites) async {
    for (final invite in invites) {
      if (_answered.contains(invite.roomId) || !await takeKnock(widget.client, invite.roomId) || !mounted) continue;
      _answered.add(invite.roomId);
      // Quietly, without leaving what's open: it shows up in the list.
      try {
        await widget.client.acceptInvite(roomId: invite.roomId);
        _toast(words.youveBeenLetInto(inviteName(invite)));
      } catch (e) {
        _toast(words.couldntJoin(inviteName(invite), errorText(e)));
      }
      _answered.remove(invite.roomId);
    }
  }

  Future<void> _acceptInvite(Invite invite) async {
    try {
      await widget.client.acceptInvite(roomId: invite.roomId);
    } catch (e) {
      _toast(words.couldntAcceptTheInvite(errorText(e)));
      return;
    }
    if (!mounted) return;
    if (invite.isServer) {
      setState(() {
        _serverId = invite.roomId;
        if (_inviteId == invite.roomId) {
          _inviteId = null;
          _mobileChat = false;
        }
      });
      return;
    }
    // Wherever it lands (a DM, a server's channel), open it now.
    if (_openServerRoom(invite.roomId)) return;
    setState(() => _serverId = null);
    _openRoom(
      _OpenRoom(
        roomId: invite.roomId,
        name: inviteName(invite),
        kind: TimelineKind.standalone,
        direct: invite.isDirect,
      ),
    );
  }

  Future<void> _declineInvite(Invite invite, {bool block = false}) async {
    try {
      await widget.client.declineInvite(roomId: invite.roomId, block: block);
    } catch (e) {
      _toast(words.couldntDeclineTheInvite(errorText(e)));
      return;
    }
    if (mounted && _inviteId == invite.roomId) {
      setState(() {
        _inviteId = null;
        _mobileChat = false;
      });
    }
  }

  Future<void> _reportInvite(Invite invite, String reason) async {
    try {
      await widget.client.reportInvite(roomId: invite.roomId, reason: reason);
    } catch (e) {
      _toast(words.couldntReportIt(errorText(e)));
      return;
    }
    _toast(words.reportedAndItsSenderBlocked);
    if (mounted && _inviteId == invite.roomId) {
      setState(() {
        _inviteId = null;
        _mobileChat = false;
      });
    }
  }

  Future<void> _newMessage() async {
    final started = await showNewMessageDialog(context, widget.client);
    if (started == null || !mounted) return;
    _openDm(started.roomId, started.name, group: started.group, selfNote: started.selfNote);
  }

  /// Opens a DM straight after creating or finding it; it may not be in
  /// the list until the next sync.
  void _openDm(String roomId, String name, {bool group = false, bool selfNote = false}) {
    for (final r in [...?_list?.directMessages, ...?_list?.closedDirectMessages]) {
      if (r.roomId == roomId) {
        _openHomeRoom(r);
        return;
      }
    }
    setState(() => _serverId = null);
    _openRoom(
      _OpenRoom(
        roomId: roomId,
        name: name,
        kind: TimelineKind.standalone,
        direct: true,
        group: group,
        selfNote: selfNote,
      ),
    );
  }

  late final _dmActions = DmActions(
    appChat: (roomId) => _list?.appChats.any((c) => c.roomId == roomId) ?? false,
    hideAppChat: (dm) => _try(() => widget.client.showAppChatInDms(roomId: dm.roomId, shown: false)),
    close: (dm) {
      _leaveIfOpen(dm.roomId);
      _try(() => widget.client.closeDm(roomId: dm.roomId));
    },
    pin: (dm, pinned) => _try(() => widget.client.pinDm(roomId: dm.roomId, pinned: pinned)),
    friend: (dm, add) {
      final partner = dm.dmPartner;
      if (partner == null) return;
      _try(() => add ? widget.client.addFriend(userId: partner) : widget.client.removeFriend(userId: partner));
    },
    rename: (dm) async {
      final name = await askGroupName(context, dm.name ?? '');
      if (name == null) return;
      await _try(() => widget.client.renameRoom(roomId: dm.roomId, name: name));
    },
    leave: (dm) async {
      if (!await confirmLeaveGroup(context, dm.name ?? 'this group')) return;
      try {
        await widget.client.leaveRoom(roomId: dm.roomId);
      } catch (e) {
        _toast(words.couldntLeave(errorText(e)));
        return;
      }
      _leaveIfOpen(dm.roomId);
    },
  );

  /// Leaves a channel or room, and its call if we're in it. One that stays
  /// [listed] to join again goes at once; otherwise we ask first, since
  /// coming back takes an invite.
  Future<void> _leaveRoom(String roomId, String name, {required bool listed, bool channel = true}) async {
    if (!listed) {
      final sure = await confirmDanger(
        context,
        title: context.l.leave(name),
        body: channel ? context.l.areYouSureYouWantTo4(name) : context.l.areYouSureYouWantTo5(name),
        action: channel ? context.l.leaveChannel : context.l.leaveRoom,
      );
      if (!sure || !mounted) return;
    }
    if (_voice.roomId == roomId) await _voice.leave();
    try {
      await widget.client.leaveRoom(roomId: roomId);
    } catch (e) {
      _toast(words.couldntLeave(errorText(e)));
      return;
    }
    _leaveIfOpen(roomId);
    if (listed) _toast(words.leftItsStillInTheList(name));
  }

  /// Shuts the conversation pane if [roomId] is what's in it.
  void _leaveIfOpen(String roomId) {
    if (!mounted || _room?.roomId != roomId) return;
    setState(() {
      _room = null;
      _mobileChat = false;
    });
  }

  /// Asks a friend to let us join their game, then starts ours if it
  /// isn't open: it's handed the join as it connects.
  Future<void> _joinGame(String userId, String app) async {
    _toast(context.l.askingToJoin);
    try {
      final open = await widget.client.askToJoin(userId: userId, app: app);
      if (open) {
        _toast(words.joiningInYourGame);
      } else if (await launchUrl(Uri.parse('discord-$app://'))) {
        _toast(words.startingTheGameToJoinThem);
      } else {
        _toast(words.startTheGameToJoinThem);
      }
    } catch (e) {
      _toast(words.couldntJoin2(errorText(e)));
    }
  }

  Future<void> _messageMember(Member member) async {
    try {
      final roomId = await widget.client.startDm(userIds: [member.userId]);
      if (mounted) _openDm(roomId, member.name);
    } catch (e) {
      _toast(words.couldntMessage(member.name, errorText(e)));
    }
  }

  void _mergedChanged() {
    if (mounted) setState(() {});
  }

  /// The other accounts' direct messages, when the merged view is on.
  List<OtherDm> _otherDms() {
    final accounts = widget.accounts;
    if (!mergedDms.value || accounts == null || accounts.onOpenRoom == null) return const [];
    return [
      for (final account in accounts.accounts)
        if (account.id != accounts.current)
          for (final room in accounts.listOf?.call(account.id)?.directMessages ?? const <RoomSummary>[])
            (account: account, room: room),
    ];
  }

  @override
  void dispose() {
    sailfishWakers.remove(_wakeSync);
    // This account's rooms go with it; they're opened again next time.
    RoomWindows.instance.closeAll();
    if (RoomWindows.instance.opener == _openInWindow) RoomWindows.instance.opener = null;
    _meetings.stop();
    _upcomingTick?.cancel();
    _linkedRolesSoon?.cancel();
    _linkedRolesTick?.cancel();
    _pickedRolesTick?.cancel();
    _folders?.dispose();
    _chatFolders?.dispose();
    _ownGroups?.dispose();
    _homeFocus.dispose();
    _followed?.dispose();
    _threadRequests.dispose();
    _shownThread.dispose();
    _stopIncoming?.call();
    ShareAccounts.off.removeListener(_shareAccountsChanged);
    _launchGaveUp?.cancel();
    _placeGiveUp?.cancel();
    if (_positionsTimer != null) _savePositionsNow();
    readingPositions.removeListener(_positionsChanged);
    _notificationSub?.cancel();
    _spokenSub?.cancel();
    _catchingUpSub?.cancel();
    _superSub?.cancel();
    _verificationSub?.cancel();
    _newSessionsSub?.cancel();
    _handoffSub?.cancel();
    _playingSub?.cancel();
    _activityChoicesSub?.cancel();
    _historyAskSub?.cancel();
    blocking.detach(widget.client);
    vips.detach(widget.client);
    mergedDms.removeListener(_mergedChanged);
    _updateTimer?.cancel();
    _hereTimer?.cancel();
    _supers.dispose();
    // Another account's screen, or none: its verifications go with it.
    verificationDock.clear();
    _lifecycle.dispose();
    _idle.dispose();
    _serversSub?.cancel();
    _syncSub?.cancel();
    _reconnectingTimer?.cancel();
    _statusEnds?.cancel();
    _badge.dispose();
    _voice.removeListener(_showTray);
    _voice.removeListener(_syncRings);
    _voice.removeListener(_followScreenShare);
    StreamerMode.instance.sharingScreen(_voice, false);
    _desktop?.dispose();
    AppWindow.onThumbButton = null;
    unawaited(TaskbarButtons.show(inCall: false, muted: false, deafened: false));
    Tray.instance
      ?..onBusy = null
      ..onMute = null
      ..onDeafen = null
      ..show(const TrayState());
    _securitySub?.cancel();
    _presence.dispose();
    _transcripts.dispose();
    _openedOnce.dispose();
    _eventReminders?.dispose();
    _profiles.dispose();
    _recentEmoji.dispose();
    _saved.dispose();
    _favouriteGifs.dispose();
    _userTags.dispose();
    _voice.dispose();
    HardwareKeyboard.instance.removeHandler(_shortcut);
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

  /// Where the call in [roomId] is, for the voice panel: "Lounge / My Server".
  String _callPlace(String roomId) {
    for (final s in _list?.servers ?? const <Server>[]) {
      for (final ch in [...s.channels, ...s.categories.expand((c) => c.channels)]) {
        if (ch.roomId == roomId) return '${ch.name ?? 'Voice'} / ${s.name ?? 'Server'}';
      }
    }
    for (final r in [...?_list?.directMessages, ...?_list?.closedDirectMessages, ...?_list?.orphans]) {
      if (r.roomId == roomId) return r.name ?? context.l.call;
    }
    return _roomName(roomId) ?? context.l.call;
  }

  /// The voice panel's channel, or DM, opened.
  void _openCall(String roomId) {
    for (final s in _list?.servers ?? const <Server>[]) {
      for (final ch in [...s.channels, ...s.categories.expand((c) => c.channels)]) {
        if (ch.roomId == roomId) {
          _settlePlace();
          setState(() => _serverId = s.spaceId);
          _openChannel(ch);
          return;
        }
      }
    }
    _openRoomById(roomId);
  }

  /// Answers the call ringing in [roomId], with the camera on for [video],
  /// and opens its DM.
  void _answer(String roomId, {bool video = false}) {
    _voice.join(roomId, place: _callPlace(roomId), video: video);
    _openCall(roomId);
  }

  /// Every channel of a server, for `#` suggestions.
  List<Channel> _channelsOf(String? serverId) {
    for (final s in _list?.servers ?? const <Server>[]) {
      if (s.spaceId == serverId) return [...s.channels, ...s.categories.expand((c) => c.channels)];
    }
    return const [];
  }

  /// Mentions not yet read, everywhere; the inbox reloads when it changes.
  int get _unreadMentions {
    final list = _list;
    if (list == null) return 0;
    var n = BigInt.zero;
    for (final s in list.servers) {
      n += s.unread.highlights;
    }
    for (final r in [...list.directMessages, ...list.orphans]) {
      n += r.unread.highlights;
    }
    return n.toInt();
  }

  /// Where a mention was, for the inbox.
  MentionPlace _mentionPlace(Mention m) => _conversationPlace(m.message.roomId, m.message);

  MentionPlace _unreadPlace(UnreadRoom r) => _conversationPlace(r.roomId, r.messages.firstOrNull);

  /// Where [roomId] is, for a line in Mentions or Unreads; [m], a message
  /// in it, names a room the list doesn't know.
  MentionPlace _conversationPlace(String roomId, MessageNotification? m) {
    for (final s in _list?.servers ?? const <Server>[]) {
      for (final ch in [...s.channels, ...s.categories.expand((c) => c.channels)]) {
        if (ch.roomId == roomId) return (name: ch.name ?? 'channel', server: s.name ?? context.l.server, direct: false);
      }
    }
    final dms = [...?_list?.directMessages, ...?_list?.closedDirectMessages];
    final dm = dms.where((d) => d.roomId == roomId).firstOrNull;
    final direct = dm != null || (m?.isDirect ?? false);
    final other = [...?_list?.orphans].where((r) => r.roomId == roomId).firstOrNull;
    return (
      name: m?.roomName ?? dm?.name ?? other?.name ?? m?.senderName ?? context.l.conversation,
      server: null,
      direct: direct,
    );
  }

  /// The rooms Unreads lists, as the sidebar shows them unread: joined,
  /// not muted, with something new.
  List<(String, Unread)> get _unreadRooms {
    final list = _list;
    if (list == null) return const [];
    return [
      for (final s in list.servers)
        for (final ch in [...s.channels, ...s.categories.expand((c) => c.channels)])
          if (isUnread(ch.joined, ch.unread, ch.notify)) (ch.roomId, ch.unread),
      for (final r in [...list.directMessages, ...list.orphans])
        if (isUnread(true, r.unread, r.notify)) (r.roomId, r.unread),
    ];
  }

  /// Changes when a room is read or written in, for Unreads to look again.
  int get _unreadKey =>
      Object.hashAll([for (final (id, u) in _unreadRooms) (id, u.notifications, u.highlights, u.hasUnread)]);

  /// Rooms unread at the last list, to tell which have been read since.
  var _wereUnread = <String>{};

  /// A room read since the last list (here or on another device) has its
  /// followed threads' reads looked at again, which otherwise wait for the
  /// channel to be opened. The open one keeps showing what came in while
  /// it was on screen, as it does.
  void _threadsOfRead() {
    final now = {for (final (id, _) in _unreadRooms) id};
    for (final id in _wereUnread.difference(now)) {
      if (id != _room?.roomId) _followed?.roomRead(id);
    }
    _wereUnread = now;
  }

  void _openMention(Mention m) => _openMessage(m.message);

  void _openMessage(MessageNotification m) => _openAt(m.roomId, eventId: m.eventId, thread: m.threadRoot);

  /// A tapped notification: a thread reply opens its thread; anything else
  /// opens the room where the user was reading.
  /// What the window's title says, as chosen in Settings → Appearance.
  Set<TitlePart> _titleParts = TitlePart.standard;

  /// The count on the launcher or taskbar, and the window's title with it.
  void _showBadge() {
    final list = _list;
    final count = (list == null ? 0 : badgeCount(list)) + _othersMentions;
    final room = _room;
    final server = room == null ? _server : _serverNamed(room.serverId);
    final channel = switch (room) {
      null => null,
      _OpenRoom(voice: false, kind: TimelineKind.serverChannel || TimelineKind.welcomeChannel) => '#${room.name}',
      _ => room.name,
    };
    final call = _voice.roomId;
    final accounts = widget.accounts;
    if (isSailfish) {
      // The tile: the count, the call if there's one, and who wants us; no
      // names while the app's locked.
      final hide = AppLock.instance.on;
      unawaited(
        SailfishCover.show(
          count: count,
          title: call == null ? words.miscord : (hide ? words.inACall : _callChannel(call)),
          lines: [
            if (call != null && _voice.deafened) words.deafened else if (call != null && _voice.muted) words.muted,
            if (!hide && list != null) ...coverLines(list),
          ],
        ),
      );
    }
    _badge.show(
      count,
      title: windowTitle(
        _titleParts,
        unread: count,
        channel: channel,
        server: server?.name,
        call: call == null ? null : _callChannel(call),
        account: accounts != null && accounts.accounts.length > 1 ? accounts.current : null,
      ),
    );
  }

  Server? _serverNamed(String? spaceId) {
    for (final s in _list?.servers ?? const <Server>[]) {
      if (s.spaceId == spaceId) return s;
    }
    return null;
  }

  /// The call's channel by its own name, or the DM's.
  String _callChannel(String roomId) {
    for (final s in _list?.servers ?? const <Server>[]) {
      for (final ch in [...s.channels, ...s.categories.expand((c) => c.channels)]) {
        if (ch.roomId == roomId) return ch.name ?? words.call;
      }
    }
    for (final r in [...?_list?.directMessages, ...?_list?.closedDirectMessages, ...?_list?.orphans]) {
      if (r.roomId == roomId) return r.name ?? words.call;
    }
    return _roomName(roomId) ?? words.call;
  }

  /// What wants us, and Do Not Disturb, in the system tray.
  /// Streamer mode, on by itself while this account's call shares a screen.
  void _followScreenShare() => StreamerMode.instance.sharingScreen(_voice, _voice.screenOn);

  void _showTray() {
    _showBadge();
    final list = _list;
    final inCall = _voice.roomId != null;
    Tray.instance?.show(
      TrayState(
        count: (list == null ? 0 : badgeCount(list)) + _othersMentions,
        busy: _presence.status == PresenceStatus.busy,
        muted: inCall ? _voice.muted : null,
        deafened: inCall ? _voice.deafened : null,
      ),
    );
    unawaited(TaskbarButtons.show(inCall: inCall, muted: _voice.muted, deafened: _voice.deafened));
    _tellDesktop();
  }

  /// How things stand, for the desktop's scripts; and the calls ringing.
  void _tellDesktop() {
    final desktop = _desktop;
    if (desktop == null) return;
    final list = _list;
    final room = _voice.roomId;
    desktop.tell(
      DesktopState(
        ready: list != null,
        unread: (list == null ? 0 : badgeCount(list)) + _othersMentions,
        mentions: _unreadMentions,
        inCall: room != null,
        callRoom: room ?? '',
        callName: room == null ? '' : _callPlace(room),
        muted: _voice.muted,
        deafened: _voice.deafened,
        talking: _voice.talking,
        status: switch (_presence.status) {
          PresenceStatus.online => 'online',
          PresenceStatus.idle => 'idle',
          PresenceStatus.busy => 'dnd',
          PresenceStatus.invisible => 'invisible',
        },
      ),
    );
    final rings = {for (final r in _voice.rings) r.roomId: r};
    for (final ring in rings.values) {
      if (_ringsTold.contains(ring.roomId)) continue;
      desktop.event('ringing', {'room': ring.roomId, 'name': _callPlace(ring.roomId), 'from': ring.caller});
    }
    _ringsTold = rings.keys.toSet();
  }

  static String get _onThePhone => words.onThePhone;

  /// Says "On the phone" for at most an hour, when no status is set; and
  /// takes it off after, if it's still ours.
  void _phoneStatus(bool on) => _phoneStatusWork = _phoneStatusWork.then((_) async {
    try {
      final me = widget.client.userId();
      if (me == null) return;
      final status = (await widget.client.userCard(userId: me)).status;
      if (on && status == null) {
        final until = clock().add(const Duration(hours: 1)).millisecondsSinceEpoch;
        await widget.client.editProfile(
          edit: ProfileEdit.status(UserStatus(emoji: '📞', text: _onThePhone, expiresTs: BigInt.from(until))),
        );
        _phoneStatusSet = true;
      } else if (!on && _phoneStatusSet) {
        _phoneStatusSet = false;
        if (status?.text == _onThePhone) await widget.client.editProfile(edit: const ProfileEdit.status());
      }
    } catch (e) {
      debugPrint('on the phone: $e');
    }
  });

  /// A room for the desktop's scripts: its ID, address, or link.
  void _openFromDesktop(String room, {bool call = false, String? token}) {
    unawaited(AppWindow.show(token));
    final link = MatrixLink.parse(room.startsWith('!') || room.startsWith('#') ? 'https://matrix.to/#/$room' : room);
    if (link == null || link.kind == MatrixKind.user) {
      _toast(context.l.couldntOpen(room));
      return;
    }
    if (!call) {
      _openMatrixLink(link);
      return;
    }
    unawaited(_callFromDesktop(link, room));
  }

  Future<void> _callFromDesktop(MatrixLink link, String asked) async {
    var roomId = link.id;
    if (!roomId.startsWith('!')) {
      try {
        roomId = (await widget.client.linkedRoom(room: link.id, via: link.via)).roomId;
      } catch (_) {}
    }
    if (!mounted) return;
    if (!_knows(roomId)) {
      _toast(context.l.couldntFindACallIn(asked));
      return;
    }
    _voice.join(roomId, place: _callPlace(roomId));
    _openCall(roomId);
  }

  void _openTarget(NotificationTarget t) {
    debugPrint('notifications: opening ${t.room}${_list == null ? ' before the list' : ''}');
    // From the tray, the window may be hidden; on Wayland it comes forward
    // with the token the notification's click gave.
    unawaited(AppWindow.show(SystemNotifier.takeActivationToken()));
    // Android's bundle of them: what's unread.
    if (t.room == summaryRoom) {
      setState(() => _serverId = null);
      _openRoom(_OpenRoom.unreads());
      return;
    }
    // Someone asking to join: who, to let in or turn away.
    if (t.event == joinRequestsEvent) {
      // A server's are listed together; a channel's, in the channel.
      if (_serverById(t.room) case final server?) {
        setState(() => _serverId = server.spaceId);
        unawaited(showJoinRequestsDialog(context, widget.client, server));
        return;
      }
    }
    // An event's reminder: the server's events.
    if (_serverById(t.room) != null) {
      setState(() => _serverId = t.room);
      _openRoom(_OpenRoom.events(t.room));
      return;
    }
    if (t.thread != null) {
      _openAt(t.room, eventId: t.event, thread: t.thread);
    } else {
      _openRoomById(t.room);
    }
  }

  /// A followed thread from the channel list, beside its channel.
  void _openFollowedThread(String roomId, String rootId, String title) {
    if (_room?.roomId == roomId) {
      setState(() => _mobileChat = true);
    } else {
      _openRoomById(roomId);
    }
    _threadRequests.value = ThreadRequest(roomId, rootId, title);
  }

  /// Opens a room and shows a message in it: in its thread if it's in one.
  void _openAt(String roomId, {String? eventId, String? thread}) {
    _openRoomById(roomId);
    final open = _room;
    if (open != null && open.roomId == roomId) {
      _openRoom(
        _OpenRoom(
          roomId: open.roomId,
          name: open.name,
          kind: open.kind,
          voice: open.voice,
          topic: open.topic,
          serverId: open.serverId,
          direct: open.direct,
          group: open.group,
          selfNote: open.selfNote,
          thread: thread,
          reveal: eventId == null ? null : Reveal(eventId),
        ),
      );
    }
  }

  /// Opens what a Matrix link points at, in Miscord: a person's card, a
  /// room or server we're in (at the linked message), or a preview of one
  /// to join.
  bool _openMatrixLink(MatrixLink link) {
    switch (link.kind) {
      case MatrixKind.user:
        _showUser(link.id);
      // A server's link landing in a channel, once we're in the server.
      case _ when link.channel != null && _knows(link.channel!):
        _openAt(link.channel!);
      case MatrixKind.room when _knows(link.id):
        _openAt(link.id, eventId: link.eventId);
      case _:
        unawaited(_openLinkedRoom(link));
    }
    return true;
  }

  /// A room or server in the list: joined, or invited to.
  bool _knows(String roomId) {
    final list = _list;
    if (list == null) return false;
    bool inServer(Server s) =>
        s.spaceId == roomId ||
        [...s.channels, ...s.categories.expand((c) => c.channels)].any((c) => c.roomId == roomId);
    return list.servers.any(inServer) ||
        [...list.directMessages, ...list.closedDirectMessages, ...list.orphans].any((r) => r.roomId == roomId) ||
        list.invites.any((i) => i.roomId == roomId);
  }

  void _showUser(String userId) => showProfileCard(
    context,
    client: widget.client,
    user: (userId: userId, name: null, avatarUrl: null, role: null),
    onMessage: userId == widget.client.userId() ? null : () => _messageUser(userId),
  );

  Future<void> _messageUser(String userId) async {
    try {
      final roomId = await widget.client.startDm(userIds: [userId]);
      if (mounted) _openDm(roomId, userId);
    } catch (e) {
      _toast(words.couldntMessage2(userId, errorText(e)));
    }
  }

  /// Opens `roomId` once it's in the list: at once, if it is already.
  void _openWhenListed(String roomId) {
    _joining = (room: roomId, event: null);
    _openJoined();
  }

  /// Opens an upgraded room's earlier version, which the list doesn't show
  /// (its new version stands in for it), as the open room is shown.
  void _openEarlierVersion(String roomId) {
    final open = _room;
    if (open == null) return;
    _openRoom(
      _OpenRoom(
        roomId: roomId,
        name: open.name,
        kind: open.kind,
        voice: open.voice,
        topic: open.topic,
        serverId: open.serverId,
        direct: open.direct,
        group: open.group,
      ),
    );
  }

  /// A room just joined from a link, and the message it pointed at, to
  /// open once it's in the list.
  ({String room, String? event})? _joining;

  void _openJoined() {
    final joining = _joining;
    if (joining == null || !_knows(joining.room)) return;
    _joining = null;
    _openAt(joining.room, eventId: joining.event);
  }

  /// Links being looked up or joined: clicked again meanwhile, the one
  /// going is enough.
  final _openingLinks = <String>{};

  Future<void> _openLinkedRoom(MatrixLink link) async {
    if (!_openingLinks.add(link.id)) return;
    try {
      await _openLinkedRoomOnce(link);
    } finally {
      _openingLinks.remove(link.id);
    }
  }

  Future<void> _openLinkedRoomOnce(MatrixLink link) async {
    final LinkedRoom room;
    try {
      room = await widget.client.linkedRoom(room: link.id, via: link.via);
    } catch (e) {
      _toast(words.couldntFind(link.id));
      return;
    }
    if (!mounted) return;
    // A server's link may land in one of its channels.
    final channel = room.space ? link.channel : null;
    if (_knows(room.roomId)) {
      _openAt(channel != null && _knows(channel) ? channel : room.roomId, eventId: link.eventId);
      return;
    }
    // A server's splash and tagline, if its homeserver shows them to us.
    final look = room.space
        ? await widget.client
              .serverLook(serverId: room.roomId)
              .timeout(const Duration(seconds: 3))
              .then<ServerLook?>((l) => l, onError: (Object _) => null)
        : null;
    if (!mounted) return;
    final join = await showDialog<bool>(
      context: context,
      builder: (_) => LinkedRoomDialog(room: room, address: link.id, look: look),
    );
    if (join != true || !mounted) return;
    try {
      if (room.knock) {
        await knockOn(widget.client, address: link.id, roomId: room.roomId, via: link.via);
        _toast(words.askedToJoin(room.name ?? link.id));
        return;
      }
      if (room.space) {
        await widget.client.joinServer(space: link.id, via: link.via);
      } else {
        await widget.client.joinRoom(room: link.id, via: link.via);
      }
      _joining = channel != null ? (room: channel, event: null) : (room: room.roomId, event: link.eventId);
      _openJoined();
    } catch (e) {
      _toast(words.couldntJoin3(room.name ?? link.id, errorText(e)));
    }
  }

  /// A Matrix link opened from another app, or something shared to us.
  void _onIncoming(Incoming item) {
    if (_list == null) {
      _incomingWaiting.add(item);
      return;
    }
    // Over whatever was open, such as settings: what came in is the point.
    Navigator.of(context).popUntil((route) => route.isFirst);
    switch (item) {
      case IncomingLink(:final link):
        _openMatrixLink(link);
      case IncomingShare(account: final account?, roomId: final _?)
          when account != widget.accounts?.current && widget.accounts?.onShare != null:
        // A Direct Share target of another account's.
        widget.accounts!.onShare!(account, item);
      case IncomingShare(roomId: final roomId?) when _knows(roomId):
        stageShare(item);
        _openRoomById(roomId);
      case IncomingShare():
        unawaited(_pickShareTarget(item));
    }
  }

  /// A newer release, for the banner.
  Update? _update;
  Timer? _updateTimer;

  Future<void> _checkForUpdates() async {
    try {
      final update = await UpdateCheck().check(await AppVersion.current());
      updateStatus.heard(update);
      if (mounted) setState(() => _update = update);
    } catch (e) {
      debugPrint('update check: $e');
    }
  }

  /// What's new, once, on the first launch after an update.
  Future<void> _showWhatsNew() async {
    final due = await whatsNewDue();
    if (due == null || !mounted) return;
    await showWhatsNew(context, due.$1, due.$2);
  }

  void _takeWaitingIncoming() {
    if (_incomingWaiting.isEmpty) return;
    final waiting = [..._incomingWaiting];
    _incomingWaiting.clear();
    // After this frame: a link may open a dialog.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) waiting.forEach(_onIncoming);
    });
  }

  /// "Share to": picks where what was shared goes, then opens it there
  /// with the shared text and files in the message box, ready to add to.
  Future<void> _pickShareTarget(IncomingShare share) async {
    final list = _list;
    if (list == null) return;
    final choices = widget.accounts;
    final current = choices?.current;
    final here = ShareAccount(
      id: current ?? '',
      info: choices?.accounts.where((a) => a.id == current).firstOrNull,
      targets: shareTargets(list),
      recent: _recent,
    );
    final accounts = [
      if (current == null || ShareAccounts.takes(current)) here,
      for (final other in await _otherShareAccounts()) other,
    ];
    if (!mounted) return;
    final picked = await Navigator.of(context).push(
      mediaRoute<({String account, String roomId})>(
        context,
        cache: _media,
        // Never nowhere: with every account turned off, the open one.
        (_) => SharePicker(share: share, accounts: accounts.isEmpty ? [here] : accounts),
      ),
    );
    if (picked == null || !mounted) return;
    if (current != null && picked.account != current) {
      choices?.onShare?.call(picked.account, share.to(picked.roomId, account: picked.account));
      return;
    }
    stageShare(share.to(picked.roomId));
    _openRoomById(picked.roomId);
  }

  /// The other accounts signed in that take shares, synced far enough to
  /// have their conversations.
  Future<List<ShareAccount>> _otherShareAccounts() async {
    final choices = widget.accounts;
    final listOf = choices?.listOf;
    if (choices == null || listOf == null || choices.onShare == null) return const [];
    return [
      for (final account in choices.accounts)
        if (account.id != choices.current && ShareAccounts.takes(account.id))
          if (listOf(account.id) case final list?)
            ShareAccount(
              id: account.id,
              info: account,
              targets: shareTargets(list),
              recent: await PrefsPlaceStore(account.userId).loadRecent(),
            ),
    ];
  }

  /// The room pictures for share targets, by `mxc://` URI, once fetched.
  final _shareIcons = <String, Uint8List?>{};
  List<ShareTarget> _sharedTargets = const [];
  bool _shareIconsFetching = false;

  /// Offers the latest conversations in the phone's share sheet: the open
  /// account's, and with more signed in that take shares, theirs in turn.
  Future<void> _updateShareTargets() async {
    final list = _list;
    if (list == null || !Platform.isAndroid) return;
    final choices = widget.accounts;
    final current = choices?.current;
    final several = (choices?.accounts.length ?? 0) > 1;
    final sources = [
      if (current == null || ShareAccounts.takes(current))
        (account: several ? current : null, label: null as String?, list: list, recent: _recent),
      for (final other in await _otherShareAccounts())
        if (choices?.listOf?.call(other.id) case final otherList?)
          (account: other.id, label: other.info?.userId, list: otherList, recent: other.recent),
    ];
    if (!mounted) return;
    final candidates = [
      for (final source in sources)
        () {
          final byId = {for (final t in shareTargets(source.list)) t.id: t};
          final servers = {for (final s in source.list.servers) s.name ?? context.l.server: s};
          return [
            for (final id in source.recent)
              if (byId[id] case final t?) (source: source, target: t, servers: servers),
          ];
        }(),
    ];
    final targets = <ShareTarget>[];
    final missing = <String>{};
    // The latest of each account in turn, then the next of each.
    for (var rank = 0; targets.length < _shareTargetCount; rank++) {
      final round = [
        for (final c in candidates)
          if (rank < c.length) c[rank],
      ];
      if (round.isEmpty) break;
      for (final (:source, target: t, :servers) in round) {
        if (targets.length == _shareTargetCount) break;
        final channel = t.kind == SwitchKind.channel;
        final mxc = channel ? servers[t.server]?.avatarUrl : t.avatarUrl;
        if (mxc != null && !_shareIcons.containsKey(mxc)) missing.add(mxc);
        targets.add(
          ShareTarget(
            roomId: t.id,
            account: source.account,
            accountLabel: source.label,
            name: channel ? '#${t.name}' : t.name,
            server: t.server,
            color: userColor(channel ? (servers[t.server]?.spaceId ?? t.id) : t.id),
            icon: mxc == null ? null : _shareIcons[mxc],
          ),
        );
      }
    }
    if (!listEquals(targets, _sharedTargets)) {
      _sharedTargets = targets;
      unawaited(IncomingHub.instance.setShareTargets(targets));
    }
    if (missing.isNotEmpty && !_shareIconsFetching) unawaited(_fetchShareIcons(missing));
  }

  void _shareAccountsChanged() => unawaited(_updateShareTargets());

  static const _shareTargetCount = 4;

  Future<void> _fetchShareIcons(Set<String> mxcs) async {
    _shareIconsFetching = true;
    for (final mxc in mxcs) {
      try {
        _shareIcons[mxc] = await _media.loader.thumbnail(mxc, 192);
      } catch (e) {
        _shareIcons[mxc] = null;
      }
    }
    _shareIconsFetching = false;
    if (mounted) unawaited(_updateShareTargets());
  }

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

  /// Shows a server's channel list, on a phone in front of the conversation.
  void _openServer(String spaceId) {
    _settlePlace();
    // Its channels we're not in may be listed differently by now.
    widget.client.serverOpened(spaceId: spaceId);
    setState(() {
      _serverId = spaceId;
      _mobileChat = false;
    });
  }

  Server? get _server {
    for (final s in _list?.servers ?? const <Server>[]) {
      if (s.spaceId == _serverId) return s;
    }
    return null;
  }

  void _openRoom(_OpenRoom room) {
    _settlePlace();
    if (!room.mentions && !room.guide && !room.events && !room.upcoming && room.kind != TimelineKind.serverActivity) {
      _visited(room.roomId);
    }
    setState(() {
      _room = room;
      _inviteId = null;
      _mobileChat = true;
    });
    _notified.gone(room.roomId);
    _notifier?.clear(room.roomId);
  }

  /// Tells the account's sessions lists (ours on other devices, and
  /// Element's) which app and system this session is.
  Future<void> _announce() async {
    try {
      final version = await AppVersion.current();
      await widget.client.announceClient(version: version.version, os: version.platform.split(' ').first);
    } catch (e) {
      debugPrint('announce client: $e');
    }
  }

  /// Remembers [id] as the latest place visited.
  void _visited(String id) {
    if (_recent.firstOrNull == id) return;
    _recent = [id, ..._recent.where((r) => r != id)].take(_maxRecent).toList();
    unawaited(_updateShareTargets());
    widget.places?.saveRecent(_recent).catchError((Object e) => debugPrint('save recent: $e'));
  }

  /// The keyboard shortcuts that work from anywhere on this screen, unless
  /// a dialog or another page is in front: Ctrl+K (⌘K on a Mac) and the
  /// rest of Discord's, listed by Ctrl+/ (see shortcuts.dart). Typing a
  /// letter with nothing to type into starts a message, as in Discord.
  final _homeFocus = FocusNode(debugLabel: 'home', skipTraversal: true);

  bool _shortcut(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return false;
    if (!mounted || _switcherOpen || !(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    final keys = HardwareKeyboard.instance;
    final key = event.logicalKey;
    final mod = primaryModifierPressed;
    // Ctrl on a Mac is neither ⌘ nor ⌥, and nothing here uses it.
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    if (mac && keys.isControlPressed) return false;
    final alt = keys.isAltPressed;
    final shift = keys.isShiftPressed;
    // The call's own window has the keyboard: only muting and deafening
    // reach across to it.
    if (CallWindow.instance.focused &&
        !(mod && shift && (key == LogicalKeyboardKey.keyM || key == LogicalKeyboardKey.keyD))) {
      return false;
    }
    final vertical = switch (key) {
      LogicalKeyboardKey.arrowUp => -1,
      LogicalKeyboardKey.arrowDown => 1,
      _ => 0,
    };
    if (vertical != 0 && alt) {
      if (mod && !shift) return _stepServer(vertical);
      return _stepPlace(vertical, unread: shift && !mod, mentioned: shift && mod);
    }
    if (event is! KeyDownEvent || alt) return false;
    // With nothing focused, Escape never reaches the screen's own handler.
    if (key == LogicalKeyboardKey.escape && !_homeFocus.hasFocus) {
      return _markReadKey(_homeFocus, event) == KeyEventResult.handled;
    }
    if (mod && !shift && key == LogicalKeyboardKey.keyK) {
      _quickSwitcher();
      return true;
    }
    if (mod && key == LogicalKeyboardKey.slash) {
      showShortcutsDialog(context);
      return true;
    }
    if (mod && shift && key == LogicalKeyboardKey.keyM && _voice.roomId != null) {
      _voice.setMuted(!_voice.muted);
      return true;
    }
    if (mod && shift && key == LogicalKeyboardKey.keyD && _voice.roomId != null) {
      _voice.setDeafened(!_voice.deafened);
      return true;
    }
    if (mod && shift && key == LogicalKeyboardKey.keyU && _room != null) {
      final composer = activeComposer.value;
      if (composer == null) return false;
      composer.upload();
      return true;
    }
    return !mod && !keys.isMetaPressed && !keys.isControlPressed && _typeToCompose(event);
  }

  /// A letter typed with nothing to type into goes into the message box.
  bool _typeToCompose(KeyEvent event) {
    final text = event.character;
    if (text == null || text.trim().isEmpty || text.runes.any((r) => r < 0x20 || r == 0x7f)) return false;
    if (_room == null || typingInText) return false;
    // Push-to-talk's key, while in a call, is for talking.
    final prefs = _voice.prefs;
    if (_voice.roomId != null && prefs.pushToTalk && prefs.talkKey == event.logicalKey.keyId) return false;
    final composer = activeComposer.value;
    if (composer == null) return false;
    composer.type(text);
    return true;
  }

  /// Alt+↑/↓: the channel above or below in the list (Home's DMs on Home),
  /// only unread ones with Shift, only those mentioning us with Ctrl+Shift.
  bool _stepPlace(int step, {required bool unread, required bool mentioned}) {
    final list = _list;
    if (list == null) return false;
    final server = _server;
    final places = server != null ? serverPlaces(server) : homePlaces(list);
    final next = stepPlace(
      places,
      _room?.roomId,
      step,
      where: mentioned
          ? (p) => p.mentioned
          : unread
          ? (p) => p.unread
          : null,
    );
    if (next != null) _openRoomById(next);
    return true;
  }

  /// Ctrl+Alt+↑/↓: the server above or below on the rail, Home at the top.
  bool _stepServer(int step) {
    final list = _list;
    if (list == null) return false;
    final order = railOrder(list.servers, _folders?.value ?? const []);
    final next = stepServer(order, _serverId, step);
    if (next == _serverId) return true;
    if (next == null) {
      _settlePlace();
      setState(() => _serverId = null);
    } else {
      _openServer(next);
    }
    return true;
  }

  /// Escape marks the open channel read, and Shift+Escape its server, as
  /// in Discord; only once nothing focused (the box stopping a reply, a
  /// search closing) has used it.
  KeyEventResult _markReadKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.escape) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    if (keys.isControlPressed || keys.isAltPressed || keys.isMetaPressed) return KeyEventResult.ignored;
    final room = _room;
    if (room == null) return KeyEventResult.ignored;
    if (keys.isShiftPressed) {
      final server = room.serverId ?? _serverId;
      if (server == null) return KeyEventResult.ignored;
      _notify.markServerRead(server);
    } else {
      if (room.mentions || room.guide || room.events || room.kind == TimelineKind.serverActivity) {
        return KeyEventResult.ignored;
      }
      _notify.markRead(room.roomId);
    }
    return KeyEventResult.handled;
  }

  Future<void> _quickSwitcher() async {
    final list = _list;
    if (list == null || _switcherOpen) return;
    _switcherOpen = true;
    await showQuickSwitcher(
      context,
      targets: switchTargets(list),
      // Not the place already open.
      recent: [
        for (final id in _recent)
          if (id != _room?.roomId) id,
      ],
      onPick: (t) {
        if (t.kind == SwitchKind.server) {
          _visited(t.id);
          _openServer(t.id);
        } else {
          _openRoomById(t.id);
        }
      },
      onNewMessage: _newMessage,
    );
    _switcherOpen = false;
  }

  /// A room as it'd open in a window of its own; null when it isn't ours
  /// (anymore).
  _OpenRoom? _roomForWindow(String roomId) {
    for (final s in _list?.servers ?? const <Server>[]) {
      for (final ch in [...s.channels, ...s.categories.expand((c) => c.channels)]) {
        if (ch.roomId == roomId && ch.joined) {
          return _OpenRoom(
            roomId: ch.roomId,
            name: ch.name ?? 'channel',
            kind: s.welcomeChannel == ch.roomId ? TimelineKind.welcomeChannel : TimelineKind.serverChannel,
            voice: ch.kind == ChannelKind.voice,
            forum: ch.kind == ChannelKind.forum,
            docs: ch.kind == ChannelKind.docs,
            topic: ch.topic,
            serverId: s.spaceId,
          );
        }
      }
    }
    for (final r in [...?_list?.directMessages, ...?_list?.orphans]) {
      if (r.roomId != roomId) continue;
      final direct = _list?.directMessages.any((d) => d.roomId == r.roomId) ?? false;
      return _OpenRoom(
        roomId: r.roomId,
        name: r.name ?? r.roomId,
        kind: TimelineKind.standalone,
        direct: direct,
        group: direct && isGroupDm(r),
        selfNote: direct && isNoteToSelf(r, widget.client.userId()),
      );
    }
    return null;
  }

  /// A room's window's title: a channel with its server, as the call's.
  String _windowTitle(_OpenRoom room) => switch (room.serverId) {
    final server? => '#${room.name} — ${_server2Name(server)}',
    null => room.name,
  };

  String _server2Name(String spaceId) {
    for (final s in _list?.servers ?? const <Server>[]) {
      if (s.spaceId == spaceId) return s.name ?? context.l.server;
    }
    return context.l.server;
  }

  /// Opens [roomId] in a window of its own, where that can be; false when
  /// it can't, so it opens here instead.
  bool _openInWindow(String roomId) {
    final room = _roomForWindow(roomId);
    if (room == null) return false;
    return RoomWindows.instance.openRoom(roomId, _windowTitle(room));
  }

  /// Opens the rooms whose windows were open when Miscord last closed,
  /// once they're in the list.
  void _restoreWindows() {
    for (final roomId in RoomWindows.instance.takeRestore((id) => _roomForWindow(id) != null)) {
      _openInWindow(roomId);
    }
  }

  /// Shift held as a room's picked: it's wanted in a window of its own.
  bool get _wantsWindow => HardwareKeyboard.instance.isShiftPressed && RoomWindows.instance.supported;

  /// What a room's window shows: the room, with its own composer, threads
  /// and members, in Miscord's theme.
  Widget _roomWindow(BuildContext context, String roomId) {
    final room = _roomForWindow(roomId);
    final title = room == null ? 'Miscord' : _windowTitle(room);
    WidgetsBinding.instance.addPostFrameCallback((_) => RoomWindows.instance.setTitle(roomId, title));
    return RoomWindowApp(
      title: title,
      theme: Theme.of(context),
      child: Builder(
        builder: (context) => Material(
          color: context.colors.chatFill,
          child: room == null
              // Left, or gone from the list: nothing to show till it's closed.
              ? Center(
                  child: Text(context.l.pickAChannelToStartChatting, style: TextStyle(color: context.colors.textFaint)),
                )
              : _Conversation(
                  client: widget.client,
                  room: room,
                  onMessage: _messageMember,
                  onEditProfile: _editProfile,
                  onSetStatus: _setStatus,
                  packsVersion: _packsVersion,
                  membersVersion: _membersVersion,
                  channels: _channelsOf(room.serverId),
                  resolveRoom: _roomName,
                  onMatrixLink: _openMatrixLink,
                  onOpenMessage: _openMessage,
                  onOpenServer: _openServer,
                  onAuditLog: _auditLog,
                  onFollow: _followFor(room),
                  onOpenNewVersion: _openWhenListed,
                  onOpenEarlierVersion: _openEarlierVersion,
                  followed: _followed,
                ),
        ),
      ),
    );
  }

  Future<void> _openChannel(Channel ch) async {
    if (ch.joined && _wantsWindow && _openInWindow(ch.roomId)) return;
    if (!ch.joined) {
      try {
        await widget.client.joinRoom(room: ch.roomId, via: ch.via);
      } catch (e) {
        _toast('Couldn\'t join ${ch.name ?? 'channel'}: ${errorText(e)}');
        return;
      }
    }
    // A voice channel connects as well as opening its chat, as in Discord,
    // when that's asked for; otherwise its Join button does.
    if (ch.kind == ChannelKind.voice && _voice.prefs.joinOnOpen) _voice.join(ch.roomId, place: _callPlace(ch.roomId));
    _openRoom(
      _OpenRoom(
        roomId: ch.roomId,
        name: ch.name ?? 'channel',
        kind: _server?.welcomeChannel == ch.roomId ? TimelineKind.welcomeChannel : TimelineKind.serverChannel,
        voice: ch.kind == ChannelKind.voice,
        forum: ch.kind == ChannelKind.forum,
        docs: ch.kind == ChannelKind.docs,
        topic: ch.topic,
        serverId: _serverId,
      ),
    );
  }

  /// Joins the server a Discord person's link is for, as them.
  Future<void> _claimDiscordLink(String code) async {
    try {
      final claimed = await widget.client.claimDiscordLink(code: code);
      if (mounted) _openJoinedServer(claimed.space);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l.couldntJoinFromYourDiscordLink(errorText(e)))));
    }
  }

  /// Joins the server an invite link is for.
  Future<void> _useInviteLink(String link) async {
    try {
      final joined = await widget.client.useInviteLink(link: link);
      if (mounted) _openJoinedServer(joined.space);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.l.couldntJoinWithThatInviteLink(errorText(e)))));
    }
  }

  /// The rail's "+": a new server, or one joined by its link, opened at
  /// its first text channel.
  Future<void> _addServer() async {
    final me = widget.client.userId() ?? '';
    final id = await showAddServerDialog(context, widget.client, ownerName: displayName(me, _profile?.displayName));
    if (id == null || !mounted) return;
    _openJoinedServer(id);
  }

  Future<void> _settingsPage(
    String roomId,
    SettingsKind kind, {
    String? serverId,
    VoidCallback? onEmoji,
    VoidCallback? onDelete,
    VoidCallback? onAddMembers,
    VoidCallback? onRoles,
    ChannelPlaces? places,
    ChannelListing? listing,
    List<(String, String)> welcomeChoices = const [],
    VoidCallback? onAuditLog,
  }) => Navigator.of(context).push(
    mediaRoute<void>(
      context,
      cache: _media,
      (_) => RoomSettingsScreen(
        client: widget.client,
        roomId: roomId,
        kind: kind,
        serverId: serverId,
        onEmoji: onEmoji,
        onDelete: onDelete,
        onAddMembers: onAddMembers,
        onRoles: onRoles,
        places: places,
        listing: listing,
        welcomeChoices: welcomeChoices,
        onAuditLog: onAuditLog,
      ),
    ),
  );

  /// A server's roles; the open channel's member list reloads after, for
  /// names in new colours.
  Future<void> _manageRoles(String serverId) async {
    await Navigator.of(context).push(
      mediaRoute<void>(
        context,
        cache: _media,
        (_) => RolesScreen(client: widget.client, serverId: serverId),
      ),
    );
    if (mounted) setState(() => _membersVersion++);
  }

  /// A server's audit log.
  /// Following [room] into a server of ours, when it's an announcement
  /// channel of a server; null otherwise.
  VoidCallback? _followFor(_OpenRoom? room) {
    if (room == null || room.serverId == null) return null;
    Server? source;
    Channel? channel;
    for (final s in _list?.servers ?? const <Server>[]) {
      if (s.spaceId != room.serverId) continue;
      source = s;
      channel = [
        ...s.channels,
        ...s.categories.expand((c) => c.channels),
      ].where((c) => c.roomId == room.roomId).firstOrNull;
    }
    if (source == null || channel == null || !channel.announcement) return null;
    final from = source;
    final name = '${from.name ?? context.l.theServer} #${channel.name ?? 'channel'}';
    return () async {
      final servers = [
        for (final s in _list?.servers ?? const <Server>[])
          if (s.canManage && s.spaceId != from.spaceId && followTargets(s).isNotEmpty) s,
      ];
      final followed = await showDialog<bool>(
        context: context,
        builder: (_) => FollowChannelDialog(
          source: name,
          servers: servers,
          onFollow: (serverId, roomId) => widget.client.followChannel(
            serverId: serverId,
            postRoom: roomId,
            sourceRoom: room.roomId,
            sourceServer: from.spaceId,
            sourceName: name,
          ),
        ),
      );
      if (followed == true && mounted) _toast(context.l.followingChannelDone(name));
    };
  }

  void _auditLog(String serverId) {
    Server? server;
    for (final s in _list?.servers ?? const <Server>[]) {
      if (s.spaceId == serverId) server = s;
    }
    final places = <String, String>{
      serverId: server?.name ?? context.l.theServer,
      for (final c in server?.categories ?? const <Category>[]) c.spaceId: c.name ?? 'A category',
      for (final ch in [...?server?.channels, ...?server?.categories.expand((c) => c.channels)])
        ch.roomId: ch.kind != ChannelKind.voice ? '#${ch.name ?? 'channel'}' : ch.name ?? 'a channel',
    };
    Navigator.of(context).push(
      mediaRoute<void>(
        context,
        cache: _media,
        (_) => AuditLogScreen(client: widget.client, serverId: serverId, places: places),
      ),
    );
  }

  /// Public servers to browse and join.
  void _discover() => Navigator.of(context).push(
    mediaRoute<void>(
      context,
      cache: _media,
      (_) => DiscoverScreen(
        client: widget.client,
        joined: {for (final s in _list?.servers ?? const <Server>[]) s.spaceId},
        onOpen: _openJoinedServer,
      ),
    ),
  );

  /// Shows a server just joined at its welcome channel, or its first text
  /// channel.
  void _openJoinedServer(String id) {
    _openServer(id);
    final server = _server;
    if (server != null && server.hasGuide) {
      _openRoom(_OpenRoom.guide(id));
      return;
    }
    final joined = server?.channels.followedBy(server.categories.expand((c) => c.channels)).where((c) => c.joined);
    final welcome = joined?.where((c) => c.roomId == server?.welcomeChannel).firstOrNull;
    final text = welcome ?? joined?.where((c) => c.kind == ChannelKind.text).firstOrNull ?? joined?.firstOrNull;
    if (text != null) _openChannel(text);
  }

  /// Where [channel] can be moved to from its settings: the categories we
  /// may add to, and the top of the server, as dragging allows.
  ChannelPlaces? _places(Server server, Category? category, Channel channel) {
    // Taking it out of where it is needs the same as putting it there.
    if (!(category?.canManage ?? server.canManage)) return null;
    final categories = [
      for (final c in server.categories)
        if (c.canManage || c.spaceId == category?.spaceId) (c.spaceId, c.name ?? context.l.unnamedCategory),
    ];
    if (categories.isEmpty) return null;
    return ChannelPlaces(
      current: category?.spaceId,
      categories: categories,
      top: server.canManage,
      move: (into) => widget.client.arrange(serverId: server.spaceId, itemId: channel.roomId, category: into),
    );
  }

  Server? _serverById(String id) => _list?.servers.where((s) => s.spaceId == id).firstOrNull;

  /// Edits [server]'s guide, then shows it.
  Future<void> _editGuide(Server server) async {
    final saved = await Navigator.of(context).push<bool>(
      mediaRoute<bool>(
        context,
        cache: _media,
        (_) => ServerGuideEditor(client: widget.client, server: server),
      ),
    );
    if (saved == true && mounted && _serverId == server.spaceId) _openRoom(_OpenRoom.guide(server.spaceId));
  }

  /// Makes a text channel a forum, once they're sure.
  Future<void> _turnIntoForum(Server server, Channel channel) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(context.l.turnIntoForum),
        content: Text(context.l.turnIntoForumExplain('#${channel.name ?? ''}')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(context.l.cancel)),
          FilledButton(
            key: const ValueKey('turn-into-forum-confirm'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(context.l.turnIntoForum),
          ),
        ],
      ),
    );
    if (sure != true) return;
    try {
      await widget.client.turnIntoForum(serverId: server.spaceId, roomId: channel.roomId);
    } catch (e) {
      if (mounted) _toast(context.l.couldntTurnIntoForum(errorText(e)));
    }
  }

  late final ServerActions _serverActions = ServerActions(
    editGuide: _editGuide,
    privacy: (server) => showDialog<void>(
      context: context,
      builder: (_) => ServerActivityDialog(
        account: ClientAccountSettings(widget.client, activitySettingsKind),
        serverId: server.spaceId,
        serverName: server.name ?? 'the server',
        allServers: [for (final s in _list?.servers ?? const <Server>[]) s.spaceId],
        may: () => widget.client.mayShowActivityIn(serverId: server.spaceId),
      ),
    ),
    joinRequests: (server) => showJoinRequestsDialog(context, widget.client, server),
    settings: (server) => _settingsPage(
      server.spaceId,
      SettingsKind.server,
      onEmoji: () => _manageEmoji(ServerEmoji(server.spaceId, server.name ?? context.l.server)),
      onRoles: () => _manageRoles(server.spaceId),
      onDelete: () => _deleteServer(server),
      onAuditLog: () => _auditLog(server.spaceId),
      welcomeChoices: [
        for (final ch in server.channels.followedBy(server.categories.expand((c) => c.channels)))
          if (ch.kind != ChannelKind.voice) (ch.roomId, ch.name ?? 'channel'),
      ],
    ),
    editChannel: (server, category, channel) => _settingsPage(
      channel.roomId,
      channel.kind == ChannelKind.voice ? SettingsKind.voiceChannel : SettingsKind.textChannel,
      serverId: server.spaceId,
      onDelete: () => _serverActions.deleteChannel(server, category, channel),
      onAddMembers: () => showAddMembersDialog(
        context,
        widget.client,
        server,
        roomId: channel.roomId,
        name: channel.kind != ChannelKind.voice ? '#${channel.name ?? 'channel'}' : channel.name ?? 'the channel',
      ),
      places: _places(server, category, channel),
      listing: ChannelListing(
        parentId: category?.spaceId ?? server.spaceId,
        joinsNew: channel.suggested,
        symbol: channel.ownSymbol,
        nsfw: channel.nsfw,
        stage: channel.stage,
        canEdit: category?.canManage ?? server.canManage,
      ),
    ),
    editCategory: (server, category) => _settingsPage(
      category.spaceId,
      SettingsKind.category,
      serverId: server.spaceId,
      onDelete: () => _serverActions.deleteCategory(server, category),
      onAddMembers: () => showAddMembersDialog(
        context,
        widget.client,
        server,
        roomId: category.spaceId,
        name: category.name ?? 'the category',
      ),
    ),
    arrange: (server, item, {into, before}) =>
        _try(() => widget.client.arrange(serverId: server.spaceId, itemId: item, category: into, before: before)),
    invite: (server) => showInviteDialog(context, widget.client, server),
    share: (server) => shareServer(context, widget.client, server),
    addMembers: (server, roomId, name) =>
        showAddMembersDialog(context, widget.client, server, roomId: roomId, name: name),
    turnIntoForum: _turnIntoForum,
    inviteToChannel: (server, channel) => showChannelInviteDialog(context, widget.client, server, channel),
    streamFromObs: (server, channel) => showStreamKeyDialog(context, widget.client, channel),
    canGoLive: () => _canGoLive,
    callLink: (server, channel) => showCallLinkDialog(context, widget.client, channel),
    canMakeCallLinks: () => _canMakeCallLinks,
    leaveChannel: (server, channel) => _leaveRoom(
      channel.roomId,
      channel.kind != ChannelKind.voice ? '#${channel.name ?? 'channel'}' : channel.name ?? 'the channel',
      listed: !channel.private,
    ),
    serverProfile: (server) async {
      await showServerProfileDialog(context, widget.client, server);
      if (mounted) setState(() => _membersVersion++);
    },
    createChannel: (server, category) async {
      final id = await showCreateChannelDialog(
        context,
        categoryName: category?.name,
        create: (name, kind, private, lasts) => widget.client.createChannel(
          serverId: server.spaceId,
          category: category?.spaceId,
          name: name,
          kind: kind,
          private: private,
          expires: lasts == null ? null : BigInt.from(DateTime.now().add(lasts).millisecondsSinceEpoch),
        ),
      );
      if (id != null && mounted) _openServerRoom(id);
    },
    createCategory: (server) => showCreateCategoryDialog(
      context,
      create: (name, private) => widget.client.createCategory(serverId: server.spaceId, name: name, private: private),
    ),
    deleteChannel: (server, category, channel) async {
      final name = channel.kind != ChannelKind.voice ? '#${channel.name ?? 'channel'}' : channel.name ?? 'the channel';
      final sure = await confirmDanger(
        context,
        title: context.l.deleteChannel,
        body: context.l.areYouSureYouWantTo(name),
        action: context.l.deleteChannel,
      );
      if (!sure) return;
      _leaveIfOpen(channel.roomId);
      await _try(
        () => widget.client.deleteChannel(parent: category?.spaceId ?? server.spaceId, channelId: channel.roomId),
      );
    },
    deleteCategory: (server, category) async {
      final sure = await confirmDanger(
        context,
        title: context.l.deleteCategory,
        body:
            'Are you sure you want to delete ${category.name ?? 'this category'}? Its channels stay, at the top of the server.',
        action: context.l.deleteCategory,
      );
      if (!sure) return;
      await _try(() => widget.client.deleteCategory(serverId: server.spaceId, categoryId: category.spaceId));
    },
    leave: (server) async {
      final name = server.name ?? 'this server';
      final sure = await confirmDanger(
        context,
        title: context.l.leave2(name),
        body: context.l.areYouSureYouWantTo2(name),
        action: context.l.leaveServer,
      );
      if (!sure || !mounted) return;
      _closeServer(server);
      await _try(() => widget.client.leaveServer(serverId: server.spaceId));
    },
  );

  /// Closes [server] and whatever of it is open, as it goes.
  void _closeServer(Server server) {
    final rooms = {
      server.spaceId,
      ...server.channels.map((c) => c.roomId),
      ...server.categories.expand((c) => c.channels.map((ch) => ch.roomId)),
    };
    setState(() {
      if (_serverId == server.spaceId) _serverId = null;
      if (rooms.contains(_room?.roomId) || _room?.serverId == server.spaceId) {
        _room = null;
        _mobileChat = false;
      }
    });
  }

  Future<void> _deleteServer(Server server) async {
    if (!await confirmServerDeletion(context, name: server.name ?? 'this server') || !mounted) return;
    _closeServer(server);
    await _try(() => widget.client.deleteServer(serverId: server.spaceId));
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(shownText(message))));
  }

  void _verify() => showDialog<void>(
    context: context,
    builder: (_) => VerifyDialog(client: widget.client),
  );

  @override
  Widget build(BuildContext context) {
    final parts = AppearanceScope.maybeOf(context)?.value.titleParts ?? TitlePart.standard;
    if (!setEquals(parts, _titleParts)) _titleParts = parts;
    _showBadge();
    return _home(context);
  }

  Widget _home(BuildContext context) => SavedScope(
    saved: _saved,
    child: FavouriteGifsScope(
      favourites: _favouriteGifs,
      child: ForwardScope(
        forward: _forward,
        child: CatchUpScope(
          rooms: _unreadRooms.length,
          onOpen: _openCatchUp,
          // Shrunk into a window over other apps, only the call shows;
          // the rest stays as it was beneath, for coming back.
          child: ValueListenableBuilder<bool>(
            valueListenable: inPictureInPicture,
            child: Builder(builder: _build),
            builder: (context, shrunk, home) {
              final call = shrunk ? _voice.roomId : null;
              return Stack(
                children: [
                  Offstage(offstage: call != null, child: home),
                  if (call != null)
                    Positioned.fill(
                      child: ListenableBuilder(
                        listenable: _voice,
                        builder: (context, _) => switch (_voice.roomId) {
                          final roomId? => CallStage(voice: _voice, roomId: roomId, pictureInPicture: true),
                          null => const ColoredBox(color: Colors.black),
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );

  void _forward(BuildContext context, String roomId, String eventId, String preview) {
    final list = _list;
    if (list == null) return;
    showForwardDialog(context, client: widget.client, list: list, roomId: roomId, eventId: eventId, preview: preview);
  }

  Widget _build(BuildContext context) {
    final c = context.colors;
    _savePlace();
    return OpenedOnceScope(
      opened: _openedOnce,
      child: MediaScope(
        cache: _media,
        child: TranscriptScope(
          transcripts: _transcripts,
          child: PresenceScope(
            store: _presence,
            child: ProfileScope(
              store: _profiles,
              child: UserTagScope(
                store: _userTags,
                server: _server?.spaceId,
                serverName: _server?.name,
                child: RecentEmojiScope(
                  store: _recentEmoji,
                  child: VoiceScope(
                    voice: _voice,
                    child: SuperReactionScope(
                      reactions: _supers,
                      child: Focus(
                        // Last in line for keys: Escape here marks read.
                        focusNode: _homeFocus,
                        onKeyEvent: _markReadKey,
                        child: ThemeWash(
                          child: Scaffold(
                            // A gradient theme's wash shows through, veiled by each pane.
                            backgroundColor: c.wash == null ? c.rail : Colors.transparent,
                            body: SidewaysCall(
                              voice: _voice,
                              phone: onPhone,
                              child: SafeArea(
                                child: LayoutBuilder(
                                  builder: (context, constraints) {
                                    final mobile = constraints.maxWidth < _mobileBreakpoint;
                                    final sidebar = Stack(
                                      children: [
                                        Row(
                                          children: [
                                            ValueListenableBuilder(
                                              valueListenable: _folders ?? _noFolders,
                                              builder: (context, folders, _) => ServerRail(
                                                servers: _list?.servers ?? const [],
                                                folders: folders,
                                                onFoldersChanged: _folders?.change,
                                                directMessages: _list?.directMessages ?? const [],
                                                pinnedDms: _list?.pinnedDms ?? const [],
                                                dmActions: _dmActions,
                                                invites: _list?.invites.length ?? 0,
                                                catchUp: _unreadRooms.length,
                                                selected: _serverId,
                                                onSelect: (id) {
                                                  _settlePlace();
                                                  setState(() => _serverId = id);
                                                },
                                                onOpenDm: _openHomeRoom,
                                                onAddServer: _addServer,
                                                onDiscover: _discover,
                                                actions: _serverActions,
                                                onMoveServer: (id, before) =>
                                                    widget.client.moveServer(serverId: id, before: before),
                                                account: switch (widget.accounts) {
                                                  final accounts? when accounts.accounts.length > 1 =>
                                                    AccountRailButton(choices: accounts),
                                                  _ => null,
                                                },
                                              ),
                                            ),
                                            Expanded(
                                              child: Container(
                                                decoration: BoxDecoration(
                                                  color: c.sidebarFill,
                                                  borderRadius: mobile
                                                      ? null
                                                      : const BorderRadius.only(topLeft: Radius.circular(12)),
                                                  border: Border(
                                                    left: BorderSide(color: c.border),
                                                    top: BorderSide(color: c.border),
                                                  ),
                                                ),
                                                clipBehavior: Clip.antiAlias,
                                                child: _sidebarContent(mobile: mobile),
                                              ),
                                            ),
                                          ],
                                        ),
                                        Positioned(
                                          left: 8,
                                          right: 8,
                                          bottom: 8,
                                          child: ListenableBuilder(
                                            // Our status and pause, set here or by the tray.
                                            listenable: Listenable.merge([_voice, _presence]),
                                            builder: (context, _) => UserPanel(
                                              above: switch (_voice.state) {
                                                null => null,
                                                final state => VoicePanel(
                                                  voice: _voice,
                                                  channelName: _callPlace(state.roomId),
                                                  onOpen: () => _openCall(state.roomId),
                                                  framed: false,
                                                ),
                                              },
                                              userId: widget.client.userId() ?? '',
                                              profile: _profile,
                                              verified: _security?.verified ?? true,
                                              onVerify: _verify,
                                              onLogout: widget.onLogout,
                                              onSwitchAccount: switch (widget.accounts) {
                                                final accounts? => () => showAccountSwitcher(context, accounts),
                                                null => null,
                                              },
                                              othersWaiting: switch (widget.accounts) {
                                                final accounts? => Waiting(
                                                  mentions: accounts.othersMentions,
                                                  unread: accounts.othersUnread,
                                                ),
                                                null => Waiting.none,
                                              },
                                              status: _card?.status,
                                              playing: _activityChoices.underNameOf(
                                                _playing,
                                                hasStatus: _card?.status != null,
                                              ),
                                              presence: _presence.status,
                                              onPresence: _presence.setStatus,
                                              presenceUnshared: _presence.unshared,
                                              pausedUntil: _presence.pausedUntil,
                                              onPause: _pauseNotifications,
                                              serverFlair: switch (parseHexColor(_server?.accentColor)) {
                                                final accent? => serverColor(accent, c),
                                                null => null,
                                              },
                                              flair: parseHexColor(_card?.accentColor),
                                              onShowProfile: _showOwnProfile,
                                              onEditProfile: _editProfile,
                                              onSetStatus: _setStatus,
                                              onSettings: () => Navigator.of(context).push(
                                                mediaRoute<void>(
                                                  context,
                                                  cache: _media,
                                                  (_) => SettingsScreen(
                                                    client: widget.client,
                                                    onEditProfile: _editProfile,
                                                    onVerify: _verify,
                                                    recovery: _security?.recovery,
                                                    accounts: widget.accounts,
                                                    onAccountDeleted: widget.onAccountDeleted,
                                                    meetings: _meetings,
                                                    onSignOut: widget.onLogout,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    );
                                    final invite = _invite;
                                    final room = _room;
                                    final back = mobile ? () => setState(() => _mobileChat = false) : null;
                                    final chat = invite != null
                                        ? InviteView(
                                            key: ValueKey(invite.roomId),
                                            invite: invite,
                                            onAccept: () => _acceptInvite(invite),
                                            onDecline: ({required block}) => _declineInvite(invite, block: block),
                                            onReport: (reason) => _reportInvite(invite, reason),
                                            onBack: back,
                                            look: () => widget.client.serverLook(serverId: invite.roomId),
                                          )
                                        : room != null && room.events && _serverById(room.roomId) != null
                                        ? ServerEventsView(
                                            key: ValueKey('events:${room.roomId}'),
                                            client: widget.client,
                                            server: _serverById(room.roomId)!,
                                            me: widget.client.userId(),
                                            onOpenChannel: (id) {
                                              final ch = _channelsOf(room.roomId)
                                                  .where((c) => c.roomId == id)
                                                  .firstOrNull;
                                              if (ch != null) _openChannel(ch);
                                            },
                                            onLoaded: (events) => _gotUpcoming(room.roomId, events),
                                            onChanged: () {
                                              unawaited(_loadUpcoming(room.roomId));
                                              unawaited(_eventReminders?.check());
                                            },
                                            onBack: back,
                                          )
                                        : room != null && room.guide && _serverById(room.roomId) != null
                                        ? ServerGuideView(
                                            key: ValueKey('guide:${room.roomId}'),
                                            client: widget.client,
                                            server: _serverById(room.roomId)!,
                                            onOpenChannel: _openChannel,
                                            onEdit: _serverById(room.roomId)!.canManage
                                                ? () => _editGuide(_serverById(room.roomId)!)
                                                : null,
                                            onBack: back,
                                          )
                                        : room != null && room.upcoming
                                        ? UpcomingEventsView(
                                            key: const ValueKey('upcoming'),
                                            client: widget.client,
                                            servers: _list?.servers ?? const [],
                                            me: widget.client.userId(),
                                            onBack: back,
                                          )
                                        : room != null && room.unreads
                                        ? CatchUpView(
                                            key: const ValueKey('unreads'),
                                            calls: CatchUpCalls.of(widget.client),
                                            place: _unreadPlace,
                                            refreshKey: _unreadKey,
                                            roomName: _roomName,
                                            onMatrixLink: _openMatrixLink,
                                            onOpen: _openMessage,
                                            onOpenRoom: _openAt,
                                            onBack: back,
                                          )
                                        : room != null && room.friends
                                        ? FriendsView(
                                            key: const ValueKey('friends'),
                                            list:
                                                _list ??
                                                const ServerList(
                                                  servers: [],
                                                  orphans: [],
                                                  directMessages: [],
                                                  closedDirectMessages: [],
                                                  pinnedDms: [],
                                                  invites: [],
                                                  friends: [],
                                                  appChats: [],
                                                ),
                                            calls: FriendCalls.of(widget.client),
                                            onMessage: _openDm,
                                            activeNow: ({required inline}) => ActiveNow(
                                              inline: inline,
                                              friends: [
                                                for (final r in friendRows(_list ?? _noServers))
                                                  if (r.standing == FriendStanding.friends) r,
                                              ],
                                              card: (userId) => widget.client.userCard(userId: userId),
                                              roomName: _roomName,
                                              onOpenRoom: (room) => _openFromDesktop(room),
                                              onJoin: desktopSupported ? _joinGame : null,
                                            ),
                                            onBack: back,
                                          )
                                        : room != null && room.saved
                                        ? SavedView(
                                            key: const ValueKey('saved'),
                                            client: widget.client,
                                            saved: _saved,
                                            placeName: _savedMessagePlace,
                                            onOpen: _openMessage,
                                            onBack: back,
                                          )
                                        : room != null && room.mentions
                                        ? MentionsInbox(
                                            key: ValueKey('mentions:${room.roomId}'),
                                            client: widget.client,
                                            rooms: room.roomId == _allMentions
                                                ? null
                                                : {..._channelsOf(room.roomId).map((c) => c.roomId)},
                                            scope: room.roomId == _allMentions ? null : _roomName(room.roomId),
                                            place: _mentionPlace,
                                            // Any room read or newly mentioned in, not
                                            // only the total changing: a read and a new
                                            // mention at once leave the total as it was.
                                            refreshKey: Object.hash(_unreadMentions, _unreadKey),
                                            onOpen: _openMention,
                                            onBack: back,
                                          )
                                        : _Conversation(
                                            client: widget.client,
                                            room: _room,
                                            onMessage: _messageMember,
                                            onEditProfile: _editProfile,
                                            onSetStatus: _setStatus,
                                            packsVersion: _packsVersion,
                                            membersVersion: _membersVersion,
                                            channels: _channelsOf(_room?.serverId),
                                            resolveRoom: _roomName,
                                            onMatrixLink: _openMatrixLink,
                                            onOpenMessage: _openMessage,
                                            onOpenServer: _openServer,
                                            onAuditLog: _auditLog,
                                            onFollow: _followFor(_room),
                                            onOpenNewVersion: _openWhenListed,
                                            onOpenEarlierVersion: _openEarlierVersion,
                                            onBack: back,
                                            followed: _followed,
                                            threadRequests: _threadRequests,
                                            shownThread: _shownThread,
                                          );

                                    final inChat = mobile && _mobileChat && (room != null || invite != null);
                                    // Back on a phone goes from a conversation to the list first.
                                    return PopScope(
                                      canPop: !inChat,
                                      onPopInvokedWithResult: (didPop, _) {
                                        if (!didPop) setState(() => _mobileChat = false);
                                      },
                                      child: RoomWindowsAnchor(
                                        builder: _roomWindow,
                                        child: Column(
                                          children: [
                                            if (_sync case SyncStatus_Failed(:final message))
                                              _SyncBanner(message: message),
                                            if (_sync case SyncStatus_Reconnecting(:final message)
                                                when _showReconnecting)
                                              _ReconnectingBanner(error: message),
                                            if (_keysChanged)
                                              KeysChangedBanner(onSignInAgain: widget.onLogout)
                                            else if (_security case final security?
                                                when !security.verified && security.recovery != Recovery.unknown)
                                              VerifyBanner(client: widget.client, security: security),
                                            if (_newSessions.firstOrNull case final session?)
                                              NewSessionBanner(
                                                client: widget.client,
                                                session: session,
                                                canVerify: _security?.verified ?? false,
                                                onReview: () => Navigator.of(context).push(
                                                  MaterialPageRoute<void>(
                                                    builder: (_) =>
                                                        SessionsScreen(client: widget.client, onVerify: _verify),
                                                  ),
                                                ),
                                              ),
                                            if (_handoffs.firstOrNull case final handoff?)
                                              HandoffBanner(
                                                key: ValueKey('handoff-${handoff.roomId}-${handoff.new_}'),
                                                handoff: handoff,
                                                answer: (accept) => widget.client.answerHandoff(
                                                  roomId: handoff.roomId,
                                                  new_: handoff.new_,
                                                  accept: accept,
                                                ),
                                              ),
                                            if (_historyAsks.firstOrNull case final ask?)
                                              HistoryAskBanner(
                                                key: ValueKey('history-ask-${ask.requestId}'),
                                                ask: ask,
                                                answer: (send) => widget.client.answerHistoryAsk(
                                                  requestId: ask.requestId,
                                                  send: send,
                                                ),
                                              ),
                                            if (_update case final update?)
                                              UpdateBanner(
                                                update: update,
                                                onDismiss: () {
                                                  UpdateCheck.dismiss(update);
                                                  setState(() => _update = null);
                                                },
                                              ),
                                            // The sidebar's voice panel is out of sight in a conversation.
                                            IncomingCallCard(voice: _voice, place: _callPlace, onAnswer: _answer),
                                            if (inChat) CallBar(voice: _voice, place: _callPlace, onOpen: _openCall),
                                            Expanded(
                                              child: Stack(
                                                children: [
                                                  Positioned.fill(
                                                    child: mobile
                                                        ? SwipePanes(
                                                            sidebar: sidebar,
                                                            chat: _room != null || invite != null ? chat : null,
                                                            showChat: _mobileChat,
                                                            onShowChat: (show) => setState(() => _mobileChat = show),
                                                          )
                                                        : Row(
                                                            children: [
                                                              SizedPanel(
                                                                panel: Panel.channels,
                                                                edge: AxisDirection.right,
                                                                extra: _railWidth,
                                                                child: sidebar,
                                                              ),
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
                                                  // What's still playing once its message is out of sight.
                                                  const Positioned(right: 16, bottom: 84, child: MiniPlayer()),
                                                  // The call we're in, while its channel isn't the one on screen.
                                                  if (!mobile)
                                                    Positioned.fill(
                                                      child: ListenableBuilder(
                                                        listenable: Listenable.merge([_voice, CallWindow.instance]),
                                                        builder: (context, _) {
                                                          final window = CallWindow.instance;
                                                          final callRoom = _voice.roomId;
                                                          final place = callRoom == null ? null : _callPlace(callRoom);
                                                          // Its window goes with the call.
                                                          if (callRoom == null && window.isOpen) {
                                                            WidgetsBinding.instance.addPostFrameCallback(
                                                              (_) => window.bringBack(),
                                                            );
                                                          }
                                                          window.setTitle(callWindowTitle(place));
                                                          return CallWindowAnchor(
                                                            builder: (_) => CallWindowView(
                                                              voice: _voice,
                                                              theme: Theme.of(context),
                                                              place: place,
                                                            ),
                                                            child: switch (callRoom) {
                                                              final callRoom?
                                                                  when _room?.roomId != callRoom && !window.isOpen =>
                                                                CallPopOut(
                                                                  voice: _voice,
                                                                  place: place!,
                                                                  onOpen: () => _openCall(callRoom),
                                                                  onPopOut: window.supported
                                                                      ? () => window.popOut(callWindowTitle(place))
                                                                      : null,
                                                                ),
                                                              _ => const SizedBox.shrink(),
                                                            },
                                                          );
                                                        },
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Search from the list, on a phone: a server's channels or everything.
  Future<void> _searchPage(Server? server) async {
    final channels = [
      if (server != null)
        for (final ch in [...server.channels, ...server.categories.expand((c) => c.channels)])
          if (ch.joined) ch,
    ];
    final members = server == null || channels.isEmpty
        ? const <Member>[]
        : await widget.client
              .members(roomId: channels.first.roomId, serverId: server.spaceId)
              .then((groups) => [for (final g in groups) ...g.members])
              .catchError((Object _) => const <Member>[]);
    if (!mounted) return;
    final everywhere = (label: 'Everywhere', rooms: <String>[]);
    Navigator.of(context).push(
      mediaRoute<void>(
        context,
        cache: _media,
        (page) => Scaffold(
          backgroundColor: context.colors.chat,
          body: SafeArea(
            child: SearchPanel(
              client: widget.client,
              scopes: [
                if (server != null)
                  (label: server.name ?? context.l.thisServer, rooms: [for (final ch in channels) ch.roomId]),
                everywhere,
              ],
              members: members,
              channels: {
                for (final ch in channels)
                  if (ch.name != null) ch.name!.toLowerCase(): ch.roomId,
              },
              placeOf: (m) => switch (_roomName(m.roomId)) {
                final name? => '#$name',
                null => m.roomName ?? (m.isDirect ? m.senderName : context.l.conversation),
              },
              onClose: () => Navigator.pop(page),
              onOpen: (m) {
                Navigator.pop(page);
                _openMessage(m);
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _sidebarContent({required bool mobile}) {
    final list = _list;
    if (list == null) return const Center(child: CircularProgressIndicator());
    final server = _server;
    if (server != null) {
      final activity = _room?.kind == TimelineKind.serverActivity && _room?.roomId == server.spaceId;
      final mentions = (_room?.mentions ?? false) && _room?.roomId == server.spaceId;
      final guide = (_room?.guide ?? false) && _room?.roomId == server.spaceId;
      final events = (_room?.events ?? false) && _room?.roomId == server.spaceId;
      final loaded = _upcoming[server.spaceId];
      if (loaded == null || clock().difference(loaded.at) >= _upcomingFresh) {
        // Shown as it was meanwhile; nothing yet the first time.
        _upcoming[server.spaceId] = (events: loaded?.events ?? const [], at: clock());
        WidgetsBinding.instance.addPostFrameCallback((_) => _loadUpcoming(server.spaceId));
      }
      final upcoming = upcomingOf(_upcoming[server.spaceId]!.events, clock());
      _upcomingShown = upcoming;
      return ChannelList(
        server: server,
        ownGroups: _ownGroups,
        selected: activity || mentions || guide || events ? null : _room?.roomId,
        eventsSelected: events,
        onEvents: () => _openRoom(_OpenRoom.events(server.spaceId)),
        upcomingEvents: upcoming.count,
        liveEvent: upcoming.live,
        guideSelected: guide,
        onGuide: () => _openRoom(_OpenRoom.guide(server.spaceId)),
        counts: ServerCounts(client: widget.client, server: server, fontSize: 11),
        onSelect: _openChannel,
        activitySelected: activity,
        mentionsSelected: mentions,
        onMentions: () => _openRoom(_OpenRoom.mentions(server.spaceId)),
        onSearch: mobile ? () => _searchPage(server) : null,
        notify: _notify,
        onEmoji: () => _manageEmoji(ServerEmoji(server.spaceId, server.name ?? context.l.server)),
        actions: _serverActions,
        flair: parseHexColor(_card?.accentColor),
        followed: _followed,
        shownThread: _shownThread,
        onOpenThread: (channel, rootId, title) => _openFollowedThread(channel.roomId, rootId, title),
        onJoinNewVersion: () async => _openWhenListed(await widget.client.joinNewVersion(roomId: server.spaceId)),
        onActivity: () => _openRoom(
          _OpenRoom(
            roomId: server.spaceId,
            name: context.l.activity,
            kind: TimelineKind.serverActivity,
            serverId: server.spaceId,
          ),
        ),
      );
    }
    final mentions = _room?.mentions ?? false;
    return HomeList(
      list: list,
      me: widget.client.userId(),
      chatFolders: _chatFolders,
      selected: mentions || (_room?.saved ?? false) || (_room?.unreads ?? false) || (_room?.friends ?? false)
          ? null
          : _inviteId ?? _room?.roomId,
      friendsSelected: _room?.friends ?? false,
      onFriends: () => _openRoom(_OpenRoom.friends()),
      mentionsSelected: mentions && _room?.roomId == _allMentions,
      unreadMentions: _unreadMentions,
      onMentions: () => _openRoom(_OpenRoom.mentions(_allMentions)),
      unreadsSelected: _room?.unreads ?? false,
      unreadRooms: _unreadRooms.length,
      onUnreads: _openCatchUp,
      banner: switch (_welcomeAway) {
        final away? when _unreadRooms.isNotEmpty => WelcomeBack(
          away: away,
          news: _newSince,
          onCatchUp: _openCatchUp,
          onDismiss: () => setState(() => _welcomeAway = null),
        ),
        _ => null,
      },
      savedSelected: _room?.saved ?? false,
      onSaved: () => _openRoom(_OpenRoom.saved()),
      upcomingSelected: _room?.upcoming ?? false,
      onUpcoming: () => _openRoom(_OpenRoom.upcoming()),
      onSearch: mobile ? () => _searchPage(null) : null,
      onOpen: _openHomeRoom,
      onInvite: _showInvite,
      onAccept: _acceptInvite,
      onDecline: _declineInvite,
      onNewMessage: _newMessage,
      onFind: _quickSwitcher,
      notify: _notify,
      dmActions: _dmActions,
      onLeaveRoom: (room) => _leaveRoom(room.roomId, room.name ?? 'this room', listed: false, channel: false),
      otherDms: _otherDms(),
      onOpenOther: (dm) => widget.accounts?.onOpenRoom?.call(dm.account.id, dm.room.roomId),
      onAddPeople: (room) =>
          showRoomInviteDialog(context, widget.client, roomId: room.roomId, name: room.name ?? room.roomId),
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
    this.onMessage,
    this.onEditProfile,
    this.onSetStatus,
    this.onOpenMessage,
    this.onOpenServer,
    this.onAuditLog,
    this.onFollow,
    this.onOpenNewVersion,
    this.onOpenEarlierVersion,
    this.packsVersion = 0,
    this.membersVersion = 0,
    this.followed,
    this.threadRequests,
    this.shownThread,
  });

  final MiscordClient client;
  final FollowedThreads? followed;
  final ValueListenable<ThreadRequest?>? threadRequests;
  final ValueNotifier<ShownThread?>? shownThread;
  final ValueChanged<String>? onOpenServer;
  final ValueChanged<String>? onAuditLog;
  final VoidCallback? onFollow;
  final ValueChanged<String>? onOpenNewVersion;
  final ValueChanged<String>? onOpenEarlierVersion;
  final _OpenRoom? room;
  final ValueChanged<MessageNotification>? onOpenMessage;
  final int packsVersion;
  final int membersVersion;
  final ValueChanged<Member>? onMessage;
  final VoidCallback? onEditProfile;
  final void Function(BuildContext context)? onSetStatus;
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
        color: c.chatFill,
        child: Column(
          children: [
            const RoomHeader(name: null),
            Expanded(
              child: Center(
                child: Text(context.l.pickAChannelToStartChatting, style: TextStyle(color: c.textFaint)),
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
      forum: room.forum,
      docs: room.docs,
      kind: room.kind,
      resolveRoom: resolveRoom,
      channels: channels,
      onMatrixLink: onMatrixLink,
      onBack: onBack,
      onMessage: onMessage,
      onEditProfile: onEditProfile,
      onSetStatus: onSetStatus,
      packsVersion: packsVersion,
      membersVersion: membersVersion,
      direct: room.direct,
      group: room.group,
      selfNote: room.selfNote,
      openThread: room.thread,
      reveal: room.reveal,
      followed: followed,
      threadRequests: threadRequests,
      shownThread: shownThread,
      onOpenMessage: onOpenMessage,
      onOpenServer: onOpenServer,
      onAuditLog: onAuditLog,
      onFollow: onFollow,
      onOpenNewVersion: onOpenNewVersion,
      onOpenEarlierVersion: onOpenEarlierVersion,
    );
  }
}

/// The connection dropped and sync is trying again by itself.
class _ReconnectingBanner extends StatelessWidget {
  const _ReconnectingBanner({required this.error});

  final String error;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: error,
      child: Container(
        width: double.infinity,
        color: c.elevated,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox.square(dimension: 12, child: CircularProgressIndicator(strokeWidth: 2, color: c.textMuted)),
            const SizedBox(width: 8),
            Text(context.l.reconnecting, style: TextStyle(color: c.textMuted, fontSize: 13)),
          ],
        ),
      ),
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
      color: c.mentionFill,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Text(
        context.l.syncStopped(message),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Colors.white),
      ),
    );
  }
}

/// What our API asks, done as the home screen's own controls would.
class _HomeDesktop implements DesktopControls {
  _HomeDesktop(this._home);

  final _HomeScreenState _home;

  @override
  void mute(bool? on) => _home._voice.setMuted(on ?? !_home._voice.muted);

  @override
  void deafen(bool? on) => _home._voice.setDeafened(on ?? !_home._voice.deafened);

  @override
  void talk(bool on) => _home._voice.talk(on);

  @override
  void leave() => unawaited(_home._voice.leave());

  @override
  void status(String status) => unawaited(
    _home._presence.setStatus(switch (status) {
      'idle' => PresenceStatus.idle,
      'dnd' => PresenceStatus.busy,
      'invisible' => PresenceStatus.invisible,
      _ => PresenceStatus.online,
    }),
  );

  @override
  void playing(String? name, String? details) => _home.widget.client.setToldPlaying(name: name, details: details);

  @override
  void open(String room, {String? token}) => _home._openFromDesktop(room, token: token);

  @override
  void call(String room) => _home._openFromDesktop(room, call: true);

  @override
  void show() => unawaited(AppWindow.show());

  @override
  void phone(bool on, String caller) => _home._phoneCalls.phone(on, DesktopPrefs.phone.value);

  @override
  void desktopQuiet(bool on) => _home._quiet.desktop(on);

  @override
  void media(bool? play) {
    final player = NowPlaying.instance.current?.player;
    if (player == null) return;
    unawaited(switch (play) {
      true => player.play(),
      false => player.pause(),
      null => player.playOrPause(),
    });
  }

  @override
  void locked(bool on) {
    _home._locked = on && DesktopPrefs.idleOnLock.value;
    _home._setAway();
  }
}
