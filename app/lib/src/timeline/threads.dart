import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../clock.dart';
import '../followed_threads.dart';
import '../links.dart';
import '../rust/api/client.dart';
import '../rust/api/timeline.dart';
import '../rust/api/timeline_types.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/server_rail.dart' show MentionBadge;
import 'composer.dart';
import 'message_list.dart';
import 'pins.dart';
import 'thread_reads.dart';
import 'timeline_controller.dart';
import 'uploads.dart';
import '../errors.dart';
import '../l10n.dart';

const threadIcon = Icons.forum_outlined;

/// "just now", "5m ago", "3h ago", "2d ago", then the date.
String ago(BuildContext context, BigInt timestampMs) {
  final time = DateTime.fromMillisecondsSinceEpoch(timestampMs.toInt());
  final gap = clock().difference(time);
  if (gap.inMinutes < 1) return 'just now';
  if (gap.inHours < 1) return '${gap.inMinutes}m ago';
  if (gap.inDays < 1) return '${gap.inHours}h ago';
  if (gap.inDays < 7) return '${gap.inDays}d ago';
  return MaterialLocalizations.of(context).formatCompactDate(time);
}

String _replies(int n) => words.nReplies(n);

/// A thread's name, Discord-style: the start of the message it grew from.
String threadTitle(EventEntry root) {
  final text = switch (root.content) {
    EntryContent_Text(:final body) => body,
    EntryContent_Media(:final caption, :final filename) => caption ?? filename,
    EntryContent_Gallery(:final caption, :final items) => caption ?? items.firstOrNull?.filename ?? '',
    EntryContent_Sticker(:final body) => body,
    EntryContent_Gif(:final field0) => field0.title.isEmpty ? (field0.sticker ? words.sticker3 : 'GIF') : field0.title,
    EntryContent_Poll(:final field0) => field0.question,
    EntryContent_Checklist(:final field0) => field0.title,
    EntryContent_Lfg(:final field0) => '${words.lookingForGroup}: ${field0.game}',
    EntryContent_EventAnnouncement(:final body) => body.split('\n').first,
    EntryContent_VerificationRequest() => words.askedToVerify2,
    _ => '',
  };
  final line = text.replaceAll('\n', ' ').trim();
  return line.isEmpty ? words.thread : line;
}

/// Under a message that starts a thread: the reply count and the newest reply.
class ThreadChip extends StatelessWidget {
  const ThreadChip({super.key, required this.thread, required this.onTap, this.memberOf, this.news});

  final ThreadSummary thread;

