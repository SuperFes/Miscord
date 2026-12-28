import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'dart:typed_data';

import '../errors.dart';
import '../media.dart' show MediaScope;
import '../picture_edit/edit.dart' show PictureFrame;
import '../picture_edit/editor.dart' show fitPicture;
import '../widgets/server_setup.dart' show PickImage, pickPicture;
import '../l10n.dart';
import '../rust/api/client.dart';
import '../rust/api/forum.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/server_rail.dart' show MentionBadge;
import 'thread_reads.dart';
import 'threads.dart' show NewRepliesPill, ago;

/// How a forum's posts are sorted.
enum ForumSort { activity, created }

/// What a forum needs of the app: its posts, and posting. A seam for tests.
abstract class ForumBackend {
  Future<ForumPostList> open(String roomId);
  Future<String> post(String roomId, String title, String text, List<String> tags);

  /// Posts with a picture, which its card and the gallery show.
  Future<String> postPicture(
    String roomId,
    String title,
    String text,
    List<String> tags,
    Uint8List data,
    String filename,
  );
  Future<void> saveTags(String roomId, List<ForumTag> tags);
}

class RustForumBackend implements ForumBackend {
  RustForumBackend(this.client);

  final MiscordClient client;

  @override
  Future<ForumPostList> open(String roomId) => client.openForumPosts(roomId: roomId);

  @override
  Future<String> post(String roomId, String title, String text, List<String> tags) =>
      client.forumPost(roomId: roomId, title: title, text: text, tags: tags);

  @override
  Future<String> postPicture(
    String roomId,
    String title,
    String text,
    List<String> tags,
    Uint8List data,
    String filename,
  ) => client.forumPostPicture(roomId: roomId, title: title, text: text, tags: tags, data: data, filename: filename);

  @override
  Future<void> saveTags(String roomId, List<ForumTag> tags) => client.setForumTags(roomId: roomId, tags: tags);
}

/// A forum channel, as Discord's: its posts as cards, the most recently
/// active first (or the newest), filtered by tag, and a button for a new
/// one. A post opens as its thread.
class ForumBoard extends StatefulWidget {
  const ForumBoard({
    super.key,
    required this.backend,
    required this.posts,
    required this.roomId,
    required this.roomName,
    required this.tags,
    required this.onOpen,
    this.onSeen,
    this.canPost = true,
    this.onEditTags,
    this.memberOf,
    this.reads,
    this.onError,
    this.gallery = false,
    this.onSetGallery,
    this.pickImage = pickPicture,
  });

  final ForumBackend backend;

  /// Laid out as a grid of its posts' pictures, as Discord's media channels.
  final bool gallery;

  /// For those who may change it: as a gallery or a list.
  final ValueChanged<bool>? onSetGallery;

  /// Where a new post's picture comes from; tests give their own.
  final PickImage pickImage;

  /// Opens the list of posts; `backend.open` normally.
  final Future<ForumPostList> Function() posts;
  final String roomId;
  final String roomName;
  final List<ForumTag> tags;

  /// Called with a post's ID (its thread's root) and title.
  final void Function(String rootId, String title) onOpen;
  final bool canPost;

  /// Marks the forum read, as its posts are looked at: as a channel's
  /// messages are once seen, or its new posts would leave it unread for
  /// good. Not while the app's out of sight.
  final VoidCallback? onSeen;

  /// For those who may change the forum's tags.
  final VoidCallback? onEditTags;
  final Member? Function(String userId)? memberOf;
  final ThreadReads? reads;
  final void Function(String message)? onError;

  @override
  State<ForumBoard> createState() => _ForumBoardState();
}

class _ForumBoardState extends State<ForumBoard> with WidgetsBindingObserver {
  ForumPostList? _list;
  StreamSubscription<List<ForumPost>>? _sub;
  List<ForumPost> _posts = const [];
  bool _loading = true;
  bool _end = false;
  Object? _error;
  final Set<String> _filter = {};
  ForumSort _sort = ForumSort.activity;
  final _scroll = ScrollController();
  Timer? _seenTimer;
  bool _seenWaiting = false;

