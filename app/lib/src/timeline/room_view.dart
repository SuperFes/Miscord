import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../disappearing.dart';
import '../sensitive.dart';
import '../blocking.dart';
import '../followed_threads.dart';
import '../links.dart';
import '../media.dart';
import '../presence.dart';
import '../rust/api/upgrades.dart';
import '../rust/api/client.dart';
import '../rust/api/timeline_types.dart';
import '../channel_symbols.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../voice.dart' show Voice, VoiceScope;
import '../widgets/catch_up.dart' show CatchUpButton;
import '../widgets/call_stage.dart';
import '../widgets/avatar.dart';
import '../widgets/dm_profile.dart';
import '../widgets/identity_warnings.dart';
import '../widgets/profile_card.dart';
import '../widgets/moderation.dart';
import '../widgets/moved_banner.dart';
import '../widgets/panel_sizes.dart';
import '../widgets/roles.dart';
import '../widgets/voice_widgets.dart' show DmCallButton, VoiceChannelCard;
import 'composer.dart';
import 'message_list.dart';
import 'pins.dart';
import 'search.dart';
import 'thread_reads.dart';
import 'media_gallery.dart';
import 'threads.dart';
import 'effects.dart';
import 'room_activity.dart';
import 'timeline_controller.dart';
import '../rust/api/forum.dart' show ForumTag;
import 'docs.dart';
import 'forum.dart';
import 'uploads.dart';
import '../errors.dart';
import '../channel_backgrounds.dart';
import '../l10n.dart';

/// Below this width the member list opens as a sheet instead of a column.
const _memberColumnMinWidth = 900.0;

/// A room's conversation: header, messages, composer and member list.
class RoomView extends StatefulWidget {
  const RoomView({
    super.key,
    required this.client,
    required this.roomId,
    required this.name,
    required this.voice,
    this.forum = false,
    this.docs = false,
    required this.kind,
    required this.resolveRoom,
    this.topic,
    this.serverId,
    this.channels = const [],
    this.onMatrixLink,
    this.onBack,
    this.onMessage,
    this.onEditProfile,
    this.onSetStatus,
    this.packsVersion = 0,
    this.membersVersion = 0,
    this.direct = false,
    this.group = false,
    this.selfNote = false,
    this.openThread,
    this.reveal,
    this.followed,
    this.threadRequests,
    this.shownThread,
    this.onOpenMessage,
    this.onOpenServer,
    this.onAuditLog,
    this.onFollow,
    this.onOpenNewVersion,
    this.onOpenEarlierVersion,
  });

  final MiscordClient client;
  final String roomId;
  final String name;
  final String? topic;
  final bool voice;

  /// A forum, as the channel list knows it: its board shows at once, and
  /// the room's own state says from then on.
  final bool forum;

  /// A docs channel: its pages, not its messages.
  final bool docs;
  final TimelineKind kind;

  /// The server this room belongs to, whose roles name the member groups.
  final String? serverId;
  final String? Function(String roomId) resolveRoom;

  /// The server's channels, for `#` suggestions.
  final List<Channel> channels;

  /// Opens a room a message links to; false if it isn't one we know.
  final bool Function(MatrixLink link)? onMatrixLink;
  final VoidCallback? onBack;

  /// Opens a DM with someone from the member list.
  final ValueChanged<Member>? onMessage;

  /// Opens the profile editor, from our own card.
  final VoidCallback? onEditProfile;

  /// Opens the status box, from our own card.
  final void Function(BuildContext context)? onSetStatus;

  /// Changes when packs may have changed, to load them again.
  final int packsVersion;

  /// Changes when roles may have changed, to load the members again.
  final int membersVersion;

  /// A DM, and whether it's a group one.
  final bool direct;
  final bool group;

  /// The note to self: a DM with only us in it, so no call or profile.
  final bool selfNote;

  /// A thread (its root's ID) to open once the room is showing.
  final String? openThread;

  /// The threads we follow: following one here lists it in the channel
  /// list, and the channel's thread reads are shared with it.
  final FollowedThreads? followed;

  /// Threads to open, from the channel list: those for this room open here.
  final ValueListenable<ThreadRequest?>? threadRequests;

  /// Set to the thread open beside the channel, for the channel list.
  final ValueNotifier<ShownThread?>? shownThread;

  /// A message to scroll to: in [openThread] when there is one, else in the channel.
  final Reveal? reveal;

  /// Opens a message found by search, wherever it is.
  final ValueChanged<MessageNotification>? onOpenMessage;

  /// Opens a server, from the mutual ones beside a DM.
  final ValueChanged<String>? onOpenServer;

  /// Opens a server's audit log, from its activity feed.
  final ValueChanged<String>? onAuditLog;

  /// Follows this announcement channel into a server of ours; null where
  /// it isn't one.
  final VoidCallback? onFollow;

  /// Opens the version an upgraded room carries on in, once joined.
  final ValueChanged<String>? onOpenNewVersion;

  /// Opens the version an upgraded room was before, for its messages.
  final ValueChanged<String>? onOpenEarlierVersion;

  /// One-to-one DMs show the other person's profile instead of the member
  /// list; there's only the two of you.
  bool get _oneToOne => direct && !group && !selfNote;

  bool get _activity => kind == TimelineKind.serverActivity;

  @override
  State<RoomView> createState() => _RoomViewState();
}

class _RoomViewState extends State<RoomView> {
  /// This channel's symbol, from the server's channels.
  String? get _symbol => widget.channels.where((c) => c.roomId == widget.roomId).firstOrNull?.symbol;

  /// Marked by the server's admins as for adults.
  bool get _nsfw => widget.channels.where((c) => c.roomId == widget.roomId).firstOrNull?.nsfw ?? false;

  /// Whether we've said we're 18 or over; null till known.
  bool? _adultOk;

  /// A DM from someone we share no server with, whose pictures are blurred
  /// if that's chosen.
  bool _strangerDm = false;

  /// Waiting on "18 or over" before an age-restricted channel opens.
  bool get _gated => _nsfw && _adultOk != true;

  Future<void> _checkAdults() async {
    final me = widget.client.userId();
    final ok = me != null && await AdultsOnly.agreed(me);
    if (mounted) setState(() => _adultOk = ok);
  }

  Future<void> _agreeAdults() async {
    if (widget.client.userId() case final me?) await AdultsOnly.agree(me);
    if (mounted) setState(() => _adultOk = true);
  }

  Future<void> _checkStranger(String roomId) async {
    final partner = _partner;
    if (!widget._oneToOne || !blurStrangerPictures.value || partner == null) return;
    try {
      final shares = await widget.client.sharesServer(userId: partner.userId);
      if (mounted && widget.roomId == roomId) setState(() => _strangerDm = !shares);
    } catch (e) {
      debugPrint('shares a server: $e');
    }
  }

  TimelineController? _controller;

