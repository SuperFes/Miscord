import 'dart:async';

import 'package:flutter/rendering.dart'
    show RenderSliverMultiBoxAdaptor, ScrollDirection, SliverMultiBoxAdaptorParentData;
import 'package:flutter/semantics.dart' show SemanticsService;
import 'package:material_ui/material_ui.dart';

import '../clock.dart';
import '../disappearing.dart';
import '../errors.dart';
import '../links.dart';
import '../widgets/server_events.dart' show EventAnnouncementCard;
import '../saved.dart';
import '../channel_symbols.dart';
import '../screens/pack_browser.dart';
import '../rust/api/client.dart' show MiscordClient;
import '../rust/api/timeline_types.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../widgets/avatar.dart' show displayName;
import '../widgets/forward_dialog.dart' show ForwardScope;
import '../widgets/moderation.dart' show confirmMessageDeletion, confirmReport;
import 'emotes.dart';
import 'media_gallery.dart';
import '../picture_edit/editor.dart' show EditedPicture;
import 'uploads.dart' show PendingUpload;
import 'message_speech.dart';
import 'checklists.dart' show checklistActions;
import 'lfg.dart' show lfgActions;
import 'message_tile.dart';
import 'pins.dart';
import 'send_later.dart' show formatSendAt, pickSendTime;
import '../widgets/verification_card.dart';
import 'timeline_controller.dart';
import 'receipts.dart';
import 'room_activity.dart';
import 'super_reactions.dart';
import 'thread_reads.dart';
import '../l10n.dart';

/// Where someone was reading in a channel: a message, and how far its
/// bottom edge sat above the bottom of the list.
typedef ReadingPosition = ({String eventId, double fromBottom});

/// Reading positions by [MessageList.memoryKey], most recently changed last.
class ReadingPositions extends ChangeNotifier {
  final _positions = <String, ReadingPosition>{};

  ReadingPosition? operator [](String key) => _positions[key];

  void operator []=(String key, ReadingPosition position) {
    if (_positions[key] == position) return;
    _positions
      ..remove(key)
      ..[key] = position;
    notifyListeners();
  }

  void remove(String key) {
    if (_positions.remove(key) != null) notifyListeners();
  }

  Map<String, ReadingPosition> get all => Map.unmodifiable(_positions);

  bool containsKey(String key) => _positions.containsKey(key);

  void clear() {
    _positions.clear();
    _synced.clear();
    sync = null;
  }

  /// Puts back positions saved last time, replacing these.
  void restore(Map<String, ReadingPosition> positions) {
    _positions
      ..clear()
      ..addAll(positions);
  }

  /// Our other devices' positions; none until signed in.
  ReadingSync? sync;

  /// When each room's position was last had from or sent to our other
  /// devices, this run: one from elsewhere older than that is behind.
  final _synced = <String, int>{};
}

/// Where reading positions go for our other devices: the core's (sealed in
/// our account data), or a test's.
abstract interface class ReadingSync {
  Future<SyncedReading?> get(String key);
  Future<void> put(String key, SyncedReading reading);
}

class RustReadingSync implements ReadingSync {
  RustReadingSync(this.client);

  final MiscordClient client;

  @override
  Future<SyncedReading?> get(String key) => client.syncedReading(key: key);

  @override
  Future<void> put(String key, SyncedReading reading) => client.syncReading(key: key, reading: reading);
}

final readingPositions = ReadingPositions();

String? _eventId(TimelineEntry entry) => switch (entry) {
  TimelineEntry_Event(field0: EventEntry(id: ItemId_Event(:final field0))) => field0,
  _ => null,
};

/// A request to scroll to a message and light it up. Each one is acted on
/// once, so asking for the same message again makes a new one.
class Reveal {
  Reveal(this.eventId);

  final String eventId;
}

class MessageList extends StatefulWidget {
  const MessageList({
    super.key,
    required this.controller,
    required this.roomName,
    required this.onError,
    this.onPacksChanged,
    required this.resolveRoom,
    this.memberOf,
    this.onMatrixLink,
    this.memoryKey,
    this.onOpenThread,
    this.threadReads,
    this.onShowProfile,
    this.inThread = false,
    this.reveal,
    this.onNotLoaded,
    this.onJumpToPresent,
    this.pins,
    this.deleteOthers = false,
    this.voice = false,
    this.symbol,
    this.blurMedia = false,
    this.onWave,
    this.oneToOne = false,
    this.onEarlierVersion,
  });

  final TimelineController controller;
  final String roomName;

  /// Opens the version this room was upgraded from, at its start.
  final VoidCallback? onEarlierVersion;

  /// Waves at someone who joined, from their join line.
  final void Function(String userId, String name)? onWave;

  /// A DM with one other person: ours not seen yet get a tick, and the
  /// newest they've seen stands out; see [dmMarks].
  final bool oneToOne;
  final ValueChanged<String> onError;