  /// The newest post or reply marked read, so it's sent once.
  int _seenUpTo = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _open();
  }

  @override
  void didUpdateWidget(ForumBoard old) {
    super.didUpdateWidget(old);
    if (old.roomId != widget.roomId) {
      _filter.clear();
      _open();
    }
    // A tag taken away filters nothing.
    _filter.removeWhere((id) => !widget.tags.any((t) => t.id == id));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _seenTimer?.cancel();
    _close();
    _scroll.dispose();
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
      _posts = const [];
      _loading = true;
      _end = false;
      _error = null;
    });
    try {
      final list = await widget.posts();
      if (!mounted || widget.roomId != roomId) {
        list.dispose();
        return;
      }
      _list = list;
      _sub = list.watch().listen((posts) {
        if (!mounted) return;
        setState(() => _posts = posts);
        _seen();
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
      if (mounted) {
        setState(() => _loading = false);
        WidgetsBinding.instance.addPostFrameCallback((_) => _fill());
      }
    }
  }

  /// Loads further back while what's loaded doesn't reach past the bottom:
  /// with too few posts to scroll there'd be no scrolling to ask for more,
  /// and the spinner under them would turn for good.
  static bool get _inSight => switch (WidgetsBinding.instance.lifecycleState) {
    null || AppLifecycleState.resumed => true,
    _ => false,
  };

  /// Marks the forum read a moment after its posts change, or once the
  /// app's back in sight.
  void _seen() {
    if (widget.onSeen == null) return;
    var newest = 0;
    for (final p in _posts) {
      final at = (p.latest ?? p.root).timestampMs.toInt();
      if (at > newest) newest = at;
    }
    if (newest <= _seenUpTo) return;
    _seenTimer?.cancel();
    if (!_inSight) {
      _seenWaiting = true;
      return;
    }
    _seenWaiting = false;
    _seenTimer = Timer(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      if (!_inSight) {
        _seenWaiting = true;
        return;
      }
      _seenUpTo = newest;
      widget.onSeen?.call();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _seenWaiting) _seen();
  }

  void _fill() {
    if (!mounted || _loading || _end || _error != null) return;
    if (!_scroll.hasClients || _scroll.position.extentAfter < 300) _more();
  }

  List<ForumPost> get _shown {
    final shown = [
      for (final p in _posts)
        if (_filter.isEmpty || p.tags.any(_filter.contains)) p,
    ];
    if (_sort == ForumSort.created) {
      shown.sort((a, b) => b.root.timestampMs.compareTo(a.root.timestampMs));
    }
    return shown;
  }

  Future<void> _newPost() async {
    final posted = await showNewPostDialog(
      context,
      forumName: widget.roomName,
      tags: widget.tags,
      pickImage: widget.pickImage,
      picture: widget.gallery,
      post: (title, text, tags, picture) => switch (picture) {
        (final data, final name) => widget.backend.postPicture(widget.roomId, title, text, tags, data, name),
        null => widget.backend.post(widget.roomId, title, text, tags),
      },
    );
    if (posted != null && mounted) widget.onOpen(posted.$1, posted.$2);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shown = _shown;
    final Widget body;
    if (_error != null && _posts.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(context.l.couldntLoadThePosts(errorText(_error!)), style: TextStyle(color: c.textMuted)),
        ),
      );
    } else if (_posts.isEmpty && _loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (shown.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.forum_outlined, size: 48, color: c.textFaint),
              const SizedBox(height: 12),
              Text(
                _posts.isEmpty ? context.l.noPostsYet : context.l.noPostsWithTheseTags,
                style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 16),
              ),
              if (_posts.isEmpty && widget.canPost) ...[
                const SizedBox(height: 4),
                Text(
                  context.l.startTheFirstWithNewPost,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.textMuted),
                ),
              ],
            ],
          ),
        ),
      );
    } else if (widget.gallery) {
      body = NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (!_loading && !_end && n.metrics.extentAfter < 300) _more();
          return false;
        },
        child: GridView.builder(
          key: const ValueKey('forum-gallery'),
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 240,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.8,
          ),
          itemCount: shown.length,
          itemBuilder: (context, i) {
            final post = shown[i];
            return ForumGalleryTile(
              key: ValueKey(post.root.eventId),
              post: post,
              onTap: () => widget.onOpen(post.root.eventId, post.title),
            );
          },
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
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            itemCount: shown.length + (_end ? 0 : 1),
            itemBuilder: (context, i) {
              if (i == shown.length) {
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
              final post = shown[i];
              return ForumPostCard(
                key: ValueKey(post.root.eventId),
                post: post,
                tags: widget.tags,
                news: widget.reads?.of(post.root.eventId, post.latest),
                memberOf: widget.memberOf,
                onTap: () => widget.onOpen(post.root.eventId, post.title),
              );
            },
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              if (widget.canPost)
                FilledButton.icon(
                  key: const ValueKey('forum-new-post'),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                  onPressed: _newPost,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(context.l.newPost),
                ),
              const Spacer(),
              PopupMenuButton<ForumSort>(
                key: const ValueKey('forum-sort'),
                tooltip: context.l.sortPosts,
                initialValue: _sort,
                onSelected: (s) => setState(() => _sort = s),
                itemBuilder: (context) => [
                  PopupMenuItem(value: ForumSort.activity, child: Text(context.l.latestActivity)),
                  PopupMenuItem(value: ForumSort.created, child: Text(context.l.newestPosts)),
                ],
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.sort_rounded, size: 18, color: c.textMuted),
                      const SizedBox(width: 6),
                      Text(
                        _sort == ForumSort.activity ? context.l.latestActivity : context.l.newestPosts,
                        style: TextStyle(color: c.textMuted, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
              if (widget.onSetGallery case final set?)
                IconButton(
                  key: const ValueKey('forum-layout'),
                  tooltip: widget.gallery ? context.l.showAsAList : context.l.showAsAGallery,
                  onPressed: () => set(!widget.gallery),
                  icon: Icon(widget.gallery ? Icons.view_agenda_outlined : Icons.grid_view_rounded, color: c.textMuted),
                ),
              if (widget.onEditTags != null)
                IconButton(
                  key: const ValueKey('forum-edit-tags'),
                  tooltip: context.l.editTags,
                  onPressed: widget.onEditTags,
                  icon: Icon(Icons.sell_outlined, color: c.textMuted),
                ),
            ],
          ),
        ),
        if (widget.tags.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final tag in widget.tags)
                  FilterChip(
                    key: ValueKey('forum-filter-${tag.id}'),
                    label: Text(tagLabel(tag)),
                    selected: _filter.contains(tag.id),
                    onSelected: (on) => setState(() => on ? _filter.add(tag.id) : _filter.remove(tag.id)),
                  ),
              ],
            ),
          ),
        Expanded(child: body),
      ],
    );
  }
}