  /// What it has that we haven't read, if that's known.
  final ThreadNews? news;
  final VoidCallback onTap;
  final Member? Function(String userId)? memberOf;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final latest = thread.latest;
    final unread = news?.unread ?? false;
    final mentions = news?.mentions ?? 0;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: Material(
        color: c.panel,
        shape: context.shapes.control(6),
        child: InkWell(
          onTap: onTap,
          customBorder: context.shapes.control(6),
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
            decoration: ShapeDecoration(
              shape: context.shapes.control(6).copyWith(side: BorderSide(color: c.border)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(threadIcon, size: 15, color: c.accent),
                    const SizedBox(width: 6),
                    Text(
                      _replies(thread.replies),
                      style: TextStyle(color: c.accent, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 16, color: c.accent),
                    if (mentions > 0) ...[
                      const SizedBox(width: 4),
                      Semantics(
                        label: context.l.unreadMentions,
                        child: MentionBadge(count: mentions),
                      ),
                    ] else if (unread) ...[
                      const SizedBox(width: 4),
                      const NewRepliesPill(),
                    ],
                  ],
                ),
                if (latest != null) ...[const SizedBox(height: 4), _LatestLine(event: latest, memberOf: memberOf)],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Avatar, name, one line of text and how long ago.
class _LatestLine extends StatelessWidget {
  const _LatestLine({required this.event, this.memberOf});

  final ThreadEvent event;
  final Member? Function(String userId)? memberOf;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final member = memberOf?.call(event.sender);
    final name = displayName(event.sender, member?.name ?? event.senderName);
    return Row(
      children: [
        Avatar(userId: event.sender, name: name, mxc: member?.avatarUrl ?? event.senderAvatar, size: 18),
        const SizedBox(width: 6),
        Text(
          name,
          style: TextStyle(color: userColor(event.sender), fontWeight: FontWeight.w600, fontSize: 13),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            event.body.replaceAll('\n', ' '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.textMuted, fontSize: 13),
          ),
        ),
        const SizedBox(width: 8),
        Text(ago(context, event.timestampMs), style: TextStyle(color: c.textFaint, fontSize: 12)),
      ],
    );
  }
}

/// Header of the thread and thread list panels.
/// The title bar of a panel beside the channel.
class PanelHeader extends StatelessWidget {
  const PanelHeader({
    super.key,
    required this.title,
    required this.onClose,
    this.subtitle,
    this.onBack,
    this.icon = threadIcon,
    this.actions = const [],
  });

  final String title;

  /// Buttons before the close button.
  final List<Widget> actions;
  final IconData icon;
  final String? subtitle;
  final VoidCallback onClose;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      height: MediaQuery.textScalerOf(context).scale(48),
      padding: EdgeInsets.only(left: onBack == null ? 16 : 4, right: 4),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          if (onBack != null)
            IconButton(
              tooltip: context.l.back,
              onPressed: onBack,
              icon: Icon(Icons.arrow_back_rounded, color: c.textMuted),
            ),
          Icon(icon, color: c.textFaint, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: subtitle == null ? 16 : 15),
                ),
                if (subtitle != null)
                  Text(
                    subtitle!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.textMuted, fontSize: 12),
                  ),
              ],
            ),
          ),
          ...actions,
          IconButton(
            tooltip: context.l.close,
            onPressed: onClose,
            icon: Icon(Icons.close_rounded, color: c.textMuted),
          ),
        ],
      ),
    );
  }
}

/// One thread: its messages from the root on, and a composer that replies in it.
class ThreadPanel extends StatefulWidget {
  const ThreadPanel({
    super.key,
    required this.client,
    required this.roomId,
    required this.rootId,
    required this.title,
    required this.roomName,
    required this.kind,
    required this.resolveRoom,
    required this.onClose,
    required this.onError,
    this.onBack,
    this.memberOf,
    this.members = const [],
    this.channels = const [],
    this.onMatrixLink,
    this.onShowProfile,
    this.packs = const [],
    this.reveal,
    this.pins,
    this.deleteOthers = false,
    this.reads,
    this.followed,
  });

  final MiscordClient client;
  final String roomId;
  final String rootId;

  /// The threads we follow, kept for the channel list; else following goes
  /// straight to [client].
  final FollowedThreads? followed;

  /// The channel's thread reads, told when this one's been read.
  final ThreadReads? reads;

  /// The room's pinned messages, for the message menu.
  final PinActions? pins;

  /// Whether we may delete others' messages, as moderators do.
  final bool deleteOthers;

  /// A reply to scroll to once the thread has loaded.
  final Reveal? reveal;
  final String title;

  /// The channel the thread is in, shown beside its title.
  final String roomName;
  final TimelineKind kind;
  final String? Function(String roomId) resolveRoom;
  final VoidCallback onClose;
  final ValueChanged<String> onError;

  /// Back to the thread list, when the thread was opened from it.
  final VoidCallback? onBack;
  final Member? Function(String userId)? memberOf;
  final List<Member> members;
  final List<Channel> channels;
  final bool Function(MatrixLink link)? onMatrixLink;
  final void Function(String userId, Offset at)? onShowProfile;

  /// The channel's custom emoji and sticker packs.
  final List<ImagePack> packs;

  @override
  State<ThreadPanel> createState() => _ThreadPanelState();
}

class _ThreadPanelState extends State<ThreadPanel> {
  TimelineController? _controller;
  Object? _error;