  /// Something was added to one of our packs from here: the room reloads them.
  final VoidCallback? onPacksChanged;
  final String? Function(String roomId) resolveRoom;
  final Member? Function(String userId)? memberOf;
  final bool Function(MatrixLink link)? onMatrixLink;

  /// Remembers where the user was reading under this key, to come back to
  /// it when the list is shown again.
  final String? memoryKey;

  /// Open or start a message's thread; null leaves threads out.
  final ValueChanged<EventEntry>? onOpenThread;

  /// Which threads have replies we haven't read, for their chips.
  final ThreadReads? threadReads;

  /// Show someone's profile card beside where they were clicked.
  final void Function(String userId, Offset at)? onShowProfile;

  /// A thread's timeline, which starts at its root message instead of the
  /// channel's welcome.
  final bool inThread;

  /// A message to show as soon as the timeline has loaded, instead of
  /// where the user was reading.
  final Reveal? reveal;

  /// Called with a message that couldn't be found by scrolling back, to
  /// open the timeline around it instead; without it, an error is shown.
  final ValueChanged<String>? onNotLoaded;

  /// Back to the live timeline from a [TimelineController.focused] one.
  final VoidCallback? onJumpToPresent;

  /// The room's pinned messages, for the message menu.
  final PinActions? pins;

  /// Whether we may delete others' messages, as moderators do.
  final bool deleteOthers;

  /// A voice channel's chat, welcomed with a speaker instead of a `#`.
  final bool voice;

  /// The channel's symbol (see [channelSymbols]), welcomed with in place
  /// of either.
  final String? symbol;

  /// Pictures and videos blurred till tapped.
  final bool blurMedia;

  @override
  State<MessageList> createState() => _MessageListState();
}

class _MessageListState extends State<MessageList> {
  /// Due when the next disappearing message goes, to take it away then.
  Timer? _goneTimer;
  DateTime? _goneAt;

  void _lookAgainWhenGone(List<TimelineEntry> entries) {
    final next = nextGone([
      for (final e in entries)
        if (e case TimelineEntry_Event(:final field0)) field0.expiresMs,
    ]);
    if (next == null) return;
    final at = clock().add(next);
    if (_goneTimer?.isActive == true && _goneAt != null && !_goneAt!.isAfter(at)) return;
    _goneTimer?.cancel();
    _goneAt = at;
    // A second late, so it's surely gone by then.
    _goneTimer = Timer(next + const Duration(seconds: 1), () {
      if (mounted) setState(() {});
    });
  }

  final _scroll = ScrollController();
  final _viewport = GlobalKey();
  Timer? _readTimer;

  /// Keys of message tiles, to find and measure them.
  final _keys = <String, GlobalKey>{};

  /// Scrolled back far enough to offer jumping to the present.
  final _away = ValueNotifier(false);

  /// A message just scrolled to, lit up for a moment.
  String? _flash;
  Timer? _flashTimer;

  /// Where to go back to once the timeline has loaded.
  ReadingPosition? _restore;

  /// Scrolling to a message; where it passes on the way isn't worth keeping.
  bool _revealing = false;

  /// [MessageList.reveal], until the timeline has something to look in.
  Reveal? _pendingReveal;