/// A tag as it's shown: its emoji, then its name.
String tagLabel(ForumTag tag) => [?tag.emoji, tag.name].join(' ');

/// One post on a forum's board.
class ForumPostCard extends StatelessWidget {
  const ForumPostCard({
    super.key,
    required this.post,
    required this.tags,
    required this.onTap,
    this.news,
    this.memberOf,
  });

  final ForumPost post;
  final List<ForumTag> tags;
  final ThreadNews? news;
  final VoidCallback onTap;
  final Member? Function(String userId)? memberOf;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final root = post.root;
    final unread = news?.unread ?? false;
    final mentions = news?.mentions ?? 0;
    final member = memberOf?.call(root.sender);
    final name = displayName(root.sender, member?.name ?? root.senderName);
    final shownTags = [for (final id in post.tags) ?tags.where((t) => t.id == id).firstOrNull];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Material(
        color: c.panel,
        shape: context.shapes.surface(8),
        child: InkWell(
          onTap: onTap,
          customBorder: context.shapes.surface(8),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (shownTags.isNotEmpty) ...[
                  Wrap(spacing: 6, runSpacing: 4, children: [for (final tag in shownTags) _TagPill(tag: tag)]),
                  const SizedBox(height: 8),
                ],
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        post.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: c.text,
                          fontWeight: unread ? FontWeight.w800 : FontWeight.w700,
                          fontSize: 16,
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
                if (post.excerpt.isNotEmpty || post.picture != null) ...[
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          post.excerpt,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.textMuted),
                        ),
                      ),
                      if (post.picture case final picture?) ...[
                        const SizedBox(width: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: SizedBox.square(dimension: 72, child: PostPicture(source: picture)),
                        ),
                      ],
                    ],
                  ),
                ],
                const SizedBox(height: 10),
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
                    const SizedBox(width: 12),
                    Icon(Icons.chat_bubble_outline_rounded, size: 14, color: c.textFaint),
                    const SizedBox(width: 4),
                    Text('${post.replies}', style: TextStyle(color: c.textFaint, fontSize: 12)),
                    const SizedBox(width: 12),
                    Text(
                      ago(context, (post.latest ?? root).timestampMs),
                      style: TextStyle(color: c.textFaint, fontSize: 12),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A post's picture, from its serialized media source.
class PostPicture extends StatelessWidget {
  const PostPicture({super.key, required this.source});

  final String source;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final placeholder = ColoredBox(color: c.elevated);
    final loading = MediaScope.maybeOf(context)?.attachment(source, 512);
    if (loading == null) return placeholder;
    return FutureBuilder<ImageProvider?>(
      future: loading,
      builder: (context, snap) => switch (snap.data) {
        final image? => Image(image: image, fit: BoxFit.cover, gaplessPlayback: true),
        _ => placeholder,
      },
    );
  }
}

