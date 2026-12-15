import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../errors.dart';
import '../links.dart' show MatrixLink;
import '../media.dart' show Playing;
import '../rust/api/client.dart';
import '../rust/api/timeline.dart';
import '../rust/api/timeline_types.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../timeline/message_tile.dart';
import '../timeline/room_view.dart' show RoomHeader;
import '../timeline/threads.dart' show threadIcon;
import '../timeline/timeline_controller.dart';
import 'avatar.dart';
import 'mentions_inbox.dart' show MentionPlace;
import 'server_tags.dart' show FlairTag;
import '../l10n.dart';

const catchUpIcon = Icons.mark_chat_unread_rounded;

/// How long "Done" waits for Undo before marking a room read.
const undoFor = Duration(seconds: 5);

/// Marks rooms read as they're scrolled past in Catch up, if chosen.
final readOnScroll = ValueNotifier(false);
const _readOnScrollKey = 'catch_up_read_on_scroll';

Future<void> loadCatchUpSettings() async {
  final prefs = await SharedPreferences.getInstance();
  readOnScroll.value = prefs.getBool(_readOnScrollKey) ?? false;
}

Future<void> setReadOnScroll(bool on) async {
  readOnScroll.value = on;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_readOnScrollKey, on);
}

/// What Catch up asks of the client.
class CatchUpCalls {
  const CatchUpCalls({required this.load, required this.markRead, this.openTimeline});

  factory CatchUpCalls.of(MiscordClient client) => CatchUpCalls(
    load: client.unreads,
    markRead: (rooms) => client.markRoomsRead(roomIds: rooms),
    openTimeline: (room, kind) => client.openTimeline(roomId: room, kind: kind),
  );

  final Future<List<UnreadRoom>> Function() load;
  final Future<void> Function(List<String> rooms) markRead;

  /// A room's live timeline, to show its messages as the channel does and
  /// act on them in place; without it, they're shown as plain lines.
  final Future<RoomTimeline> Function(String roomId, TimelineKind kind)? openTimeline;
}

/// Which rooms Catch up shows.
sealed class CatchUpFilter {
  const CatchUpFilter();
}

class AllRooms extends CatchUpFilter {
  const AllRooms();

  @override
  bool operator ==(Object other) => other is AllRooms;

  @override
  int get hashCode => 0;
}

class DmsOnly extends CatchUpFilter {
  const DmsOnly();

  @override
  bool operator ==(Object other) => other is DmsOnly;

  @override
  int get hashCode => 1;
}

class MentionsOnly extends CatchUpFilter {
  const MentionsOnly();

  @override
  bool operator ==(Object other) => other is MentionsOnly;

  @override
  int get hashCode => 2;
}

class OneServer extends CatchUpFilter {
  const OneServer(this.name);

  final String name;

  @override
  bool operator ==(Object other) => other is OneServer && other.name == name;

  @override
  int get hashCode => name.hashCode;
}

/// Whether [room], at [place], passes [filter].
bool passes(CatchUpFilter filter, UnreadRoom room, MentionPlace place) => switch (filter) {
  AllRooms() => true,
  DmsOnly() => place.direct,
  MentionsOnly() => room.reason == UnreadReason.mention || room.messages.any((m) => m.highlight),
  OneServer(:final name) => place.server == name,
};

/// The heading over the rooms that come where they do for [reason].
String sectionTitle(UnreadReason reason, MentionPlace place) => switch (reason) {
  UnreadReason.direct => 'Direct messages',
  UnreadReason.mention => 'Mentions',
  UnreadReason.vip => 'VIPs',
  UnreadReason.thread => 'Threads you follow',
  UnreadReason.channel => place.server ?? 'Other conversations',
  UnreadReason.marked => 'Marked unread',
};

/// What's new while away, for Home's welcome back.
typedef NewSince = ({int dms, int channels, int mentions, List<String> servers});