  /// Whether we follow this thread; `null` until known.
  bool? _following;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void didUpdateWidget(ThreadPanel old) {
    super.didUpdateWidget(old);
    if (old.roomId != widget.roomId || old.rootId != widget.rootId) {
      _open();
    } else {
      _controller?.packs = widget.packs;
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final rootId = widget.rootId;
    _controller?.dispose();
    setState(() {
      _controller = null;
      _error = null;
      _following = null;
    });
    widget.client
        .threadFollowing(roomId: widget.roomId, root: rootId)
        .then((following) {
          if (mounted && widget.rootId == rootId) setState(() => _following = following);
        })
        .catchError((Object e) => debugPrint('thread following: $e'));
    try {
      final timeline = await widget.client.openTimeline(roomId: widget.roomId, kind: widget.kind, thread: rootId);
      if (!mounted || widget.rootId != rootId) {
        timeline.dispose();
        return;
      }
      setState(
        () => _controller = TimelineController(timeline)
          ..packs = widget.packs
          ..later = (client: widget.client, roomId: widget.roomId, thread: rootId)
          ..onRead = (() => widget.reads?.read(rootId))
          // Replying follows a thread.
          ..onSent = () {
            widget.followed?.replied(widget.roomId, rootId);
            if (mounted && widget.rootId == rootId) setState(() => _following = true);
          },
      );
    } catch (e) {
      if (mounted && widget.rootId == rootId) setState(() => _error = e);
    }
  }

  Future<void> _follow(bool follow) async {
    final rootId = widget.rootId;
    setState(() => _following = follow);
    try {
      if (widget.followed case final followed?) {
        await followed.setFollowing(widget.roomId, rootId, follow);
      } else {
        await widget.client.setThreadFollowing(roomId: widget.roomId, root: rootId, follow: follow);
      }
    } catch (e) {
      if (!mounted || widget.rootId != rootId) return;
      setState(() => _following = !follow);
      widget.onError('Couldn\'t ${follow ? 'follow' : 'unfollow'} the thread: ${errorText(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final controller = _controller;
    final following = _following;
    return Container(
      color: c.chatFill,
      // Files dropped on a thread (or a forum post) go with its reply, not
      // the channel's.
      child: UploadDropTarget(
        roomName: widget.roomName,
        thread: widget.title,
        enabled: controller != null,
        onFiles: (files) => controller?.attach(files),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PanelHeader(
              title: widget.title,
              subtitle: '#${widget.roomName}',
              onClose: widget.onClose,
              onBack: widget.onBack,
              actions: [if (following != null) FollowButton(following: following, onChanged: _follow)],
            ),
            Expanded(
              child: switch ((controller, _error)) {
                (_, final Object error) => Center(
                  child: Text(context.l.couldntOpenThisThread(errorText(error)), style: TextStyle(color: c.textMuted)),
                ),
                (null, _) => const Center(child: CircularProgressIndicator()),
                (final TimelineController controller, _) => MessageList(
                  key: ValueKey(('thread', widget.roomId, widget.rootId)),
                  controller: controller,
                  roomName: widget.roomName,
                  onError: widget.onError,
                  resolveRoom: widget.resolveRoom,
                  memberOf: widget.memberOf,
                  onMatrixLink: widget.onMatrixLink,
                  memoryKey: '${widget.roomId}/thread/${widget.rootId}',
                  inThread: true,
                  onShowProfile: widget.onShowProfile,
                  reveal: widget.reveal,
                  pins: widget.pins,
                  deleteOthers: widget.deleteOthers,
                ),
              },
            ),
            if (controller != null) ...[
              Composer(
                key: ValueKey(('thread', widget.rootId)),
                controller: controller,
                draftKey: '${widget.roomId}/thread/${widget.rootId}',
                roomName: widget.roomName,
                hint: context.l.replyInThread,
                onError: widget.onError,
                members: widget.members,
                channels: widget.channels,
                memberOf: widget.memberOf,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A channel's threads, most recently active first.
class ThreadListPanel extends StatefulWidget {
  const ThreadListPanel({
    super.key,
    required this.client,
    required this.roomId,
    required this.roomName,
    required this.onOpen,
    required this.onClose,
    this.memberOf,
    this.reads,
  });

  final MiscordClient client;
  final String roomId;
  final String roomName;

  /// Which threads have replies we haven't read.
  final ThreadReads? reads;

  /// Called with the root's event ID and the thread's title.
  final void Function(String rootId, String title) onOpen;
  final VoidCallback onClose;
  final Member? Function(String userId)? memberOf;

  @override
  State<ThreadListPanel> createState() => _ThreadListPanelState();
}

class _ThreadListPanelState extends State<ThreadListPanel> {
  ThreadList? _list;
  StreamSubscription<List<ThreadItem>>? _sub;
  List<ThreadItem> _items = const [];
  bool _loading = true;
  bool _end = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void didUpdateWidget(ThreadListPanel old) {
    super.didUpdateWidget(old);
    if (old.roomId != widget.roomId) _open();
  }

  @override
  void dispose() {
    _close();
    super.dispose();
  }

  void _close() {
    _sub?.cancel();
    _list?.dispose();
    _sub = null;
    _list = null;
  }

  Future<void> _open() async {
    final roomId = widget.roomId;
    _close();
    setState(() {
      _items = const [];
      _loading = true;
      _end = false;
      _error = null;
    });
    try {
      final list = await widget.client.openThreads(roomId: roomId);
      if (!mounted || widget.roomId != roomId) {
        list.dispose();
        return;
      }
      _list = list;
      _sub = list.watch().listen((items) {
        if (mounted) setState(() => _items = items);
      });
      await _more();
    } catch (e) {
      if (mounted && widget.roomId == roomId) setState(() => _error = e);
    }
  }

  Future<void> _more() async {
    final list = _list;
    if (list == null || _end) return;
    setState(() => _loading = true);
    try {
      final end = await list.paginate();
      if (mounted) setState(() => _end = end);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final Widget body;
    if (_error != null && _items.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Couldn\'t load threads: $_error', style: TextStyle(color: c.textMuted)),
        ),
      );
    } else if (_items.isEmpty && _loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_items.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(threadIcon, size: 48, color: c.textFaint),
              const SizedBox(height: 12),
              Text(
                context.l.noThreadsYet,
                style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 16),
              ),
              const SizedBox(height: 4),
              Text(
                context.l.startOneFromAnyMessageWith,
                textAlign: TextAlign.center,
                style: TextStyle(color: c.textMuted),
              ),
            ],
          ),
        ),
      );
    } else {
      body = NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (!_loading && !_end && n.metrics.extentAfter < 300) _more();
          return false;
        },
        child: ListenableBuilder(
          listenable: widget.reads ?? Listenable.merge(const []),
          builder: (context, _) => ListView.builder(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: _items.length + (_end ? 0 : 1),
            itemBuilder: (context, i) {
              if (i == _items.length) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: c.textFaint),
                    ),
                  ),
                );
              }
              final item = _items[i];
              return _ThreadRow(
                item: item,
                news: widget.reads?.of(item.root.eventId, item.latest),
                memberOf: widget.memberOf,
                onTap: () => widget.onOpen(item.root.eventId, threadTitleOf(item.root.body)),
              );
            },
          ),
        ),
      );
    }
    return Container(
      color: c.chatFill,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelHeader(title: context.l.threads, subtitle: '#${widget.roomName}', onClose: widget.onClose),
          Expanded(child: body),
        ],
      ),
    );
  }
}