/// A post in a gallery forum: its picture, its title under it.
class ForumGalleryTile extends StatelessWidget {
  const ForumGalleryTile({super.key, required this.post, required this.onTap});

  final ForumPost post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.panel,
      shape: context.shapes.surface(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: switch (post.picture) {
                final picture? => PostPicture(source: picture),
                null => ColoredBox(
                  color: c.elevated,
                  child: Center(child: Icon(Icons.image_not_supported_outlined, color: c.textFaint)),
                ),
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
              child: Text(
                post.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.text, fontWeight: FontWeight.w700),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
              child: Row(
                children: [
                  Icon(Icons.chat_bubble_outline_rounded, size: 13, color: c.textFaint),
                  const SizedBox(width: 4),
                  Text('${post.replies}', style: TextStyle(color: c.textFaint, fontSize: 12)),
                  const Spacer(),
                  Text(
                    ago(context, (post.latest ?? post.root).timestampMs),
                    style: TextStyle(color: c.textFaint, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({required this.tag});

  final ForumTag tag;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: c.elevated, borderRadius: BorderRadius.circular(10)),
      child: Text(
        tagLabel(tag),
        style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// What a new post is sent with: its title, message, tags and picture.
typedef SendPost = Future<String> Function(String title, String text, List<String> tags, (Uint8List, String)? picture);

/// Asks for a new post: its title, message, tags and a picture, then
/// [post]s it. Returns its ID and title once posted. In a gallery
/// ([picture]) the picture's asked for first.
Future<(String, String)?> showNewPostDialog(
  BuildContext context, {
  required String forumName,
  required List<ForumTag> tags,
  required SendPost post,
  PickImage pickImage = pickPicture,
  bool picture = false,
}) => showDialog<(String, String)>(
  context: context,
  builder: (_) =>
      _NewPostDialog(forumName: forumName, tags: tags, post: post, pickImage: pickImage, pictureFirst: picture),
);

/// Most tags on a post, as Discord's; the core holds to it too.
const maxPostTags = 5;

class _NewPostDialog extends StatefulWidget {
  const _NewPostDialog({
    required this.forumName,
    required this.tags,
    required this.post,
    required this.pickImage,
    required this.pictureFirst,
  });

  final String forumName;
  final List<ForumTag> tags;
  final SendPost post;
  final PickImage pickImage;
  final bool pictureFirst;

  @override
  State<_NewPostDialog> createState() => _NewPostDialogState();
}

class _NewPostDialogState extends State<_NewPostDialog> {
  final _title = TextEditingController();
  final _text = TextEditingController();
  final List<String> _tags = [];
  bool _working = false;
  String? _error;
  (Uint8List, String)? _picture;

  Future<void> _choose() async {
    final picked = await widget.pickImage();
    if (picked == null || !mounted) return;
    final fitted = await fitPicture(context, picked, PictureFrame.message);
    if (fitted != null && mounted) setState(() => _picture = fitted);
  }

  Widget _pictureRow() {
    final picture = _picture;
    if (picture == null) {
      return Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          key: const ValueKey('forum-post-picture'),
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: _working ? null : _choose,
          icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
          label: Text(context.l.addAPicture),
        ),
      );
    }
    return Stack(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: Image.memory(picture.$1, fit: BoxFit.contain),
          ),
        ),
        Positioned(
          top: 6,
          right: 6,
          child: IconButton.filledTonal(
            key: const ValueKey('forum-post-picture-remove'),
            tooltip: context.l.removeThePicture,
            onPressed: _working ? null : () => setState(() => _picture = null),
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    final title = _title.text.trim();
    if (title.isEmpty || _working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final id = await widget.post(title, _text.text, _tags, _picture);
      if (mounted) Navigator.pop(context, (id, title));
    } catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      title: Text(context.l.newPostIn(widget.forumName)),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.pictureFirst) ...[_pictureRow(), const SizedBox(height: 12)],
              TextField(
                key: const ValueKey('forum-post-title'),
                controller: _title,
                autofocus: true,
                enabled: !_working,
                maxLength: 100,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: context.l.postTitle),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('forum-post-text'),
                controller: _text,
                enabled: !_working,
                minLines: 4,
                maxLines: 12,
                keyboardType: TextInputType.multiline,
                decoration: InputDecoration(labelText: context.l.postMessage, alignLabelWithHint: true),
              ),
              if (!widget.pictureFirst) ...[const SizedBox(height: 12), _pictureRow()],
              if (widget.tags.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  context.l.tags,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final tag in widget.tags)
                      FilterChip(
                        key: ValueKey('forum-post-tag-${tag.id}'),
                        label: Text(tagLabel(tag)),
                        selected: _tags.contains(tag.id),
                        onSelected: _working || (!_tags.contains(tag.id) && _tags.length >= maxPostTags)
                            ? null
                            : (on) => setState(() => on ? _tags.add(tag.id) : _tags.remove(tag.id)),
                      ),
                  ],
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _working ? null : () => Navigator.pop(context), child: Text(context.l.cancel)),
        FilledButton(
          key: const ValueKey('forum-post-send'),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: _title.text.trim().isEmpty || _working ? null : _post,
          child: Text(context.l.post),
        ),
      ],
    );
  }
}