/// "3 days", "5 hours": roughly how long [away] was.
String awayFor(Duration away) {
  String n(int count, String unit) => '$count $unit${count == 1 ? '' : 's'}';
  if (away.inDays >= 14) return n(away.inDays ~/ 7, 'week');
  if (away.inDays >= 1) return n(away.inDays, 'day');
  return n(away.inHours, 'hour');
}

/// What Home says after a long time away: how much is new and where.
String welcomeBackText(Duration away, NewSince news) {
  final parts = <String>[
    if (news.dms > 0) '${news.dms} ${news.dms == 1 ? 'DM' : 'DMs'}',
    if (news.channels > 0) '${news.channels} ${news.channels == 1 ? 'channel' : 'channels'}${_where(news.servers)}',
  ];
  final what = switch (parts) {
    [] => 'nothing new',
    [final one] => 'new messages in $one',
    [final a, final b] => 'new messages in $a and $b',
    _ => 'new messages in ${parts.join(', ')}',
  };
  final mentions = news.mentions == 0
      ? ''
      : ', ${news.mentions} ${news.mentions == 1 ? 'mentioning you' : 'mentions of you'}';
  return 'You were away ${awayFor(away)}: $what$mentions.';
}

String _where(List<String> servers) => switch (servers) {
  [] => '',
  [final a] => ' in $a',
  [final a, final b] => ' in $a and $b',
  [final a, final b, ...final rest] => ' in $a, $b and ${rest.length} more',
};

/// Away this long, Home welcomes you back.
const welcomeBackAfter = Duration(hours: 8);

/// Home's welcome back: how long you were away, what's new and where, and
/// a way into Catch up.
class WelcomeBack extends StatelessWidget {
  const WelcomeBack({super.key, required this.away, required this.news, required this.onCatchUp, this.onDismiss});

  final Duration away;
  final NewSince news;
  final VoidCallback onCatchUp;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.fromLTRB(0, 8, 0, 4),
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 6),
      decoration: ShapeDecoration(
        color: Color.alphaBlend(c.accent.withValues(alpha: 0.12), c.panel),
        shape: context.shapes.control().copyWith(side: BorderSide(color: c.accent.withValues(alpha: 0.4))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.waving_hand_rounded, size: 18, color: c.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  context.l.welcomeBack,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 14.5),
                ),
              ),
              if (onDismiss != null)
                IconButton(
                  tooltip: context.l.dismiss,
                  visualDensity: VisualDensity.compact,
                  onPressed: onDismiss,
                  icon: Icon(Icons.close_rounded, size: 18, color: c.textMuted),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text(welcomeBackText(away, news), style: TextStyle(color: c.textMuted, fontSize: 13.5)),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton.icon(
              onPressed: onCatchUp,
              icon: const Icon(catchUpIcon, size: 18),
              label: Text(context.l.catchUp),
            ),
          ),
        ],
      ),
    );
  }
}

/// Every unread message across channels and DMs in one scroll, the most
/// important first: DMs and mentions, VIPs, followed threads, then
/// channels a server at a time. Each room's messages look as they do in
/// the channel and can be reacted and replied to in place; "Done" marks a
/// room read (with Undo) and moves on. J / K move between rooms and E is
/// Done; on phones, a room swipes away.
class CatchUpView extends StatefulWidget {
  const CatchUpView({
    super.key,
    required this.calls,
    required this.place,
    required this.onOpen,
    required this.onOpenRoom,
    this.roomName,
    this.onMatrixLink,
    this.refreshKey,
    this.onBack,
  });

  final CatchUpCalls calls;
  final MentionPlace Function(UnreadRoom room) place;

  /// A message tapped: open its room there (or its thread).
  final ValueChanged<MessageNotification> onOpen;

  /// A room's name tapped, or one marked unread with nothing in it.
  final ValueChanged<String> onOpenRoom;

  final String? Function(String roomId)? roomName;
  final bool Function(MatrixLink link)? onMatrixLink;

  /// Changes when rooms may have been read or written in.
  final Object? refreshKey;
  final VoidCallback? onBack;

  @override
  State<CatchUpView> createState() => _CatchUpViewState();
}