String threadTitleOf(String body) {
  // A forum post starts with its title in bold on a line of its own.
  final post = RegExp(r'^\*\*((?:\\.|[^\\\n])+?)\*\*\s*(\n|$)').firstMatch(body.trimLeft());
  final line = plainOfMarkdown(post?.group(1) ?? body).replaceAll('\n', ' ').trim();
  return line.isEmpty ? words.thread : line;
}

/// `markdown` as it reads, without its marks: for a line of text where it
/// isn't drawn, such as a thread's title in the channel list.
String plainOfMarkdown(String markdown) {
  final lines = [
    for (final line in markdown.split('\n'))
      // Headings, quotes and list marks at a line's start.
      line.replaceFirst(RegExp(r'^\s{0,3}(#{1,6}\s+|>\s?|[-*+]\s+(?=\S))'), ''),
  ];
  return lines
      .join('\n')
      // Links and pictures by their text.
      .replaceAllMapped(RegExp(r'!?\[([^\]]*)\]\([^)]*\)'), (m) => m[1]!)
      // Bold, strikethrough, spoilers and code.
      .replaceAll(RegExp(r'(?<!\\)(\*\*|__|~~|\|\||`)'), '')
      // Italics, around a word.
      .replaceAllMapped(RegExp(r'(?<![\\\w])[*_](\S(?:.*?\S)?)[*_](?!\w)'), (m) => m[1]!)
      // What was escaped, as itself.
      .replaceAllMapped(RegExp(r'\\([\\`*_{}\[\]<>()#+\-.!|~])'), (m) => m[1]!);
}