/// Changes a forum's tags: names, emoji, adding and taking away. Tags keep
/// their IDs when renamed, so posts keep them.
Future<void> showForumTagsDialog(
  BuildContext context, {
  required List<ForumTag> tags,
  required Future<void> Function(List<ForumTag> tags) save,
}) => showDialog<void>(
  context: context,
  builder: (_) => _ForumTagsDialog(tags: tags, save: save),
);

/// Most tags a forum has, as Discord's; the core holds to it too.
const maxForumTags = 20;

class _ForumTagsDialog extends StatefulWidget {
  const _ForumTagsDialog({required this.tags, required this.save});

  final List<ForumTag> tags;
  final Future<void> Function(List<ForumTag> tags) save;

  @override
  State<_ForumTagsDialog> createState() => _ForumTagsDialogState();
}

class _ForumTagsDialogState extends State<_ForumTagsDialog> {
  late final List<(String id, TextEditingController emoji, TextEditingController name)> _rows = [
    for (final t in widget.tags)
      (t.id, TextEditingController(text: t.emoji ?? ''), TextEditingController(text: t.name)),
  ];
  bool _working = false;
  String? _error;

  @override
  void dispose() {
    for (final (_, emoji, name) in _rows) {
      emoji.dispose();
      name.dispose();
    }
    super.dispose();
  }

  void _add() => setState(() => _rows.add(('', TextEditingController(), TextEditingController())));

  Future<void> _save() async {
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await widget.save([
        for (final (id, emoji, name) in _rows)
          if (name.text.trim().isNotEmpty)
            ForumTag(id: id, name: name.text.trim(), emoji: emoji.text.trim().isEmpty ? null : emoji.text.trim()),
      ]);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      title: Text(context.l.forumTags),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.l.forumTagsExplained, style: TextStyle(color: c.textMuted)),
              const SizedBox(height: 12),
              for (final (i, (_, emoji, name)) in _rows.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 56,
                        child: TextField(
                          key: ValueKey('forum-tag-emoji-$i'),
                          controller: emoji,
                          enabled: !_working,
                          textAlign: TextAlign.center,
                          decoration: const InputDecoration(hintText: '🏷️'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          key: ValueKey('forum-tag-name-$i'),
                          controller: name,
                          enabled: !_working,
                          maxLength: 20,
                          decoration: InputDecoration(hintText: context.l.tagName, counterText: ''),
                        ),
                      ),
                      IconButton(
                        tooltip: context.l.remove2,
                        onPressed: _working ? null : () => setState(() => _rows.removeAt(i)),
                        icon: Icon(Icons.close_rounded, color: c.textMuted),
                      ),
                    ],
                  ),
                ),
              if (_rows.length < maxForumTags)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    key: const ValueKey('forum-tag-add'),
                    onPressed: _working ? null : _add,
                    icon: const Icon(Icons.add_rounded),
                    label: Text(context.l.addTag),
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _working ? null : () => Navigator.pop(context), child: Text(context.l.cancel)),
        FilledButton(
          key: const ValueKey('forum-tags-save'),
          style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: _working ? null : _save,
          child: Text(context.l.save),
        ),
      ],
    );
  }
}