class _CatchUpViewState extends State<CatchUpView> {
  List<UnreadRoom>? _rooms;
  Object? _error;
  CatchUpFilter _filter = const AllRooms();

  /// Rooms done, hidden until Undo runs out and they're marked read.
  final _pending = <String, Timer>{};

  /// Rooms marked read by scrolling past them: kept in place, dimmed, so
  /// the list doesn't jump.
  final _readQuietly = <String>{};

  /// The room J / K / E act on.
  String? _focused;

  /// J or K pressed: show which room has the focus.
  bool _keyboard = false;

  final _keys = <String, GlobalKey>{};
  final _scroll = ScrollController();
  final _focus = FocusNode(debugLabel: 'catch up');
  Timer? _again;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CatchUpView old) {
    super.didUpdateWidget(old);
    if (old.refreshKey != widget.refreshKey) {
      // Syncs come in bursts; once they settle is enough.
      _again?.cancel();
      _again = Timer(const Duration(milliseconds: 600), _load);
    }
  }

  @override
  void dispose() {
    _again?.cancel();
    // Leaving doesn't undo what's done.
    final done = [..._pending.keys];
    for (final t in _pending.values) {
      t.cancel();
    }
    if (done.isNotEmpty) unawaited(widget.calls.markRead(done).catchError((_) {}));
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rooms = await widget.calls.load();
      if (!mounted) return;
      setState(() {
        // Read by scrolling past, they stay where they were.
        final kept = [
          for (final r in _rooms ?? const <UnreadRoom>[])
            if (_readQuietly.contains(r.roomId) && !rooms.any((n) => n.roomId == r.roomId)) r,
        ];
        _readQuietly.retainWhere((id) => kept.any((r) => r.roomId == id) || rooms.any((r) => r.roomId == id));
        _rooms = [...kept, ...rooms];
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  List<UnreadRoom> get _shown => [
    for (final r in _rooms ?? const <UnreadRoom>[])
      if (!_pending.containsKey(r.roomId) && passes(_filter, r, widget.place(r))) r,
  ];

  /// Servers with something unread, for their chips, in the order shown.
  List<String> get _servers {
    final out = <String>[];
    for (final r in _rooms ?? const <UnreadRoom>[]) {
      if (_pending.containsKey(r.roomId)) continue;
      if (widget.place(r).server case final s? when !out.contains(s)) out.add(s);
    }
    return out;
  }

  void _showError(Object e) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(context.l.couldntMarkRead(errorText(e)))));
  }

  /// Hides [rooms], marks them read once Undo's run out, and moves on.
  void _done(List<String> rooms) {
    if (rooms.isEmpty) return;
    final shown = _shown;
    final at = shown.indexWhere((r) => r.roomId == _focused);
    setState(() {
      for (final id in rooms) {
        _pending[id]?.cancel();
        _pending[id] = Timer(undoFor, () => _commit([id]));
      }
      if (rooms.contains(_focused)) {
        final rest = shown.where((r) => !rooms.contains(r.roomId)).toList();
        _focused = rest.isEmpty ? null : rest[at.clamp(0, rest.length - 1)].roomId;
      }
    });
    final name = rooms.length == 1 ? _nameOf(rooms.single) : '${rooms.length} conversations';
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        duration: undoFor,
        // Gone when Undo runs out: Flutter keeps one with an action until
        // it's tapped, otherwise.
        persist: false,
        content: Text(context.l.markedRead(name)),
        action: SnackBarAction(label: context.l.undo, onPressed: () => _undo(rooms)),
      ),
    );
  }

  String _nameOf(String roomId) {
    final room = _rooms?.where((r) => r.roomId == roomId).firstOrNull;
    if (room == null) return 'it';
    final place = widget.place(room);
    return place.direct ? place.name : '#${place.name}';
  }

  void _undo(List<String> rooms) {
    if (!mounted) return;
    setState(() {
      for (final id in rooms) {
        _pending.remove(id)?.cancel();
      }
      _focused = rooms.first;
    });
  }

  Future<void> _commit(List<String> rooms) async {
    try {
      await widget.calls.markRead(rooms);
      if (!mounted) return;
      setState(() {
        _rooms = [...?_rooms]..removeWhere((r) => rooms.contains(r.roomId));
        rooms.forEach(_pending.remove);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => rooms.forEach(_pending.remove));
      _showError(e);
    }
  }

  bool _checkPending = false;

  /// Marks rooms scrolled past read, if chosen, leaving them in place;
  /// looked at once the scroll's laid out.
  bool _scrolled(ScrollNotification n) {
    if (!readOnScroll.value || n.metrics.axis != Axis.vertical || _checkPending) return false;
    final scrollable = n.context;
    if (scrollable == null) return false;
    _checkPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkPending = false;
      if (mounted && scrollable.mounted) _markPassed(scrollable);
    });
    return false;
  }

  void _markPassed(BuildContext scrollable) {
    final viewport = scrollable.findRenderObject();
    if (viewport is! RenderBox) return;
    final passed = <String>[];
    // Rooms are built only near the screen: one not built before the first
    // that is has been scrolled past too.
    var reached = false;
    for (final r in _shown) {
      final box = _keys[r.roomId]?.currentContext?.findRenderObject();
      final built = box is RenderBox && box.attached;
      if (!built && reached) break;
      reached |= built;
      if (_readQuietly.contains(r.roomId)) continue;
      // Gone above the list's top edge.
      if (!built || box.localToGlobal(Offset(0, box.size.height), ancestor: viewport).dy < 0) passed.add(r.roomId);
    }
    if (!reached) return;
    if (passed.isEmpty) return;
    setState(() => _readQuietly.addAll(passed));
    widget.calls.markRead(passed).catchError((Object e) {
      if (mounted) {
        setState(() => _readQuietly.removeAll(passed));
        _showError(e);
      }
    });
  }

  void _step(int by) {
    final shown = _shown;
    if (shown.isEmpty) return;
    final at = shown.indexWhere((r) => r.roomId == _focused);
    final next = at < 0 ? 0 : (at + by).clamp(0, shown.length - 1);
    setState(() {
      _keyboard = true;
      _focused = shown[next].roomId;
    });
    final target = _keys[shown[next].roomId]?.currentContext;
    if (target != null) {
      unawaited(Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 180), alignment: 0.05));
    }
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    // Typing a reply isn't a shortcut.
    if (FocusManager.instance.primaryFocus?.context?.widget is EditableText) return KeyEventResult.ignored;
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final shown = _shown;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.keyJ:
        _step(1);
      case LogicalKeyboardKey.keyK:
        _step(-1);
      case LogicalKeyboardKey.keyE:
        final id = _focused ?? shown.firstOrNull?.roomId;
        if (id == null) return KeyEventResult.ignored;
        _keyboard = true;
        _done([id]);
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.keyO:
        final room = shown.where((r) => r.roomId == _focused).firstOrNull;
        if (room == null) return KeyEventResult.ignored;
        _openRoom(room);
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  bool get _touch => switch (Theme.of(context).platform) {
    TargetPlatform.android || TargetPlatform.iOS => true,
    _ => false,
  };

  void _openRoom(UnreadRoom room) {
    final first = room.messages.firstOrNull;
    first == null ? widget.onOpenRoom(room.roomId) : widget.onOpen(first);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shown = _shown;
    final unread = shown.where((r) => !_readQuietly.contains(r.roomId)).toList();
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _key,
      child: Container(
        color: c.chatFill,
        child: Column(
          children: [
            RoomHeader(
              name: 'Catch up',
              icon: catchUpIcon,
              subtitle: unread.isEmpty
                  ? 'Everywhere'
                  : '${unread.length} ${unread.length == 1 ? 'conversation' : 'conversations'}'
                        '${_touch ? '' : ' · J / K to move, E when done'}',
              onBack: widget.onBack,
              actions: [
                IconButton(
                  tooltip: context.l.markAllRead,
                  onPressed: unread.isEmpty ? null : () => _done([for (final r in unread) r.roomId]),
                  icon: Icon(Icons.done_all_rounded, size: 22, color: c.textMuted),
                ),
                ValueListenableBuilder(
                  valueListenable: readOnScroll,
                  builder: (context, on, _) => PopupMenuButton<void>(
                    tooltip: context.l.more,
                    icon: Icon(Icons.more_vert_rounded, color: c.textMuted),
                    itemBuilder: (_) => [
                      CheckedPopupMenuItem(
                        checked: on,
                        onTap: () => unawaited(setReadOnScroll(!on)),
                        child: Text(context.l.markReadAsIScrollPast),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_rooms?.isNotEmpty ?? false) _chips(),
            Expanded(child: _body(shown)),
          ],
        ),
      ),
    );
  }

  Widget _chips() {
    final c = context.colors;
    Widget chip(String label, CatchUpFilter filter, {IconData? icon}) => Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label),
        avatar: icon == null ? null : Icon(icon, size: 16),
        showCheckmark: false,
        selected: _filter == filter,
        onSelected: (_) => setState(() => _filter = filter),
        visualDensity: VisualDensity.compact,
      ),
    );
    return Container(
      height: 44,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        children: [
          chip('All', const AllRooms()),
          chip('DMs', const DmsOnly(), icon: Icons.alternate_email_rounded),
          chip('Mentions', const MentionsOnly(), icon: Icons.notifications_active_rounded),
          for (final s in _servers) chip(s, OneServer(s)),
        ],
      ),
    );
  }

  Widget _body(List<UnreadRoom> shown) {
    final c = context.colors;
    if (_rooms == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : Center(
              child: Text(context.l.couldntLoadUnreads(errorText(_error!)), style: TextStyle(color: c.textMuted)),
            );
    }
    final touch = _touch;
    return NotificationListener<ScrollNotification>(
      onNotification: _scrolled,
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView.builder(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          itemCount: shown.isEmpty ? 1 : shown.length,
          itemBuilder: (context, i) {
            if (shown.isEmpty) return _CaughtUp(filtered: _filter != const AllRooms());
            final r = shown[i];
            final place = widget.place(r);
            final title = sectionTitle(r.reason, place);
            final previous = i == 0 ? null : shown[i - 1];
            final newSection = previous == null || sectionTitle(previous.reason, widget.place(previous)) != title;
            Widget card = _RoomCard(
              key: _keys.putIfAbsent(r.roomId, GlobalKey.new),
              room: r,
              place: place,
              calls: widget.calls,
              focused: _keyboard && r.roomId == _focused,
              read: _readQuietly.contains(r.roomId),
              roomName: widget.roomName,
              onMatrixLink: widget.onMatrixLink,
              onOpen: widget.onOpen,
              onOpenRoom: () => _openRoom(r),
              onDone: () => _done([r.roomId]),
              onFocus: () => setState(() => _focused = r.roomId),
            );
            if (touch && !_readQuietly.contains(r.roomId)) {
              card = Dismissible(
                key: ValueKey('swipe:${r.roomId}'),
                onDismissed: (_) => _done([r.roomId]),
                background: _SwipeDone(alignment: AlignmentDirectional.centerStart),
                secondaryBackground: _SwipeDone(alignment: AlignmentDirectional.centerEnd),
                child: card,
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (newSection)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                    child: Text(
                      title.toUpperCase(),
                      style: TextStyle(
                        color: c.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                card,
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SwipeDone extends StatelessWidget {
  const _SwipeDone({required this.alignment});

  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 24),
      alignment: alignment,
      decoration: ShapeDecoration(color: c.online.withValues(alpha: 0.25), shape: context.shapes.surface()),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.done_rounded, color: c.online),
          const SizedBox(width: 6),
          Text(
            context.l.done,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _CaughtUp extends StatelessWidget {
  const _CaughtUp({this.filtered = false});

  /// Nothing among the rooms a chip picked, but maybe elsewhere.
  final bool filtered;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 64, horizontal: 16),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(color: c.panel, shape: BoxShape.circle),
            child: Icon(Icons.done_all_rounded, size: 36, color: c.textFaint),
          ),
          const SizedBox(height: 16),
          Text(
            filtered ? 'Nothing new here' : 'You\'re all caught up',
            style: TextStyle(color: c.text, fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            filtered
                ? 'Pick All to see the rest.'
                : 'New messages in your channels and DMs show up here until you\'ve read them. Muted ones stay out.',
            textAlign: TextAlign.center,
            style: TextStyle(color: c.textMuted, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

/// One room's unread messages under its name, oldest first, as the
/// channel shows them where its timeline's open, to react and reply to.
class _RoomCard extends StatefulWidget {
  const _RoomCard({
    super.key,
    required this.room,
    required this.place,
    required this.calls,
    required this.focused,
    required this.read,
    required this.onOpen,
    required this.onOpenRoom,
    required this.onDone,
    required this.onFocus,
    this.roomName,
    this.onMatrixLink,
  });

  final UnreadRoom room;
  final MentionPlace place;
  final CatchUpCalls calls;
  final bool focused;

  /// Marked read by scrolling past it.
  final bool read;
  final ValueChanged<MessageNotification> onOpen;
  final VoidCallback onOpenRoom;
  final VoidCallback onDone;
  final VoidCallback onFocus;
  final String? Function(String roomId)? roomName;
  final bool Function(MatrixLink link)? onMatrixLink;

  @override
  State<_RoomCard> createState() => _RoomCardState();
}

class _RoomCardState extends State<_RoomCard> {
  TimelineController? _timeline;
  EventEntry? _replyingTo;
  final _reply = TextEditingController();
  final _replyFocus = FocusNode();
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    final open = widget.calls.openTimeline;
    if (open == null || widget.room.messages.isEmpty) return;
    try {
      final kind = widget.place.server == null ? TimelineKind.standalone : TimelineKind.serverChannel;
      final timeline = await open(widget.room.roomId, kind);
      if (!mounted) {
        timeline.dispose();
        return;
      }
      setState(() => _timeline = TimelineController(timeline)..addListener(_changed));
    } catch (e) {
      // Plain lines stay.
      debugPrint('catch up: ${widget.room.roomId}: $e');
    }
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _timeline?.removeListener(_changed);
    _timeline?.dispose();
    _reply.dispose();
    _replyFocus.dispose();
    super.dispose();
  }

  Future<void> _guard(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      if (isClosedHandle(e)) return;
      if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(errorText(e))));
    }
  }

  MessageActions _actions(TimelineController t) => MessageActions(
    onReact: (e, key) => _guard(() => t.timeline.toggleReaction(item: e.id, key: key)),
    onReply: (e) {
      setState(() => _replyingTo = e);
      _replyFocus.requestFocus();
    },
    onEdit: (_) {},
    onDelete: (_) {},
    onNeedReply: (id) => _guard(() => t.timeline.fetchReply(eventId: id)),
    roomName: widget.roomName ?? (_) => null,
    onMatrixLink: widget.onMatrixLink,
    onShowEvent: (id) => widget.onOpen(_messageOr(id)),
    onOpenThread: (e) {
      if (e.id case ItemId_Event(:final field0)) widget.onOpen(_messageOr(field0, thread: field0));
    },
    linkPreviews: t.previewsAllowed,
    bundledPreviews: t.bundledPreviewsAllowed,
    onVote: (e, answers) => _guard(() => t.timeline.vote(item: e.id, answers: answers)),
    onError: (text) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text))),
  );

  /// The unread message [eventId], or one standing for it, to open.
  MessageNotification _messageOr(String eventId, {String? thread}) {
    final m = widget.room.messages.where((m) => m.eventId == eventId).firstOrNull;
    if (m != null && thread == null) return m;
    final any = widget.room.messages.first;
    return MessageNotification(
      roomId: widget.room.roomId,
      eventId: eventId,
      senderId: any.senderId,
      senderName: any.senderName,
      isDirect: any.isDirect,
      body: '',
      highlight: false,
      invite: false,
      timestamp: any.timestamp,
      threadRoot: thread ?? m?.threadRoot,
    );
  }

  Future<void> _send() async {
    final t = _timeline;
    final text = _reply.text.trim();
    if (t == null || text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      t.replyTo(_replyingTo);
      await t.submit(text);
      if (!mounted) return;
      _reply.clear();
      setState(() => _replyingTo = null);
      final where = widget.place.direct ? widget.place.name : '#${widget.place.name}';
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(context.l.repliedIn(where))));
    } catch (e) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(errorText(e))));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// The timeline's entry for [m], when it's in the main timeline and
  /// loaded.
  EventEntry? _entryOf(MessageNotification m) {
    final t = _timeline;
    if (t == null || m.threadRoot != null || m.eventId == null) return null;
    for (final e in t.entries.reversed) {
      if (e case TimelineEntry_Event(:final field0) when field0.id == ItemId.event(m.eventId!)) return field0;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final room = widget.room;
    final place = widget.place;
    final messages = room.messages;
    final t = _timeline;
    final actions = t == null ? null : _actions(t);
    final card = Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: ShapeDecoration(
        color: c.panel,
        shape: context.shapes.surface().copyWith(
          side: BorderSide(color: widget.focused ? c.accent : c.border, width: widget.focused ? 2 : 1),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: widget.onOpenRoom,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
              child: Row(
                children: [
                  Icon(place.direct ? Icons.alternate_email_rounded : Icons.tag_rounded, size: 18, color: c.textFaint),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          flex: 3,
                          child: Text(
                            place.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 14.5),
                          ),
                        ),
                        if (place.server case final server?) ...[
                          Text('  ·  ', style: TextStyle(color: c.textFaint, fontSize: 13)),
                          Flexible(
                            flex: 2,
                            child: Text(
                              server,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: c.textMuted, fontSize: 13),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (widget.read)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      child: Text(context.l.read, style: TextStyle(color: c.textFaint, fontSize: 12.5)),
                    )
                  else
                    TextButton.icon(
                      onPressed: widget.onDone,
                      style: TextButton.styleFrom(foregroundColor: c.textMuted, visualDensity: VisualDensity.compact),
                      icon: const Icon(Icons.done_rounded, size: 16),
                      label: Text(context.l.done, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                    ),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: c.border),
          if (messages.isEmpty)
            InkWell(
              onTap: widget.onOpenRoom,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(context.l.markedUnread, style: TextStyle(color: c.textMuted, fontSize: 13.5)),
              ),
            ),
          if (room.more && messages.isNotEmpty)
            InkWell(
              onTap: () => widget.onOpen(messages.first),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Text(
                  context.l.earlierUnreadMessagesAreInThe,
                  style: TextStyle(color: c.textMuted, fontSize: 12.5, fontStyle: FontStyle.italic),
                ),
              ),
            ),
          for (final (i, m) in messages.indexed)
            if ((_entryOf(m), actions) case (final entry?, final actions?))
              MessageTile(key: ValueKey(m.eventId), event: entry, grouped: _grouped(i), actions: actions)
            else
              _MessageRow(
                key: ValueKey(m.eventId ?? m.timestamp),
                message: m,
                grouped: _grouped(i),
                onOpen: () => widget.onOpen(m),
              ),
          if (t != null && messages.isNotEmpty) _replyBox(),
          const SizedBox(height: 6),
        ],
      ),
    );
    return Focus(
      canRequestFocus: false,
      onFocusChange: (inside) {
        if (inside) widget.onFocus();
      },
      child: Opacity(opacity: widget.read ? 0.55 : 1, child: card),
    );
  }

  /// Consecutive messages from one person share their name.
  bool _grouped(int i) {
    final m = widget.room.messages;
    return i > 0 &&
        m[i - 1].senderId == m[i].senderId &&
        (m[i].timestamp - m[i - 1].timestamp).toInt() < 7 * 60 * 1000 &&
        m[i - 1].threadRoot == m[i].threadRoot;
  }

  Widget _replyBox() {
    final c = context.colors;
    final to = _replyingTo;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (to != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Icon(Icons.reply_rounded, size: 14, color: c.textFaint),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Replying to ${to.senderName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.textMuted, fontSize: 12.5),
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _replyingTo = null),
                    child: Icon(Icons.close_rounded, size: 16, color: c.textFaint),
                  ),
                ],
              ),
            ),
          TextField(
            controller: _reply,
            focusNode: _replyFocus,
            enabled: !_sending,
            minLines: 1,
            maxLines: 5,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
            style: TextStyle(color: c.text, fontSize: 14.5),
            decoration: InputDecoration(
              isDense: true,
              hintText: widget.place.direct ? 'Message ${widget.place.name}' : 'Message #${widget.place.name}',
              suffixIcon: IconButton(
                tooltip: context.l.send,
                onPressed: _sending ? null : _send,
                icon: Icon(Icons.send_rounded, size: 18, color: c.textMuted),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A message as a plain line, where the room's timeline isn't open or
/// doesn't have it (a thread reply, or older than it's loaded).
class _MessageRow extends StatefulWidget {
  const _MessageRow({super.key, required this.message, required this.grouped, required this.onOpen});

  final MessageNotification message;
  final bool grouped;
  final VoidCallback onOpen;

  @override
  State<_MessageRow> createState() => _MessageRowState();
}

class _MessageRowState extends State<_MessageRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final m = widget.message;
    final body = Text(
      m.body,
      maxLines: 6,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: c.text, fontSize: 15, height: 1.35),
    );
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: InkWell(
        onTap: widget.onOpen,
        child: Container(
          color: _hover ? c.hover : null,
          padding: EdgeInsets.fromLTRB(12, widget.grouped ? 2 : 8, 12, 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 36,
                child: widget.grouped
                    ? null
                    : Playing(
                        play: _hover,
                        child: Avatar(userId: m.senderId, name: m.senderName, mxc: m.senderAvatar, size: 36),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: widget.grouped
                    ? body
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  m.senderName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: userColor(m.senderId),
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              FlairTag(userId: m.senderId, size: 10),
                              const SizedBox(width: 8),
                              Text(
                                formatStamp(context, m.timestamp),
                                style: TextStyle(color: c.textFaint, fontSize: 12),
                              ),
                              if (m.threadRoot != null) ...[
                                const SizedBox(width: 8),
                                Icon(threadIcon, size: 14, color: c.textFaint),
                                const SizedBox(width: 3),
                                Text(context.l.inAThread, style: TextStyle(color: c.textFaint, fontSize: 12)),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          body,
                        ],
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What the title bar's Catch up button needs, from Home.
class CatchUpScope extends InheritedWidget {
  const CatchUpScope({super.key, required this.rooms, required this.onOpen, required super.child});

  /// Conversations with something unread.
  final int rooms;
  final VoidCallback onOpen;

  static CatchUpScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<CatchUpScope>();

  @override
  bool updateShouldNotify(CatchUpScope old) => old.rooms != rooms;
}

/// Catch up in a room's title bar, with how many conversations are
/// unread; nothing outside a [CatchUpScope].
class CatchUpButton extends StatelessWidget {
  const CatchUpButton({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = CatchUpScope.maybeOf(context);
    if (scope == null) return const SizedBox.shrink();
    final c = context.colors;
    final n = scope.rooms;
    return IconButton(
      tooltip: n == 0 ? 'Catch up' : 'Catch up: $n unread ${n == 1 ? 'conversation' : 'conversations'}',
      onPressed: scope.onOpen,
      icon: Badge(
        isLabelVisible: n > 0,
        label: Text(n > 99 ? '99+' : '$n'),
        backgroundColor: c.accent,
        textColor: c.onAccent,
        child: Icon(catchUpIcon, color: c.textMuted),
      ),
    );
  }
}