  /// Which of this room's threads have replies we haven't read.
  ThreadReads? _threadReads;

  /// The room [_controller] is for, and the message it was opened around.
  String? _controllerRoom;
  String? _around;
  Object? _error;
  List<MemberGroup>? _members;

  /// Where the members' presence is followed from, once they've loaded.
  PresenceStore? _presence;
  Map<String, Member> _memberById = const {};

  /// The server's roles, for giving and taking them from the member list.
  ServerRoles? _roles;
  bool _membersInRooms = true;
  bool _membersInDms = true;

  /// The thread open beside the channel, and whether it came from the list.
  ({String rootId, String title, bool fromList, Reveal? reveal})? _thread;
  bool _threadsOpen = false;

  /// Wide enough for side panels; narrower, they open as pages.
  bool _wide = false;

  /// Custom emoji and sticker packs usable here.
  List<ImagePack> _packs = const [];

  /// The message to scroll the channel to: [RoomView.reveal] at first, then
  /// one too old to scroll back to, once the timeline is opened around it.
  Reveal? _reveal;

  /// The room's pinned messages in the order they were pinned, and
  /// whether we may change them.
  List<String> _pins = const [];
  bool _canPin = false;
  bool _canMentionRoom = false;

  /// What we may post here; everything until we hear otherwise.
  Posting _posting = const Posting(canPost: true, slowMode: 0, exempt: true, canConnect: true);
  bool _canDeleteOthers = false;

  /// A forum's tags; `null` where it's no forum.
  late List<ForumTag>? _forumTags = widget.forum ? const [] : null;

  /// Whether the forum's laid out as a gallery of pictures.
  bool _forumGallery = false;
  StreamSubscription<List<String>>? _pinsSub;
  bool _pinsOpen = false;

  /// The room's activity, beside the conversation (see room_activity.dart).
  bool _activityOpen = false;

  /// Search beside the channel, and what was searched for. It stays open
  /// moving between a server's channels, as results are opened.
  bool _searchOpen = false;
  String _searchQuery = '';

  /// [RoomView.reveal] is for the channel unless it's for a thread.
  Reveal? get _channelReveal => widget.openThread == null ? widget.reveal : null;

  bool get _showMembers => widget._oneToOne ? _membersInDms : _membersInRooms;

  @override
  void initState() {
    super.initState();
    _reveal = _channelReveal;
    widget.threadRequests?.addListener(_threadRequested);
    _open();
    _showRequestedThread();
    _threadRequested();
  }