class _ThreadRow extends StatelessWidget {
  const _ThreadRow({required this.item, required this.onTap, this.memberOf, this.news});

  final ThreadItem item;
  final ThreadNews? news;
  final VoidCallback onTap;
  final Member? Function(String userId)? memberOf;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final root = item.root;
    final latest = item.latest;
    final unread = news?.unread ?? false;
    final mentions = news?.mentions ?? 0;
    final member = memberOf?.call(root.sender);
    final name = displayName(root.sender, member?.name ?? root.senderName);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Material(
        color: c.panel,
        shape: context.shapes.control(),
        child: InkWell(
          onTap: onTap,
          customBorder: context.shapes.control(),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        threadTitleOf(root.body),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: unread ? c.text : c.textMuted,
                          fontWeight: unread ? FontWeight.w700 : FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    if (mentions > 0) ...[
                      const SizedBox(width: 8),
                      Semantics(
                        label: context.l.unreadMentions,
                        child: MentionBadge(count: mentions),
                      ),
                    ] else if (unread) ...[
                      const SizedBox(width: 8),
                      const NewRepliesPill(),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Avatar(userId: root.sender, name: name, mxc: member?.avatarUrl ?? root.senderAvatar, size: 18),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: userColor(root.sender), fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${_replies(item.replies)} · ${ago(context, (latest ?? root).timestampMs)}',
                      style: TextStyle(color: c.textFaint, fontSize: 12),
                    ),
                  ],
                ),
                if (latest != null) ...[const SizedBox(height: 6), _LatestLine(event: latest, memberOf: memberOf)],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "NEW", on a thread with replies we haven't read.
class NewRepliesPill extends StatelessWidget {
  const NewRepliesPill({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      label: context.l.newReplies,
      excludeSemantics: true,
      child: Container(
        height: 16,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        alignment: Alignment.center,
        decoration: ShapeDecoration(color: c.mention, shape: context.shapes.control(4)),
        child: Text(
          context.l.newLabel,
          style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.4),
        ),
      ),
    );
  }
}

/// Follows or unfollows a thread: every reply in a followed one notifies,
/// even where its channel only notifies for mentions. Replying or being
/// mentioned in a thread follows it too.
class FollowButton extends StatelessWidget {
  const FollowButton({super.key, required this.following, required this.onChanged});

  final bool following;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return IconButton(
      tooltip: following ? context.l.unfollowThread : context.l.followThreadEveryReplyNotifies,
      isSelected: following,
      onPressed: () => onChanged(!following),
      icon: Icon(
        following ? Icons.notifications_active_rounded : Icons.notifications_none_rounded,
        color: following ? c.text : c.textMuted,
      ),
    );
  }
}