  TimelineController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _restore = switch (widget.memoryKey) {
      final key? => readingPositions[key],
      null => null,
    };
    _pendingReveal = widget.reveal;
    if (_pendingReveal != null) _restore = null;
    _opened = _restore;
    if (widget.memoryKey case final key? when _pendingReveal == null && !_c.focused) unawaited(_fromElsewhere(key));
    _scroll.addListener(_onScroll);
    _c.addListener(_onChange);
    _lifecycle = AppLifecycleListener(
      // Back in front: what came in meanwhile is read once it's seen.
      onResume: () {
        if (_readWaiting && _atBottom) _scheduleRead();
      },
      onInactive: () => _readTimer?.cancel(),
      // Put away, perhaps for good: our other devices are told where we were.
      onHide: _carryOn,
    );
    _onChange();
  }

  late final AppLifecycleListener _lifecycle;

  /// A read held back while Miscord wasn't in front.
  bool _readWaiting = false;

  /// Whether what's on screen is being seen: the window in front and
  /// focused, the app on a phone's screen. Without a lifecycle yet (as in
  /// tests), it is.
  static bool get _seen => switch (WidgetsBinding.instance.lifecycleState) {
    null || AppLifecycleState.resumed => true,
    _ => false,
  };

  @override
  void didUpdateWidget(MessageList old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onChange);
      widget.controller.addListener(_onChange);
      _onChange();
    }
    if (!identical(old.reveal, widget.reveal) && widget.reveal != null) {
      _pendingReveal = widget.reveal;
      _restore = null;
      _onChange();
    }
  }

  @override
  void dispose() {
    _carryOn();
    _lifecycle.dispose();
    _readTimer?.cancel();
    _goneTimer?.cancel();
    _superTimer?.cancel();
    _flashTimer?.cancel();
    _c.removeListener(_onChange);
    _scroll.dispose();
    _away.dispose();
    super.dispose();
  }

  bool get _atBottom => !_scroll.hasClients || _scroll.offset < 48;

  void _onScroll() {
    if (_scroll.position.userScrollDirection != ScrollDirection.idle) _moved = true;
    // The list is reversed: the oldest messages sit at the max extent.
    if (_scroll.position.extentAfter < 600) _guard(_c.loadOlder);
    if (_c.focused && _scroll.position.extentBefore < 600) _guard(_c.loadNewer);
    if (_atBottom) {
      _scheduleRead();
    } else {
      _readTimer?.cancel();
    }
    _away.value = _scroll.offset > _scroll.position.viewportDimension;
  }

  Timer? _superTimer;

  /// Where we were as the room opened, here or from another device.
  ReadingPosition? _opened;

  /// Scrolled by hand since it opened: where we are is ours to pass on.
  bool _moved = false;

  /// Counts the places to open at, so one overtaken isn't gone to.
  int _restoring = 0;

  /// Where we were reading on another of our devices, if that's newer
  /// than here: gone to, unless we've scrolled meanwhile.
  Future<void> _fromElsewhere(String key) async {
    final sync = readingPositions.sync;
    if (sync == null) return;
    SyncedReading? there;
    try {
      there = await sync.get(key);
    } catch (e) {
      debugPrint('reading position: $e');
    }
    if (there == null || !mounted || _moved) return;
    if (there.tsMs <= (readingPositions._synced[key] ?? 0)) return;
    readingPositions._synced[key] = there.tsMs;
    _restoring++;
    final eventId = there.eventId;
    if (eventId == null) {
      // Read to the newest there.
      _opened = null;
      _restore = null;
      readingPositions.remove(key);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_moved && _scroll.hasClients && !_atBottom) _scroll.jumpTo(0);
      });
      return;
    }
    final position = (eventId: eventId, fromBottom: there.fromBottom);
    _opened = position;
    readingPositions[key] = position;
    if (_c.entries.isEmpty) {
      _restore = position;
    } else {
      unawaited(_reveal(eventId, fromBottom: there.fromBottom));
    }
  }

  /// Tells our other devices where we are, if we've moved since it opened.
  void _carryOn() {
    final key = _c.focused ? null : widget.memoryKey;
    final sync = readingPositions.sync;
    if (key == null || sync == null || !_moved) return;
    final now = readingPositions[key];
    if (now == _opened) return;
    _opened = now;
    _moved = false;
    final ts = DateTime.now().millisecondsSinceEpoch;
    readingPositions._synced[key] = ts;
    // Never in the way of leaving, whatever goes wrong on the way.
    Future.sync(() => sync.put(key, SyncedReading(eventId: now?.eventId, fromBottom: now?.fromBottom ?? 0, tsMs: ts)))
        .catchError((Object e) => debugPrint('reading position: $e'));
  }

  /// Looks up which reactions are super once the timeline settles: the
  /// timeline itself forgets, as after a restart.
  void _findSupers() {
    _superTimer?.cancel();
    _superTimer = Timer(const Duration(milliseconds: 600), () async {
      if (!mounted) return;
      final supers = SuperReactionScope.read(context);
      if (supers == null) return;
      try {
        final found = await _c.timeline.superReactions();
        if (mounted) supers.remember(found);
      } catch (e) {
        debugPrint('super reactions: $e');
      }
    });
  }

  /// The newest message so far, for saying the ones after it aloud.
  String? _newestSaid;

  /// A message from someone else arriving at the bottom of the open
  /// channel is said by a screen reader, politely, after what it's saying;
  /// what's loaded from history isn't, nor our own.
  void _sayNew() {
    final newest = _c.entries.reversed.whereType<TimelineEntry_Event>().firstOrNull?.field0;
    if (newest == null) return;
    final id = newest.id.toString();
    final before = _newestSaid;
    _newestSaid = id;
    if (before == null || before == id || newest.isOwn || !_c.reachedEnd || !mounted) return;
    if (!(MediaQuery.maybeAccessibleNavigationOf(context) ?? false)) return;
    final name = widget.memberOf?.call(newest.sender)?.name ?? displayName(newest.sender, newest.senderName);
    final said = messageSpeech(newest, name: name, when: '', content: true);
    SemanticsService.sendAnnouncement(View.of(context), said, Directionality.of(context));
  }

  void _onChange() {
    _findSupers();
    _sayNew();
    // Not enough history to fill the screen yet: keep loading.
    if (_c.entries.where((e) => !isRoomActivity(e)).length < 30 && !_c.reachedStart && !_c.paginationFailed) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _guard(_c.loadOlder));
    }
    if (_pendingReveal case final reveal? when _c.entries.isNotEmpty) {
      _pendingReveal = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showEvent(reveal.eventId);
      });
    }
    if (_restore case final position? when _c.entries.isNotEmpty) {
      _restore = null;
      final restoring = _restoring;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // Overtaken by where another device was.
        if (restoring == _restoring) _reveal(position.eventId, fromBottom: position.fromBottom);
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _catchUp());
    if (_atBottom && _restore == null) _scheduleRead();
    // Rows loaded above can nudge the ones on screen without any scrolling.
    _rememberSoon();
    if (_keys.length > _c.entries.length + 100) {
      final ids = _c.entries.map(_eventId).toSet();
      _keys.removeWhere((id, _) => !ids.contains(id));
    }
  }

  /// Opened around a message near the newest: newer history fills in
  /// without waiting for a scroll, and once it's all there and we're at
  /// the bottom, the live timeline takes over.
  void _catchUp() {
    if (!mounted || !_c.focused || !_scroll.hasClients) return;
    if (!_c.reachedEnd && _scroll.position.extentBefore < 600) {
      // Quietly, and once: a failure is left to scrolling to try again.
      if (_catchUpFailed) return;
      _c.loadNewer().catchError((Object e) {
        _catchUpFailed = true;
        debugPrint('newer history: $e');
      });
    } else if (_atBottom) {
      _scheduleRead();
    }
  }

  bool _catchUpFailed = false;

  /// A caught-up focused timeline has asked for the live one.
  bool _wentLive = false;

  void _scheduleRead() {
    // Older messages, not what's new. Once newer history has caught up to
    // the newest, the live timeline takes over: it gets new messages, and
    // what's on screen is read.
    if (_c.focused) {
      if (_c.reachedEnd && !_wentLive) {
        _wentLive = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => widget.onJumpToPresent?.call());
      }
      return;
    }
    _readTimer?.cancel();
    // Nobody's looking (minimised, behind another window, in the tray, a
    // phone's app in the background): it waits, or messages would read
    // themselves and other devices would take their notifications down.
    if (!_seen) {
      _readWaiting = true;
      return;
    }
    _readWaiting = false;
    // Receipts are best effort: one that doesn't go out is sent with the
    // next read, and isn't worth an error.
    _readTimer = Timer(const Duration(milliseconds: 800), () {
      if (!_seen) {
        _readWaiting = true;
        return;
      }
      _c.markRead().catchError((Object e) => debugPrint('read receipt: $e'));
    });
  }

  Future<void> _guard(Future<Object?> Function() f) async {
    try {
      await f();
    } catch (e) {
      // Run for a timeline closed meanwhile, as the room reopened: the new
      // one does it again.
      if (isClosedHandle(e)) return debugPrint('on a closed timeline: $e');
      widget.onError(errorText(e));
    }
  }

  /// A tile's top and bottom, measured from the top of the list's viewport;
  /// null while it isn't built.
  (double, double)? _bounds(String eventId) {
    final box = _keys[eventId]?.currentContext?.findRenderObject() as RenderBox?;
    final viewport = _viewport.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || viewport == null || _keptAlive(box)) return null;
    final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
    return (top, top + box.size.height);
  }

  /// Scrolled out of view but kept alive (say, a video), where its
  /// position no longer means anything.
  static bool _keptAlive(RenderObject box) {
    RenderObject? node = box;
    while (node != null && node.parent is! RenderSliverMultiBoxAdaptor) {
      node = node.parent;
    }
    return switch (node?.parentData) {
      final SliverMultiBoxAdaptorParentData data => data.keptAlive,
      _ => false,
    };
  }

  double get _viewportHeight => _scroll.position.viewportDimension;

  /// Remembers once the next layout has put the tiles in place.
  void _rememberSoon() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_revealing) _remember();
    });
  }

  /// Saves the message at the bottom edge of the view, or forgets the
  /// position when the user is back at the newest messages.
  void _remember() {
    final key = _c.focused ? null : widget.memoryKey;
    if (key == null || !_scroll.hasClients) return;
    if (_atBottom) {
      readingPositions.remove(key);
      return;
    }
    final height = _viewportHeight;
    ReadingPosition? best;
    for (final id in _keys.keys) {
      if (_bounds(id) case (final top, final bottom) when top >= 0 && top < height) {
        // The lowest message that's fully in view; failing that, the one
        // the bottom edge cuts through.
        final fromBottom = height - bottom;
        final better = switch (best) {
          null => true,
          final b when (fromBottom >= 0) != (b.fromBottom >= 0) => fromBottom >= 0,
          final b => fromBottom.abs() < b.fromBottom.abs(),
        };
        if (better) best = (eventId: id, fromBottom: fromBottom);
      }
    }
    if (best != null) readingPositions[key] = best;
  }

  /// Scrolls until [eventId] is in view, loading older messages if it
  /// isn't loaded yet. With [fromBottom] its bottom edge ends up that far
  /// above the bottom of the list; otherwise it's centred and lit up.
  /// Returns false if it couldn't be found.
  Future<bool> _reveal(String eventId, {double? fromBottom}) async {
    _revealing = true;
    try {
      return await _seek(eventId, fromBottom: fromBottom);
    } finally {
      _revealing = false;
      _rememberSoon();
    }
  }

  Future<bool> _seek(String eventId, {double? fromBottom}) async {
    var pages = 0;
    var stalled = 0;
    final restoring = _restoring;
    for (var step = 0; step < 200 && mounted && _scroll.hasClients; step++) {
      // Another device's place came meanwhile: that's where we go.
      if (restoring != _restoring) return false;
      if (_bounds(eventId) != null) {
        // Rows skipped over had estimated heights, which the next layout
        // corrects; measure again until it holds still.
        for (var i = 0; i < 3 && mounted; i++) {
          final (top, bottom) = _bounds(eventId) ?? (0.0, 0.0);
          final height = _viewportHeight;
          final wanted = fromBottom != null ? height - fromBottom : (height + bottom - top) / 2;
          // Reversed list: a bigger offset moves everything down the screen.
          final p = _scroll.position;
          final target = (p.pixels + wanted - bottom).clamp(p.minScrollExtent, p.maxScrollExtent);
          if ((target - p.pixels).abs() < 0.5) break;
          _scroll.jumpTo(target);
          await WidgetsBinding.instance.endOfFrame;
          if (_bounds(eventId) == null) break;
        }
        if (fromBottom == null && mounted) _flashMessage(eventId);
        return true;
      }
      final index = _c.entries.indexWhere((e) => _eventId(e) == eventId);
      if (index == -1) {
        if (_c.reachedStart || pages >= 20) return false;
        pages++;
        try {
          await _c.loadOlder();
        } catch (_) {
          return false;
        }
        continue;
      }
      // Built tiles tell which way to go: older messages are further up.
      final built = _keys.entries
          .where((k) => k.value.currentContext != null)
          .map((k) => _c.entries.indexWhere((e) => _eventId(e) == k.key))
          .where((i) => i != -1);
      final older = built.isEmpty || index < built.reduce((a, b) => a < b ? a : b);
      final p = _scroll.position;
      final next = (p.pixels + (older ? 1 : -1) * _viewportHeight * 0.8).clamp(p.minScrollExtent, p.maxScrollExtent);
      if (next == p.pixels) {
        // At the end of what's laid out: messages loaded just now need a
        // frame to extend it, after that a page more may be needed.
        if (++stalled > 3) return false;
        if (stalled > 1 && older && !_c.reachedStart) await _c.loadOlder().catchError((_) {});
      } else {
        stalled = 0;
        _scroll.jumpTo(next);
      }
      await WidgetsBinding.instance.endOfFrame;
    }
    return false;
  }

  void _flashMessage(String eventId) {
    _flashTimer?.cancel();
    setState(() => _flash = eventId);
    _flashTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _flash = null);
    });
  }

  /// Someone's picture as changed in the viewer's editor: in the composer,
  /// a reply to their message, to be sent with whatever's written.
  void _remix(GalleryItem of, EditedPicture edited) {
    final event = [
      for (final entry in _c.entries)
        if (entry case TimelineEntry_Event(field0: EventEntry(id: ItemId_Event(field0: final id)) && final event)
            when id == of.eventId)
          event,
    ].firstOrNull;
    _c.attach([PendingUpload.bytes(edited.bytes, name: 'remix-${edited.filename}')]);
    if (event != null && event.canReply) _c.replyTo(event);
  }

  Future<void> _showEvent(String eventId) async {
    if (await _reveal(eventId) || !mounted) return;
    if (widget.onNotLoaded case final onNotLoaded?) {
      onNotLoaded(eventId);
    } else {
      widget.onError('Couldn\'t find that message.');
    }
  }

  void _jumpToPresent() {
    _moved = true;
    if (_c.focused) {
      widget.onJumpToPresent?.call();
      return;
    }
    // A long way back, gliding there would take ages.
    if (_scroll.offset > _viewportHeight * 5) {
      _scroll.jumpTo(0);
    } else {
      _scroll.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
    }
  }

  /// Deletes [e]: ours at once, as before; someone else's after asking,
  /// with a reason to give them.
  Future<void> _delete(EventEntry e) async {
    if (e.isOwn) return _guard(() => _c.timeline.redact(item: e.id));
    final reason = await confirmMessageDeletion(context, name: e.senderName ?? e.sender);
    if (reason == null) return;
    await _guard(() => _c.timeline.redact(item: e.id, reason: reason.trim().isEmpty ? null : reason.trim()));
  }

  /// Reports someone's message to the homeserver's admins, after asking
  /// why.
  Future<void> _report(EventEntry e) async {
    final reason = await confirmReport(context, name: e.senderName ?? e.sender);
    if (reason == null) return;
    try {
      await _c.timeline.report(item: e.id, reason: reason.trim().isEmpty ? null : reason.trim());
    } catch (err) {
      widget.onError('Couldn\'t report that message: ${errorText(err)}');
      return;
    }
    if (mounted) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(context.l.reportedToYourHomeserversAdminsThanks)));
    }
  }

  MessageActions get _actions => MessageActions(
    onReact: (e, key) => _guard(() => _c.timeline.toggleReaction(item: e.id, key: key)),
    onSuperReact: switch (SuperReactionScope.maybeOf(context)) {
      null => null,
      final supers => (e, key) {
        // Ours with that emoji already: it's made super, with a level-up.
        final upgraded = e.reactions.any((r) => r.key == key && r.byMe);
        if (e.id case ItemId_Event(:final field0)) supers.sent(field0, key, upgraded: upgraded);
        _guard(() => _c.timeline.sendSuperReaction(item: e.id, key: key));
      },
    },
    onReply: _c.replyTo,
    onEdit: _c.edit,
    onDelete: _delete,
    onReport: _report,
    onWave: widget.onWave,
    onNeedReply: (id) => _guard(() => _c.timeline.fetchReply(eventId: id)),
    blurMedia: widget.blurMedia,
    editHistory: (e) => switch (e.id) {
      ItemId_Event(:final field0) => _c.timeline.editHistory(eventId: field0),
      _ => Future.value(const []),
    },
    roomName: widget.resolveRoom,
    memberOf: widget.memberOf,
    onMatrixLink: widget.onMatrixLink,
    eventCard: switch (_c.later) {
      null => null,
      final later => (serverId, eventId, body) => EventAnnouncementCard(
        key: ValueKey('event:$serverId:$eventId'),
        client: later.client,
        serverId: serverId,
        eventId: eventId,
        body: body,
        me: later.client.userId(),
        channelName: widget.resolveRoom,
        // Its voice channel, opened as a link to it would be.
        onJoin: widget.onMatrixLink == null
            ? null
            : (room) => widget.onMatrixLink!(MatrixLink.parse(matrixToUrl(room))!),
      ),
    },
    verificationCard: switch (_c.later) {
      null => null,
      final later => (event, to) => VerificationRequestCard(
        key: ValueKey('verification:${event.id}'),
        client: later.client,
        event: event,
        to: to,
      ),
    },
    onShowEvent: _showEvent,
    onEmote: switch (_c.later) {
      null => null,
      final later => (context, image) async {
        final added = await showEmoteCard(
          context,
          calls: PackCalls.of(later.client),
          image: image,
          pack: packOf(_c.packs, image.url),
        );
        if (added) widget.onPacksChanged?.call();
      },
    },
    onOpenThread: widget.onOpenThread,
    threadReads: widget.threadReads,
    onShowProfile: widget.onShowProfile,
    linkPreviews: _c.previewsAllowed,
    bundledPreviews: _c.bundledPreviewsAllowed,
    onRemovePreviews: (e) => _guard(() => _c.timeline.removePreviews(item: e.id)),
    packs: _c.packs,
    pins: widget.pins,
    deleteOthers: widget.deleteOthers,
    onError: widget.onError,
    anonymousPolls: switch (_c.later) {
      null => null,
      final later => (
        tally: (eventId, counter) => later.client.pollTally(roomId: later.roomId, eventId: eventId, counter: counter),
        vote: (eventId, counter, answers) =>
            later.client.anonymousVote(roomId: later.roomId, eventId: eventId, counter: counter, answers: answers),
        end: (eventId, counter) =>
            later.client.endAnonymousPoll(roomId: later.roomId, eventId: eventId, counter: counter),
      ),
    },
    roomId: _c.later?.roomId,
    checklists: switch (_c.later) {
      null => null,
      final later => checklistActions(later.client, later.roomId),
    },
    lfg: switch (_c.later) {
      null => null,
      final later => lfgActions(later.client, later.roomId),
    },
    onVote: (e, answers) => _guard(() => _c.timeline.vote(item: e.id, answers: answers)),
    onEndPoll: (e) => _guard(() => _c.timeline.endPoll(item: e.id)),
    onAnswerPrompt: (e, promptId, answer) => _c.timeline.answerPrompt(item: e.id, promptId: promptId, answer: answer),
    messageLink: switch (_c.later) {
      null => null,
      final later => (e) => switch (e.id) {
        // Through our own server, which has the room; and the room's
        // own, where its ID still names one.
        ItemId_Event(:final field0) => matrixToUrl(
          later.roomId,
          eventId: field0,
          via: {?_serverOf(later.client.userId()), ?_serverOf(later.roomId)}.toList(),
        ),
        _ => null,
      },
    },
    onForward: switch ((ForwardScope.maybeOf(context), _c.later?.roomId)) {
      (final scope?, final roomId?) => (e) {
        if (e.id case ItemId_Event(:final field0)) {
          scope.forward(context, roomId, field0, switch (e.content) {
            EntryContent_Text(:final body) => body,
            EntryContent_Media(:final filename) => filename,
            EntryContent_Gallery(:final caption, :final items) => caption ?? '${items.length} files',
            EntryContent_Sticker() => 'A sticker',
            EntryContent_Gif() => 'A GIF',
            _ => 'A message',
          });
        }
      },
      _ => null,
    },
    saved: switch ((SavedScope.maybeOf(context), _c.later?.roomId)) {
      (final saved?, final roomId?) => (
        isSaved: saved.isSaved,
        onToggle: (id) => _guard(() => saved.isSaved(id) ? saved.unsave(id) : saved.save(roomId, id)),
        onRemind: (id) => _remind(saved, roomId, id),
      ),
      _ => null,
    },
  );

  Future<void> _remind(SavedMessages saved, String roomId, String eventId) async {
    final at = await pickSendTime(context, title: context.l.remindMe);
    if (at == null || !mounted) return;
    try {
      await saved.setReminder(roomId, eventId, at);
    } catch (e) {
      widget.onError('Couldn\'t set the reminder: ${errorText(e)}');
      return;
    }
    if (mounted) {
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(context.l.savedYoullBeReminded(formatSendAt(context, at)))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListenableBuilder(
      listenable: _c,
      builder: (context, _) {
        final entries = _c.entries;
        final marks = widget.oneToOne ? dmMarks(entries) : null;
        // The room's activity is in its own panel, not among what's said.
        final hidden = {
          ...widget.inThread ? const <int>{} : hiddenFromConversation(entries),
          // Disappeared, whether or not its sender has deleted it yet.
          for (final (i, e) in entries.indexed)
            if (e case TimelineEntry_Event(:final field0) when isGone(field0.expiresMs)) i,
        };
        _lookAgainWhenGone(entries);
        // Pictures sent one after another show together, in the first's place.
        final runs = widget.inThread || _actions.blurMedia
            ? const <int, List<EventEntry>>{}
            : mediaRuns(entries, hidden);
        final together = {
          for (final MapEntry(:key, :value) in runs.entries)
            for (var k = 1; k < value.length; k++) key + k,
        };
        final list = ListView.builder(
          key: _viewport,
          controller: _scroll,
          reverse: true,
          padding: const EdgeInsets.only(bottom: 16),
          itemCount: entries.length + 1,
          itemBuilder: (context, i) {
            if (i == entries.length) {
              if (_c.paginationFailed && !_c.reachedStart) {
                // Not a spinner forever: say so, and offer another go.
                return Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(context.l.couldntLoadOlderMessages, style: TextStyle(color: c.textMuted, fontSize: 13)),
                      TextButton(onPressed: () => _guard(_c.loadOlder), child: Text(context.l.retry)),
                    ],
                  ),
                );
              }
              return _c.reachedStart
                  ? const SizedBox(height: 8)
                  : Padding(
                      padding: const EdgeInsets.all(16),
                      child: Center(
                        child: SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: c.textFaint),
                        ),
                      ),
                    );
            }
            final index = entries.length - 1 - i;
            if (hidden.contains(index) || together.contains(index)) return const SizedBox.shrink();
            final entry = entries[index];
            var before = index - 1;
            while (before >= 0 && hidden.contains(before)) {
              before--;
            }
            final previous = before >= 0 ? entries[before] : null;
            return switch (entry) {
              TimelineEntry_Event(:final field0) => _tile(
                field0,
                continuesGroup(previous, entry),
                c,
                marks,
                mosaic: runs[index],
              ),
              TimelineEntry_DateDivider(:final timestampMs) => _DateDivider(timestampMs: timestampMs),
              TimelineEntry_ReadMarker() => const _NewMarker(),
              TimelineEntry_TimelineStart() =>
                widget.inThread
                    ? const SizedBox(height: 8)
                    : _RoomStart(
                        name: widget.roomName,
                        voice: widget.voice,
                        symbol: widget.symbol,
                        onEarlierVersion: widget.onEarlierVersion,
                      ),
              TimelineEntry_Other() => const SizedBox.shrink(),
            };
          },
        );
        // After a scroll, or when rows laid out above shift the ones in view.
        return NotificationListener<ScrollMetricsNotification>(
          onNotification: (_) {
            if (!_scroll.position.isScrollingNotifier.value) _rememberSoon();
            return false;
          },
          child: NotificationListener<ScrollEndNotification>(
            onNotification: (_) {
              _rememberSoon();
              return false;
            },
            child: Stack(
              children: [
                ChatTextScale(
                  child: ChannelMediaScope(
                    items: channelMedia([
                      for (final (i, e) in entries.indexed)
                        if (!hidden.contains(i)) e,
                    ]),
                    actions: GalleryActions(showMessage: _showEvent, remix: _remix),
                    child: list,
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 0,
                  child: ValueListenableBuilder(
                    valueListenable: _away,
                    builder: (context, away, _) =>
                        away || _c.focused ? _PresentBar(onJump: _jumpToPresent) : const SizedBox.shrink(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _tile(EventEntry event, bool grouped, MiscordColors c, DmMarks? marks, {List<EventEntry>? mosaic}) {
    final id = switch (event.id) {
      ItemId_Event(:final field0) => field0,
      ItemId_Transaction() => null,
    };
    final tile = MessageTile(
      key: id == null ? ValueKey(event.id) : _keys.putIfAbsent(id, GlobalKey.new),
      event: event,
      grouped: grouped,
      actions: _actions,
      sentTick: marks != null && marks.sent.contains(id),
      mosaic: mosaic,
    );
    // In a DM with one person, what they've seen last stands out.
    final seen = marks != null && id != null && marks.seen == id;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      color: id != null && id == _flash
          ? c.accent.withValues(alpha: 0.18)
          : seen
          ? c.accent.withValues(alpha: 0.08)
          : Colors.transparent,
      child: tile,
    );
  }
}

/// Discord's strip above the message box once you've scrolled back.
class _PresentBar extends StatelessWidget {
  const _PresentBar({required this.onJump});

  final VoidCallback onJump;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.elevated,
      shape: context.shapes.corners(const BorderRadius.vertical(top: Radius.circular(8))),
      child: InkWell(
        onTap: onJump,
        customBorder: context.shapes.corners(const BorderRadius.vertical(top: Radius.circular(8))),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(context.l.youreViewingOlderMessages, style: TextStyle(color: c.textMuted, fontSize: 13)),
              ),
              Text(
                context.l.jumpToPresent,
                style: TextStyle(color: c.text, fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(width: 4),
              Icon(Icons.arrow_downward_rounded, size: 16, color: c.text),
            ],
          ),
        ),
      ),
    );
  }
}

class _DateDivider extends StatelessWidget {
  const _DateDivider({required this.timestampMs});

  final BigInt timestampMs;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final date = DateTime.fromMillisecondsSinceEpoch(timestampMs.toInt());
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Row(
        children: [
          Expanded(child: Divider(color: c.elevated, height: 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              MaterialLocalizations.of(context).formatFullDate(date),
              style: TextStyle(color: c.textFaint, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(child: Divider(color: c.elevated, height: 1)),
        ],
      ),
    );
  }
}

/// Discord's red "NEW" line at the first unread message.
class _NewMarker extends StatelessWidget {
  const _NewMarker();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          Expanded(child: Divider(color: c.mention, height: 1)),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: ShapeDecoration(color: c.mention, shape: context.shapes.control(4)),
            child: Text(
              context.l.newLabel,
              style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoomStart extends StatelessWidget {
  const _RoomStart({required this.name, required this.voice, this.symbol, this.onEarlierVersion});

  final String name;
  final bool voice;
  final String? symbol;

  /// It was upgraded: what was said before is in the earlier version.
  final VoidCallback? onEarlierVersion;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 32, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(color: c.elevated, shape: BoxShape.circle),
            child: Icon(channelGlyph(voice ? ChannelKind.voice : ChannelKind.text, symbol), size: 40, color: c.text),
          ),
          const SizedBox(height: 12),
          Text(
            voice ? context.l.welcomeTo(name) : context.l.welcomeTo2(name),
            style: TextStyle(color: c.text, fontSize: 28, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            voice ? context.l.thisIsTheStartOfS(name) : context.l.thisIsTheStartOfThe(name),
            style: TextStyle(color: c.textMuted),
          ),
          if (onEarlierVersion case final open?) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              key: const ValueKey('earlier-version'),
              style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
              onPressed: open,
              icon: const Icon(Icons.history_rounded, size: 18),
              label: Text(context.l.itWasUpgradedSeeTheMessages),
            ),
          ],
        ],
      ),
    );
  }
}

/// The server part of a Matrix ID, if it has one.
String? _serverOf(String? id) {
  final colon = id?.indexOf(':') ?? -1;
  return colon < 0 ? null : id!.substring(colon + 1);
}