  /// Opens a requested thread for this room after the next layout, which
  /// decides whether it goes beside the channel or on a page of its own.
  void _threadRequested() {
    final request = widget.threadRequests?.value;
    if (request == null || request.handled || request.roomId != widget.roomId) return;
    request.handled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && request.roomId == widget.roomId) _openThread(request.rootId, request.title);
    });
  }

  @override
  void didUpdateWidget(RoomView old) {
    super.didUpdateWidget(old);
    final moved = old.roomId != widget.roomId || old.kind != widget.kind;
    if (moved || !identical(old.reveal, widget.reveal)) _reveal = _channelReveal;
    if (moved && (widget.serverId == null || old.serverId != widget.serverId)) {
      _searchOpen = false;
      _searchQuery = '';
    }
    if (moved) {
      _open();
    } else {
      if (old.packsVersion != widget.packsVersion) _loadPacks(widget.roomId);
      if (old.forum != widget.forum) _loadForum(widget.roomId);
      if (old.membersVersion != widget.membersVersion) _loadMembers(widget.roomId);
    }
    if (moved || old.openThread != widget.openThread) _showRequestedThread();
    if (old.threadRequests != widget.threadRequests) {
      old.threadRequests?.removeListener(_threadRequested);
      widget.threadRequests?.addListener(_threadRequested);
    }
    if (moved) _threadRequested();
  }

  /// Opens [RoomView.openThread] after the next layout, which decides
  /// whether it goes beside the channel or on a page of its own.
  void _showRequestedThread() {
    final root = widget.openThread;
    if (root == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.openThread == root) _openThread(root, 'Thread', reveal: widget.reveal);
    });
  }

  @override
  void dispose() {
    _lockdownCheck?.cancel();
    _presence?.unfollow(this);
    widget.threadRequests?.removeListener(_threadRequested);
    _pinsSub?.cancel();
    _controller?.dispose();
    if (widget.followed == null) _threadReads?.close();
    super.dispose();
  }

  /// The room's version, and its upgrades either way.
  RoomUpgrade? _upgrade;

  Future<void> _loadUpgrade(String roomId) async {
    try {
      final upgrade = await widget.client.roomUpgrade(roomId: roomId);
      if (mounted && widget.roomId == roomId) setState(() => _upgrade = upgrade);
    } catch (e) {
      debugPrint('room upgrade: $e');
    }
  }

  Future<void> _goToNewVersion() async {
    final upgrade = _upgrade;
    final successor = upgrade?.successor;
    if (upgrade == null || successor == null) return;
    final id = upgrade.successorJoined ? successor : await widget.client.joinNewVersion(roomId: widget.roomId);
    widget.onOpenNewVersion?.call(id);
  }

  Future<void> _open() async {
    final roomId = widget.roomId;
    setState(() {
      _upgrade = null;
      _error = null;
      _members = null;
      _memberById = const {};
      _roles = null;
      _thread = null;
      _threadsOpen = false;
      _pinsOpen = false;
      _activityOpen = false;
      _packs = const [];
      _strangerDm = false;
    });
    _checkAdults();
    if (widget.followed case final followed?) {
      // Shared with the channel list, read again as the channel opens.
      _threadReads = followed.readsFor(roomId)..reload();
    } else {
      _threadReads?.close();
      _threadReads = ThreadReads(
        readAt: (thread) => widget.client.readAt(roomId: roomId, thread: thread),
        me: widget.client.userId(),
        mentions: () async => [
          for (final m in await widget.client.mentions())
            if (m.message.roomId == roomId) m,
        ],
      );
    }
    _watchPins(roomId);
    _loadForum(roomId);
    _loadMembers(roomId);
    _loadPacks(roomId);
    unawaited(_loadUpgrade(roomId));
    unawaited(_loadTimer(roomId));
    await _openTimeline();
  }

  /// The room's disappearing-messages timer, said above the message box.
  int _timer = 0;

  Future<void> _loadTimer(String roomId) async {
    setState(() => _timer = 0);
    if (widget._activity) return;
    try {
      final ms = (await widget.client.disappearingTimer(roomId: roomId))?.toInt() ?? 0;
      if (mounted && widget.roomId == roomId) setState(() => _timer = ms);
    } catch (e) {
      debugPrint('disappearing timer of $roomId: $e');
    }
  }

  /// Opens the live timeline, or with [around] the room's history around
  /// that message.
  Future<void> _openTimeline({String? around}) async {
    final roomId = widget.roomId;
    // Between rooms, nothing shows until the new one is ready; within one,
    // the old timeline (and the composer's draft) stays until the swap.
    final old = _controller;
    final sameRoom = old != null && _controllerRoom == roomId;
    if (!sameRoom) {
      old?.dispose();
      setState(() => _controller = null);
    }
    try {
      final timeline = around == null
          ? await widget.client.openTimeline(roomId: roomId, kind: widget.kind)
          : await widget.client.openTimelineAround(roomId: roomId, kind: widget.kind, eventId: around);
      // The user switched rooms while this one was opening.
      if (!mounted || widget.roomId != roomId) {
        timeline.dispose();
        return;
      }
      final controller = TimelineController(timeline, focused: around != null)
        ..packs = _packs
        ..roles = _mentionableRoles
        ..later = (client: widget.client, roomId: roomId, thread: null);
      if (around != null) controller.onSent = _backToLive;
      setState(() {
        _controller = controller;
        _controllerRoom = roomId;
        _around = around;
        if (around != null) _reveal = Reveal(around);
      });
      // Once the new one shows: until then the old list is still built on
      // the old timeline, and what it runs meanwhile mustn't find it gone.
      if (sameRoom) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    } catch (e) {
      if (!mounted || widget.roomId != roomId) return;
      // What was showing still works; keep it.
      if (sameRoom) {
        _toast(
          around == null
              ? context.l.couldntLoadNewMessages(errorText(e))
              : context.l.couldntLoadThatMessage(errorText(e)),
        );
      } else {
        setState(() => _error = e);
      }
    }
  }

  /// A message too old to scroll back to: show the history around it.
  void _openAround(String eventId) {
    // Already opened around it and still not there: deleted, or never ours to see.
    if ((_controller?.focused ?? false) && _around == eventId) {
      _toast(context.l.couldntFindThatMessage);
      return;
    }
    _openTimeline(around: eventId);
  }

  void _backToLive() {
    _reveal = null;
    _openTimeline();
  }

  /// Held back by a lockdown: asked again now and then, so the box opens
  /// when it's lifted.
  Timer? _lockdownCheck;

  void _followLockdown(String roomId) {
    _lockdownCheck?.cancel();
    _lockdownCheck = null;
    if (_posting.heldUntil == null) return;
    _lockdownCheck = Timer.periodic(const Duration(seconds: 30), (_) async {
      try {
        final posting = await widget.client.posting(roomId: roomId);
        if (!mounted || widget.roomId != roomId) return;
        setState(() => _posting = posting);
        if (posting.heldUntil == null) {
          _lockdownCheck?.cancel();
          _lockdownCheck = null;
        }
      } catch (e) {
        debugPrint('posting in $roomId: $e');
      }
    });
  }

  Future<void> _loadForum(String roomId) async {
    if (widget._activity || widget.direct || widget.voice) {
      setState(() => _forumTags = null);
      return;
    }
    // Until the room says: as the channel list has it.
    setState(() => _forumTags = widget.forum ? const [] : null);
    try {
      final tags = await widget.client.forumTags(roomId: roomId);
      final gallery = tags != null && await widget.client.forumGallery(roomId: roomId);
      if (mounted && widget.roomId == roomId) {
        setState(() {
          _forumTags = tags;
          _forumGallery = gallery;
        });
      }
    } catch (e) {
      debugPrint('forum $roomId: $e');
    }
  }

  Future<void> _setForumGallery(bool gallery) async {
    final was = _forumGallery;
    setState(() => _forumGallery = gallery);
    try {
      await widget.client.setForumGallery(roomId: widget.roomId, gallery: gallery);
    } catch (e) {
      if (mounted) setState(() => _forumGallery = was);
      _toast(errorText(e));
    }
  }

  void _editForumTags() => showForumTagsDialog(
    context,
    tags: _forumTags ?? const [],
    save: (tags) async {
      final roomId = widget.roomId;
      await widget.client.setForumTags(roomId: roomId, tags: tags);
      await _loadForum(roomId);
    },
  );

  Future<void> _watchPins(String roomId) async {
    _pinsSub?.cancel();
    _pinsSub = null;
    _lockdownCheck?.cancel();
    _lockdownCheck = null;
    setState(() {
      _pins = const [];
      _canPin = false;
      _canMentionRoom = false;
      _posting = const Posting(canPost: true, slowMode: 0, exempt: true, canConnect: true);
      _canDeleteOthers = false;
    });
    if (widget._activity) return;
    try {
      _pinsSub = widget.client.watchPins(roomId: roomId).listen((pins) {
        if (mounted && widget.roomId == roomId) setState(() => _pins = pins);
      });
      final can = await widget.client.canPin(roomId: roomId);
      if (mounted && widget.roomId == roomId) setState(() => _canPin = can);
    } catch (e) {
      debugPrint('pins of $roomId: $e');
    }
    try {
      widget.client.posting(roomId: roomId).then((posting) {
        if (mounted && widget.roomId == roomId) {
          setState(() => _posting = posting);
          _followLockdown(roomId);
        }
      }, onError: (Object e) => debugPrint('posting in $roomId: $e'));
      final everyone = await widget.client.canMentionRoom(roomId: roomId);
      if (mounted && widget.roomId == roomId) {
        setState(() => _canMentionRoom = everyone);
        _controller?.roles = _mentionableRoles;
      }
    } catch (e) {
      debugPrint('@room in $roomId: $e');
    }
    try {
      final moderate = await widget.client.canDeleteOthers(roomId: roomId);
      if (mounted && widget.roomId == roomId) setState(() => _canDeleteOthers = moderate);
    } catch (e) {
      debugPrint('moderating $roomId: $e');
    }
  }

  Future<void> _setPinned(String eventId, bool pin) async {
    final roomId = widget.roomId;
    try {
      await widget.client.setPinned(roomId: roomId, eventId: eventId, pinned: pin);
    } catch (e) {
      _toast(pin ? words.couldntPinThatMessage(errorText(e)) : words.couldntUnpinThatMessage(errorText(e)));
      return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(pin ? context.l.messagePinned : context.l.messageUnpinned),
        // Gone after a while, Undo or not, as Flutter keeps those with an
        // action until they're tapped.
        persist: false,
        action: SnackBarAction(
          label: context.l.undo,
          onPressed: () => widget.client
              .setPinned(roomId: roomId, eventId: eventId, pinned: !pin)
              .catchError((Object e) => _toast(words.couldntUndo(errorText(e)))),
        ),
      ),
    );
  }

  PinActions get _pinActions => PinActions(pinned: _pins.toSet(), onPin: _canPin ? _setPinned : null);

  /// Scrolls the channel to a message, opening its history if it's too old.
  void _jumpTo(String eventId) => setState(() => _reveal = Reveal(eventId));

  Widget _pinnedPanel({required VoidCallback onClose, required ValueChanged<String> onJump}) => PinnedPanel(
    key: ValueKey(('pins', widget.roomId)),
    client: widget.client,
    roomId: widget.roomId,
    roomName: widget.name,
    kind: widget.kind,
    pins: _pins,
    onJump: onJump,
    onClose: onClose,
    onUnpin: _canPin ? (id) => _setPinned(id, false) : null,
    resolveRoom: widget.resolveRoom,
    onError: _toast,
    memberOf: _memberOf,
    onMatrixLink: widget.onMatrixLink,
    onShowProfile: _showProfile,
    packs: _packs,
  );

  /// Every joined room: servers, DMs and the rest.
  static final SearchScope _everywhere = (label: 'Everywhere', rooms: <String>[]);

  /// Search covers the server's channels, just this one, or everything.
  List<SearchScope> get _searchScopes {
    final here = (label: widget.direct ? widget.name : '#${widget.name}', rooms: [widget.roomId]);
    final server = widget.serverId;
    if (server == null) return [here, _everywhere];
    final channels = [
      for (final ch in widget.channels)
        if (ch.joined) ch.roomId,
    ];
    return [(label: widget.resolveRoom(server) ?? context.l.thisServer, rooms: channels), here, _everywhere];
  }

  String _placeOf(MessageNotification m) => switch (widget.resolveRoom(m.roomId)) {
    final name? => '#$name',
    null => m.roomName ?? (m.isDirect ? m.senderName : context.l.conversation),
  };

  void _openResult(MessageNotification m) {
    final open = widget.onOpenMessage;
    if (open != null) {
      open(m);
    } else if (m.eventId case final id? when m.roomId == widget.roomId && m.threadRoot == null) {
      _jumpTo(id);
    }
  }

  Widget _searchPanel({required VoidCallback onClose, required ValueChanged<MessageNotification> onOpen}) =>
      SearchPanel(
        key: ValueKey(('search', widget.serverId ?? widget.roomId)),
        // Per account: two can be in the same server.
        memoryKey: '${widget.client.userId()}/${widget.serverId ?? widget.roomId}',
        client: widget.client,
        scopes: _searchScopes,
        query: _searchQuery,
        onQueryChanged: (q) => _searchQuery = q,
        placeOf: _placeOf,
        onOpen: onOpen,
        onClose: onClose,
        members: _memberById.values.toList(),
        channels: {
          for (final ch in widget.channels)
            if (ch.joined && ch.name != null) ch.name!.toLowerCase(): ch.roomId,
        },
      );

  void _openSearch() {
    if (_wide) {
      setState(() {
        _searchOpen = true;
        _pinsOpen = false;
        _activityOpen = false;
        _thread = null;
        _threadsOpen = false;
      });
      return;
    }
    _push(
      (page) => _searchPanel(
        onClose: () => Navigator.pop(page),
        onOpen: (m) {
          Navigator.pop(page);
          _openResult(m);
        },
      ),
    );
  }

  void _toggleActivity() {
    final controller = _controller;
    if (controller == null) return;
    if (_wide) {
      setState(() {
        _searchOpen = false;
        _pinsOpen = false;
        _activityOpen = !_activityOpen;
        _thread = null;
        _threadsOpen = false;
      });
      return;
    }
    _push(
      (page) => RoomActivityPanel(
        controller: controller,
        roomName: widget.name,
        resolveRoom: widget.resolveRoom,
        onClose: () => Navigator.pop(page),
      ),
    );
  }

  void _togglePins() {
    if (_wide) {
      setState(() {
        _searchOpen = false;
        _activityOpen = false;
        _pinsOpen = !_pinsOpen;
        _thread = null;
        _threadsOpen = false;
      });
      return;
    }
    _push(
      (page) => _pinnedPanel(
        onClose: () => Navigator.pop(page),
        onJump: (id) {
          Navigator.pop(page);
          _jumpTo(id);
        },
      ),
    );
  }

  Future<void> _loadPacks(String roomId) async {
    try {
      final packs = await widget.client.imagePacks(roomId: roomId);
      if (!mounted || widget.roomId != roomId) return;
      setState(() => _packs = packs);
      _controller?.packs = packs;
    } catch (e) {
      debugPrint('image packs of $roomId: $e');
    }
  }

  Future<void> _loadMembers(String roomId) async {
    if (widget.serverId case final server?) _loadRoles(roomId, server);
    try {
      final groups = await widget.client.members(roomId: roomId, serverId: widget.serverId);
      if (!mounted || widget.roomId != roomId) return;
      setState(() {
        _members = groups;
        _memberById = {
          for (final g in groups)
            for (final m in g.members) m.userId: m,
        };
      });
      _presence = PresenceScope.read(context)?..follow(this, [..._memberById.keys]);
      _checkStranger(roomId);
    } catch (e) {
      debugPrint('members of $roomId: $e');
      if (mounted && widget.roomId == roomId) setState(() => _members = const []);
    }
  }

  /// Says hi to someone who joined: a wave, mentioning them.
  Future<void> _wave(TimelineController controller, String userId, String name) async {
    try {
      await controller.timeline.send(
        draft: Draft(
          text: '👋 @$name',
          mentions: {'@$name': matrixToUrl(userId)},
          emotes: const {},
          roles: const {},
          silent: false,
        ),
      );
    } catch (e) {
      _toast(words.couldntWave(errorText(e)));
    }
  }

  /// The roles we may mention: those anyone may, or all of them where we
  /// may mention everyone.
  List<ServerRole> get _mentionableRoles => [
    for (final r in _roles?.roles ?? const <ServerRole>[])
      if (!r.everyone && r.members.isNotEmpty && (r.mentionable || _canMentionRoom)) r,
  ];

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(shownText(message))));
  }

  Future<void> _loadRoles(String roomId, String serverId) async {
    try {
      final roles = await widget.client.serverRoles(serverId: serverId);
      if (mounted && widget.roomId == roomId) {
        setState(() => _roles = roles);
        _controller?.roles = _mentionableRoles;
      }
    } catch (e) {
      debugPrint('roles of $serverId: $e');
    }
  }

  Future<void> _setRole(Member member, ServerRole role, bool has) async {
    final server = widget.serverId;
    if (server == null) return;
    try {
      await widget.client.setRoleMembers(serverId: server, roleId: role.id, userIds: [member.userId], has: has);
    } catch (e) {
      _toast(has ? words.couldntGive(role.name, errorText(e)) : words.couldntTakeAway(role.name, errorText(e)));
    }
    if (mounted) _loadMembers(widget.roomId);
  }

  /// Kicks [member] from the server, or bans them, once we're sure.
  Future<void> _remove(Member member, {required bool ban}) async {
    final server = widget.serverId;
    if (server == null) return;
    final removal = await confirmRemoval(context, name: member.name, server: 'the server', ban: ban);
    if (removal == null) return;
    final reason = removal.reason;
    try {
      ban
          ? await widget.client.banMember(serverId: server, userId: member.userId, reason: reason)
          : await widget.client.kickMember(serverId: server, userId: member.userId, reason: reason);
      _toast(ban ? 'Banned ${member.name}.' : 'Kicked ${member.name}.');
    } catch (e) {
      _toast(ban ? words.couldntBan(member.name, errorText(e)) : words.couldntKick(member.name, errorText(e)));
      if (mounted) _loadMembers(widget.roomId);
      return;
    }
    if (removal.purgeHours > 0) {
      try {
        final n = await widget.client.purgeMemberMessages(
          serverId: server,
          userId: member.userId,
          hours: removal.purgeHours,
          reason: reason.trim().isEmpty ? null : reason,
        );
        _toast(words.deletedMessagesFrom(n, member.name));
      } catch (e) {
        _toast(words.couldntDeleteSMessages(member.name, errorText(e)));
      }
    }
    if (mounted) _loadMembers(widget.roomId);
  }

  /// Times [member] out of the server, or lifts their timeout.
  Future<void> _timeout(Member member) async {
    final server = widget.serverId;
    if (server == null) return;
    final lifting = member.timedOutUntil != null;
    final TimeoutChoice? choice = lifting ? (minutes: 0, reason: '') : await confirmTimeout(context, name: member.name);
    if (choice == null) return;
    try {
      await widget.client.timeoutMember(
        serverId: server,
        userId: member.userId,
        minutes: choice.minutes,
        reason: choice.reason.trim().isEmpty ? null : choice.reason,
      );
      _toast(lifting ? words.liftedSTimeout(member.name) : words.timedOut2(member.name));
    } catch (e) {
      _toast(lifting ? words.couldntLiftTheTimeout(errorText(e)) : words.couldntTimeOut(member.name, errorText(e)));
    }
    if (mounted) _loadMembers(widget.roomId);
  }

  Member? _memberOf(String userId) => _memberById[userId];

  void _showProfile(String userId, Offset? at) {
    final member = _memberById[userId];
    final me = userId == widget.client.userId();
    final onMessage = widget.onMessage;
    showProfileCard(
      context,
      client: widget.client,
      user: (userId: userId, name: member?.name, avatarUrl: member?.avatarUrl, role: member?.role),
      at: at,
      onMessage: me || onMessage == null
          ? null
          : () => onMessage(member ?? Member(userId: userId, name: displayName(userId, null))),
      onEdit: me ? widget.onEditProfile : null,
      onSetStatus: me && widget.onSetStatus != null ? () => widget.onSetStatus!(context) : null,
      serverId: widget.serverId,
      onRolesChanged: () {
        if (mounted) _loadMembers(widget.roomId);
      },
    );
  }

  Widget _threadPanel(
    String rootId,
    String title, {
    required VoidCallback onClose,
    VoidCallback? onBack,
    Reveal? reveal,
  }) => ThreadPanel(
    reveal: reveal,
    key: ValueKey(('thread', widget.roomId, rootId)),
    client: widget.client,
    roomId: widget.roomId,
    rootId: rootId,
    title: title,
    roomName: widget.name,
    kind: widget.kind,
    resolveRoom: widget.resolveRoom,
    onClose: onClose,
    onBack: onBack,
    onError: _toast,
    memberOf: _memberOf,
    members: _memberById.values.toList(),
    channels: widget.channels,
    onMatrixLink: widget.onMatrixLink,
    onShowProfile: _showProfile,
    packs: _packs,
    pins: _pinActions,
    deleteOthers: _canDeleteOthers,
    reads: _threadReads,
    followed: widget.followed,
  );

  Widget _threadList({required VoidCallback onClose, required void Function(String rootId, String title) onOpen}) =>
      ThreadListPanel(
        key: ValueKey(('threads', widget.roomId)),
        client: widget.client,
        roomId: widget.roomId,
        roomName: widget.name,
        memberOf: _memberOf,
        onClose: onClose,
        onOpen: onOpen,
        reads: _threadReads,
      );

  void _push(Widget Function(BuildContext page) build) {
    Navigator.of(context).push(
      mediaRoute<void>(
        context,
        (page) => Scaffold(
          backgroundColor: context.colors.chat,
          body: SafeArea(child: build(page)),
        ),
      ),
    );
  }

  /// Tells the channel list which thread is beside the channel, after this
  /// frame, as it may be building too.
  void _showThread(String? rootId) {
    final notifier = widget.shownThread;
    if (notifier == null) return;
    final shown = rootId == null ? null : (roomId: widget.roomId, rootId: rootId);
    if (shown == _shown) return;
    _shown = shown;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) notifier.value = shown;
    });
  }

  ShownThread? _shown;

  /// Open a thread beside the channel, or as its own page on a phone.
  void _openThread(String rootId, String title, {bool fromList = false, Reveal? reveal}) {
    if (_wide) {
      setState(() {
        _thread = (rootId: rootId, title: title, fromList: fromList, reveal: reveal);
        _pinsOpen = false;
        _activityOpen = false;
      });
      return;
    }
    _push((page) => _threadPanel(rootId, title, onClose: () => Navigator.pop(page), reveal: reveal));
  }

  void _toggleThreads() {
    if (_wide) {
      setState(() {
        _threadsOpen = !(_threadsOpen && _thread == null);
        _thread = null;
        _pinsOpen = false;
        _activityOpen = false;
        _searchOpen = false;
      });
      return;
    }
    _push(
      (page) => _threadList(
        onClose: () => Navigator.pop(page),
        onOpen: (rootId, title) => _openThread(rootId, title, fromList: true),
      ),
    );
  }

  /// The other person in a one-to-one DM, once the members have loaded.
  Member? get _partner {
    final me = widget.client.userId();
    for (final g in _members ?? const <MemberGroup>[]) {
      for (final m in g.members) {
        if (m.userId != me) return m;
      }
    }
    return null;
  }

  void _toggleMembers(bool column) {
    if (!column && widget._oneToOne) {
      // On a phone, their profile slides up instead.
      if (_partner case final partner?) _showProfile(partner.userId, null);
      return;
    }
    if (column) {
      setState(() {
        _thread = null;
        _threadsOpen = false;
        _pinsOpen = false;
        _activityOpen = false;
        _searchOpen = false;
        if (widget._oneToOne) {
          _membersInDms = !_membersInDms;
        } else {
          _membersInRooms = !_membersInRooms;
        }
      });
      return;
    }
    // From the right, like Discord's.
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: context.l.closeMemberList,
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialog, _, _) => Align(
        alignment: Alignment.centerRight,
        child: SafeArea(
          left: false,
          child: SizedBox(
            width: (MediaQuery.sizeOf(dialog).width * 0.85).clamp(0, 320),
            child: GestureDetector(
              // Swiping it back to the right closes it.
              onHorizontalDragEnd: (d) {
                if ((d.primaryVelocity ?? 0) > 300) Navigator.pop(dialog);
              },
              child: Material(
                color: Colors.transparent,
                child: MemberList(
                  groups: _members,
                  fill: true,
                  me: widget.client.userId(),
                  onShowProfile: (m, at) => _showProfile(m.userId, at),
                  roles: _roles,
                  onSetRole: _setRole,
                  onRemove: _remove,
                  onTimeout: _timeout,
                  onMessage: widget.onMessage == null
                      ? null
                      : (m) {
                          Navigator.pop(dialog);
                          widget.onMessage!(m);
                        },
                ),
              ),
            ),
          ),
        ),
      ),
      transitionBuilder: (_, animation, _, child) => SlideTransition(
        position: Tween(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
        child: child,
      ),
    );
  }

  /// The call we're in, when it's this room's.
  Voice? _ourCall(BuildContext context) {
    if (!(widget.voice || widget.direct || widget.group)) return null;
    final voice = VoiceScope.maybeOf(context);
    return voice?.roomId == widget.roomId ? voice : null;
  }

  /// Threads, pins or search, beside the conversation at the width they were dragged to.
  Widget _side(MiscordColors c, Widget panel) => SizedPanel(
    panel: Panel.side,
    edge: AxisDirection.left,
    child: Container(
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: c.border)),
      ),
      child: panel,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final controller = _controller;
    return LayoutBuilder(
      builder: (context, constraints) {
        final column = constraints.maxWidth >= _memberColumnMinWidth;
        _wide = column;
        final thread = column ? _thread : null;
        _showThread(thread?.rootId);
        final threadsOpen = column && _threadsOpen && thread == null;
        final pinsOpen = column && _pinsOpen && thread == null && !threadsOpen;
        final activityOpen =
            column && _activityOpen && controller != null && thread == null && !threadsOpen && !pinsOpen;
        // An opened thread goes over the results; closing it shows them again.
        final searchOpen = column && _searchOpen && thread == null && !threadsOpen && !pinsOpen && !activityOpen;
        final membersOpen =
            column && _showMembers && thread == null && !threadsOpen && !pinsOpen && !activityOpen && !searchOpen;
        return CallbackShortcuts(
          bindings: {
            if (!widget._activity) ...{
              const SingleActivator(LogicalKeyboardKey.keyF, control: true): _openSearch,
              const SingleActivator(LogicalKeyboardKey.keyP, control: true): _togglePins,
            },
          },
          child: Container(
            color: c.chatFill,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                RoomHeader(
                  name: widget.name,
                  icon: widget._activity
                      ? Icons.notifications_none_rounded
                      : channelSymbol(_symbol)?.icon ??
                            (widget.docs
                                ? Icons.description_outlined
                                : _forumTags != null
                                ? Icons.forum_outlined
                                : widget.voice
                                ? Icons.volume_up_rounded
                                : widget.selfNote
                                ? Icons.edit_note_rounded
                                : widget.group
                                ? Icons.group_rounded
                                : widget.direct
                                ? Icons.alternate_email_rounded
                                : null),
                  subtitle: widget._activity
                      ? context.l.joinsRenamesAndServerChangesOnce
                      : widget.selfNote
                      ? context.l.onlyYouCanSeeThisNotes
                      : widget.topic,
                  membersOpen: membersOpen,
                  profileToggle: widget._oneToOne,
                  onToggleMembers: widget.selfNote ? null : () => _toggleMembers(column),
                  threadsOpen: threadsOpen || thread != null,
                  onToggleThreads: widget._activity ? null : _toggleThreads,
                  pinsOpen: pinsOpen,
                  onTogglePins: widget._activity ? null : _togglePins,
                  activityOpen: activityOpen,
                  onToggleActivity: widget._activity || controller == null ? null : _toggleActivity,
                  actions: [
                    if ((widget.direct || widget.group) && !widget.selfNote)
                      DmCallButton(roomId: widget.roomId, name: widget.name),
                    if (widget.onFollow != null && !widget._activity)
                      IconButton(
                        key: const ValueKey('follow-channel'),
                        tooltip: context.l.followChannel,
                        icon: Icon(Icons.campaign_outlined, color: c.textMuted),
                        onPressed: widget.onFollow,
                      ),
                    if (!widget._activity && controller != null)
                      IconButton(
                        key: const ValueKey('channel media'),
                        tooltip: context.l.picturesAndVideos,
                        icon: Icon(Icons.photo_library_outlined, color: c.textMuted),
                        onPressed: () => ChannelMediaPage.open(context, name: widget.name, history: controller),
                      ),
                    if (!widget._activity) SearchButton(onPressed: _openSearch, wide: column),
                    if (column) const CatchUpButton(),
                    if (widget._activity && widget.onAuditLog != null && widget.serverId != null)
                      IconButton(
                        tooltip: context.l.auditLog,
                        icon: Icon(Icons.history_rounded, color: c.textMuted),
                        onPressed: () => widget.onAuditLog!(widget.serverId!),
                      ),
                  ],
                  onBack: widget.onBack,
                ),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: UploadDropTarget(
                          roomName: widget.name,
                          enabled: controller != null && !widget._activity,
                          onFiles: (files) => controller?.attach(files),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // In its call: the call itself; otherwise who's in it, and joining.
                              if (_ourCall(context) case final voice?)
                                CallStage(voice: voice, roomId: widget.roomId)
                              else if (widget.voice)
                                VoiceChannelCard(
                                  roomId: widget.roomId,
                                  name: widget.name,
                                  canConnect: _posting.canConnect,
                                )
                              else if ((widget.direct || widget.group) && !widget.selfNote)
                                VoiceChannelCard(roomId: widget.roomId, name: widget.name, dm: true),
                              Expanded(
                                child: switch ((controller, _error)) {
                                  (_, final Object error) => Center(
                                    child: Text(
                                      context.l.couldntOpenThisRoom(errorText(error)),
                                      style: TextStyle(color: c.textMuted),
                                    ),
                                  ),
                                  (_, _) when _gated =>
                                    _adultOk == null
                                        ? const SizedBox()
                                        : AdultsOnlyGate(
                                            name: widget.name,
                                            onAgree: _agreeAdults,
                                            onBack: widget.onBack,
                                          ),
                                  (_, _) when widget.docs => DocsView(
                                    key: ValueKey(('docs', widget.roomId)),
                                    backend: RustDocsBackend(widget.client),
                                    roomId: widget.roomId,
                                    nameOf: (id) => _memberOf(id)?.name ?? id,
                                    onError: _toast,
                                  ),
                                  (_, _) when _forumTags != null => ForumBoard(
                                    key: ValueKey(('forum', widget.roomId)),
                                    backend: RustForumBackend(widget.client),
                                    posts: () => widget.client.openForumPosts(roomId: widget.roomId),
                                    roomId: widget.roomId,
                                    roomName: widget.name,
                                    tags: _forumTags!,
                                    canPost: _posting.canPost,
                                    onEditTags: _canPin ? _editForumTags : null,
                                    gallery: _forumGallery,
                                    onSetGallery: _canPin ? _setForumGallery : null,
                                    memberOf: _memberOf,
                                    reads: _threadReads,
                                    onError: _toast,
                                    onOpen: (rootId, title) => _openThread(rootId, title),
                                    onSeen: () => widget.client
                                        .markRead(roomId: widget.roomId)
                                        .catchError((Object e) => debugPrint('forum read: $e')),
                                  ),
                                  (null, _) => const Center(child: CircularProgressIndicator()),
                                  (final TimelineController controller, _) => ChannelBackdrop(
                                    roomId: widget.roomId,
                                    calls: BackgroundCalls.of(widget.client),
                                    child: EffectOverlay(
                                      effects: controller.effects,
                                      child: MessageList(
                                        key: ValueKey((widget.roomId, widget.kind, controller.focused)),
                                        controller: controller,
                                        onPacksChanged: () => _loadPacks(widget.roomId),
                                        roomName: widget.name,
                                        onError: _toast,
                                        resolveRoom: widget.resolveRoom,
                                        memberOf: _memberOf,
                                        onMatrixLink: widget.onMatrixLink,
                                        memoryKey: '${widget.roomId}/${widget.kind.name}',
                                        reveal: _reveal,
                                        pins: widget._activity ? null : _pinActions,
                                        deleteOthers: _canDeleteOthers,
                                        voice: widget.voice,
                                        oneToOne: widget._oneToOne,
                                        symbol: _symbol,
                                        blurMedia: _nsfw || _strangerDm,
                                        onEarlierVersion: switch ((
                                          _upgrade?.predecessor,
                                          widget.onOpenEarlierVersion,
                                        )) {
                                          (final id?, final open?) => () => open(id),
                                          _ => null,
                                        },
                                        onNotLoaded: _openAround,
                                        onJumpToPresent: _backToLive,
                                        onShowProfile: _showProfile,
                                        threadReads: _threadReads,
                                        onWave: widget.kind == TimelineKind.welcomeChannel && _posting.canPost
                                            ? (userId, name) => _wave(controller, userId, name)
                                            : null,
                                        onOpenThread: widget._activity
                                            ? null
                                            : (e) => switch (e.id) {
                                                ItemId_Event(:final field0) => _openThread(field0, threadTitle(e)),
                                                ItemId_Transaction() => null,
                                              },
                                      ),
                                    ),
                                  ),
                                },
                              ),
                              if (widget._oneToOne)
                                if (_partner case final partner?)
                                  ValueListenableBuilder(
                                    valueListenable: blocking,
                                    builder: (context, blocked, _) => !blocked.contains(partner.userId)
                                        ? const SizedBox.shrink()
                                        : Container(
                                            key: const ValueKey('blocked-partner'),
                                            margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                                            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                                            decoration: BoxDecoration(
                                              color: c.elevated,
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: Row(
                                              children: [
                                                Icon(Icons.block_rounded, size: 18, color: c.textMuted),
                                                const SizedBox(width: 10),
                                                Expanded(
                                                  child: Text(
                                                    context.l.youBlockedTheirMessagesDontReach(partner.name),
                                                    style: TextStyle(color: c.textMuted),
                                                  ),
                                                ),
                                                TextButton(
                                                  onPressed: () => toggleBlock(context, partner.userId, partner.name),
                                                  child: Text(context.l.unblock),
                                                ),
                                              ],
                                            ),
                                          ),
                                  ),
                              if (_upgrade?.successor != null && !widget._activity)
                                MovedBanner(
                                  what: widget.direct ? 'conversation' : 'channel',
                                  joined: _upgrade!.successorJoined,
                                  go: _goToNewVersion,
                                ),
                              if (controller != null &&
                                  !widget._activity &&
                                  !_gated &&
                                  _forumTags == null &&
                                  !widget.docs) ...[
                                IdentityWarnings(
                                  key: ValueKey('identity-${widget.roomId}'),
                                  client: widget.client,
                                  roomId: widget.roomId,
                                ),
                                if (_timer > 0)
                                  Padding(
                                    key: const ValueKey('disappearing-hint'),
                                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                                    child: Row(
                                      children: [
                                        Icon(Icons.timer_outlined, size: 14, color: context.colors.textMuted),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            context.l.messagesDisappearAfter(disappearingLabel(context, _timer)),
                                            style: TextStyle(color: context.colors.textMuted, fontSize: 12),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                Composer(
                                  key: ValueKey(widget.roomId),
                                  controller: controller,
                                  roomId: widget.roomId,
                                  draftKey: widget.roomId,
                                  roomName: widget.name,
                                  roomPrefix: widget.direct ? (widget.group || widget.selfNote ? '' : '@') : '#',
                                  onError: _toast,
                                  members: _memberById.values.toList(),
                                  channels: widget.channels,
                                  canMentionRoom: _canMentionRoom,
                                  roles: _mentionableRoles,
                                  canPost: _posting.canPost,
                                  timedOutUntil: switch (_posting.timedOutUntil) {
                                    final until? => DateTime.fromMillisecondsSinceEpoch(until.toInt()),
                                    null => null,
                                  },
                                  lockedDown: _posting.heldUntil != null,
                                  lockedDownUntil: switch (_posting.heldUntil) {
                                    final until? when until < _foreverMs => DateTime.fromMillisecondsSinceEpoch(
                                      until.toInt(),
                                    ),
                                    _ => null,
                                  },
                                  slowMode: _posting.exempt ? 0 : _posting.slowMode,
                                  memberOf: (userId) => _memberById[userId],
                                  joinGate: _posting.joinGate,
                                  onAgree: switch (widget.serverId) {
                                    final server? => () async {
                                      await widget.client.agreeToRules(serverId: server);
                                      final posting = await widget.client.posting(roomId: widget.roomId);
                                      if (mounted) setState(() => _posting = posting);
                                    },
                                    null => null,
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      if (searchOpen)
                        _side(c, _searchPanel(onClose: () => setState(() => _searchOpen = false), onOpen: _openResult)),
                      if (pinsOpen)
                        _side(c, _pinnedPanel(onClose: () => setState(() => _pinsOpen = false), onJump: _jumpTo)),
                      if (activityOpen)
                        _side(
                          c,
                          RoomActivityPanel(
                            key: ValueKey(('activity', widget.roomId)),
                            controller: controller,
                            roomName: widget.name,
                            resolveRoom: widget.resolveRoom,
                            onClose: () => setState(() => _activityOpen = false),
                          ),
                        ),
                      if (thread != null || threadsOpen)
                        _side(
                          c,
                          thread != null
                              ? _threadPanel(
                                  thread.rootId,
                                  thread.title,
                                  reveal: thread.reveal,
                                  onClose: () => setState(() {
                                    _thread = null;
                                    _threadsOpen = false;
                                  }),
                                  onBack: thread.fromList
                                      ? () => setState(() {
                                          _thread = null;
                                          _threadsOpen = true;
                                        })
                                      : null,
                                )
                              : _threadList(
                                  onClose: () => setState(() => _threadsOpen = false),
                                  onOpen: (rootId, title) => _openThread(rootId, title, fromList: true),
                                ),
                        ),
                      if (membersOpen && widget._oneToOne)
                        if (_partner case final partner?)
                          SizedPanel(
                            panel: Panel.profile,
                            edge: AxisDirection.left,
                            child: DmProfilePanel(
                              client: widget.client,
                              user: (
                                userId: partner.userId,
                                name: partner.name,
                                avatarUrl: partner.avatarUrl,
                                role: null,
                              ),
                              onOpenServer: widget.onOpenServer,
                            ),
                          )
                        else
                          const SizedBox.shrink()
                      else if (membersOpen)
                        SizedPanel(
                          panel: Panel.members,
                          edge: AxisDirection.left,
                          child: MemberList(
                            groups: _members,
                            me: widget.client.userId(),
                            onMessage: widget.onMessage,
                            onShowProfile: (m, at) => _showProfile(m.userId, at),
                            roles: _roles,
                            onSetRole: _setRole,
                            onRemove: _remove,
                            onTimeout: _timeout,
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
    );
  }
}

class RoomHeader extends StatelessWidget {
  const RoomHeader({
    super.key,
    required this.name,
    this.icon,
    this.subtitle,
    this.onBack,
    this.membersOpen = false,
    this.profileToggle = false,
    this.onToggleMembers,
    this.threadsOpen = false,
    this.onToggleThreads,
    this.pinsOpen = false,
    this.onTogglePins,
    this.activityOpen = false,
    this.onToggleActivity,
    this.actions = const [],
  });

  final String? name;

  /// Defaults to the text-channel hash.
  final IconData? icon;

  /// The channel topic, or a description of the view.
  final String? subtitle;
  final VoidCallback? onBack;
  final bool membersOpen;

  /// The members button shows and hides the other person's profile (in a
  /// one-to-one DM).
  final bool profileToggle;
  final VoidCallback? onToggleMembers;
  final bool threadsOpen;
  final VoidCallback? onToggleThreads;
  final bool pinsOpen;
  final VoidCallback? onTogglePins;

  /// The room's activity panel, open or not, and opening it.
  final bool activityOpen;
  final VoidCallback? onToggleActivity;

  /// More buttons at the end.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final name = this.name;
    final subtitle = this.subtitle?.replaceAll('\n', ' ').trim();
    return Container(
      height: MediaQuery.textScalerOf(context).scale(48),
      padding: EdgeInsets.only(left: onBack == null ? 16 : 4, right: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: LayoutBuilder(builder: (context, box) => _row(context, box.maxWidth, name, subtitle)),
    );
  }

  /// Threads, pins and the room's activity, which go under More when the
  /// header's narrow (a phone), as Discord's app has them.
  List<({IconData icon, String label, bool open, VoidCallback onPressed})> _panels(BuildContext context) => [
    if (onToggleThreads case final toggle?)
      (icon: threadIcon, label: context.l.threads, open: threadsOpen, onPressed: toggle),
    if (onTogglePins case final toggle?)
      (icon: pinIcon, label: context.l.pinnedMessages, open: pinsOpen, onPressed: toggle),
    if (onToggleActivity case final toggle?)
      (icon: roomActivityIcon, label: context.l.roomActivity, open: activityOpen, onPressed: toggle),
  ];

  Widget _row(BuildContext context, double width, String? name, String? subtitle) {
    final c = context.colors;
    final panels = _panels(context);
    // Room for the name beside every button, or not.
    final buttons = panels.length + (onToggleMembers != null ? 1 : 0) + actions.length + (onBack != null ? 1 : 0);
    final narrow = panels.length > 1 && width - buttons * 48 < 140;
    return Row(
      children: [
        if (onBack != null)
          IconButton(
            tooltip: context.l.back,
            onPressed: onBack,
            icon: Icon(Icons.arrow_back_rounded, color: c.textMuted),
          ),
        if (name != null) ...[
          Icon(icon ?? Icons.tag_rounded, color: c.textFaint, size: 22),
          const SizedBox(width: 6),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final hasSubtitle = subtitle != null && subtitle.isNotEmpty;
                // The name first, cut short only when it alone won't fit;
                // the topic gets whatever is left.
                return Row(
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: (box.maxWidth - (hasSubtitle ? 24 : 0)).clamp(0, double.infinity),
                      ),
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 16),
                      ),
                    ),
                    if (hasSubtitle) ...[
                      Container(
                        width: 4,
                        height: 4,
                        margin: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(color: c.textFaint, shape: BoxShape.circle),
                      ),
                      Expanded(
                        child: Tooltip(
                          message: subtitle,
                          waitDuration: const Duration(milliseconds: 600),
                          child: Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: c.textMuted, fontSize: 14),
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
          if (narrow)
            PopupMenuButton<VoidCallback>(
              tooltip: context.l.more,
              color: c.elevated,
              icon: Icon(Icons.more_vert_rounded, size: 22, color: panels.any((p) => p.open) ? c.text : c.textMuted),
              onSelected: (toggle) => toggle(),
              itemBuilder: (context) => [
                for (final p in panels)
                  PopupMenuItem(
                    value: p.onPressed,
                    child: Row(
                      children: [
                        Icon(p.icon, size: 20, color: p.open ? c.text : c.textMuted),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            p.label,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: c.text),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            )
          else
            for (final p in panels)
              IconButton(
                tooltip: p.label,
                onPressed: p.onPressed,
                icon: Icon(p.icon, size: 22, color: p.open ? c.text : c.textMuted),
              ),
          if (onToggleMembers != null)
            IconButton(
              tooltip: switch ((profileToggle, membersOpen)) {
                (true, true) => context.l.hideUserProfile,
                (true, false) => context.l.showUserProfile,
                (false, true) => context.l.hideMemberList,
                (false, false) => context.l.showMemberList,
              },
              onPressed: onToggleMembers,
              icon: Icon(
                profileToggle ? Icons.account_circle_rounded : Icons.people_alt_rounded,
                size: 22,
                color: membersOpen ? c.text : c.textMuted,
              ),
            ),
          ...actions,
        ],
      ],
    );
  }
}

/// `u64::MAX`, which a lockdown's hold is until when it lasts until lifted.
final _foreverMs = BigInt.parse('18446744073709551615');
