/// Going through a channel's pictures and videos full screen: swiped, or
/// with the arrow keys, from one to the next, "3 of 30", a strip of little
/// previews to jump by, and saving or opening the one shown.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../media.dart';
import '../theme.dart';

import 'package:share_plus/share_plus.dart';

import '../copy_picture.dart';
import '../share_origin.dart';
import '../picture_edit/edit.dart';
import '../picture_edit/editor.dart';
import 'message_tile.dart' show formatStamp, touchPlatform;
import '../rust/api/timeline_types.dart';
import 'attachments.dart';
import 'timeline_controller.dart' show continuesGroup;
import '../data_saver.dart';
import 'emotes.dart';
import '../widgets/zoomable_image.dart';

/// A picture or video to show in the viewer.
@immutable
class GalleryItem {
  const GalleryItem({
    required this.sourceJson,
    required this.filename,
    this.eventId,
    this.thumbnailJson,
    this.video = false,
    this.width,
    this.height,
    this.durationMs,
    this.size,
    this.sender,
    this.sentAt,
    this.alt,
  });

  final String sourceJson;
  final String filename;

  /// The message it came in, if it's arrived.
  final String? eventId;
  final String? thumbnailJson;
  final bool video;
  final int? width;
  final int? height;
  final int? durationMs;
  final int? size;

  /// Who sent it and when, shown with it in the viewer.
  final String? sender;
  final BigInt? sentAt;

  /// Its description, for those who can't see it.
  final String? alt;

  /// The picture or video [event] carries, once it's sent: null for any
  /// other message, one only to be opened once, and one that's gone.
  static GalleryItem? of(EventEntry event) {
    if (event.viewOnce || event.sendState is! SendState_Sent) return null;
    final content = event.content;
    if (content is! EntryContent_Media) return null;
    final source = content.sourceJson;
    if (source == null || (content.kind != MediaKind.image && content.kind != MediaKind.video)) return null;
    return GalleryItem(
      sourceJson: source,
      filename: content.filename,
      eventId: switch (event.id) {
        ItemId_Event(:final field0) => field0,
        ItemId_Transaction() => null,
      },
      thumbnailJson: content.thumbnailJson,
      video: content.kind == MediaKind.video,
      width: content.width,
      height: content.height,
      durationMs: content.durationMs?.toInt(),
      size: content.size?.toInt(),
      sender: event.senderName ?? event.sender,
      sentAt: event.timestampMs,
    );
  }

  /// A gallery's picture or video [part], from message [eventId]; null
  /// for its other files.
  static GalleryItem? ofPart(GalleryPart part, String? eventId, {String? sender, BigInt? sentAt}) {
    final source = part.sourceJson;
    if (source == null || (part.kind != MediaKind.image && part.kind != MediaKind.video)) return null;
    return GalleryItem(
      sourceJson: source,
      filename: part.filename,
      eventId: eventId,
      thumbnailJson: part.thumbnailJson,
      video: part.kind == MediaKind.video,
      width: part.width,
      height: part.height,
      durationMs: part.durationMs?.toInt(),
      size: part.size?.toInt(),
      sender: sender,
      sentAt: sentAt,
      alt: part.alt,
    );
  }

  /// Every picture and video [event] carries: [of]'s one, or a gallery's.
  static List<GalleryItem> allOf(EventEntry event) {
    if (event.content case EntryContent_Gallery(:final items)) {
      if (event.viewOnce || event.sendState is! SendState_Sent) return const [];
      final id = switch (event.id) {
        ItemId_Event(:final field0) => field0,
        ItemId_Transaction() => null,
      };
      final sender = event.senderName ?? event.sender;
      return [for (final part in items) ?ofPart(part, id, sender: sender, sentAt: event.timestampMs)];
    }
    return [?of(event)];
  }

  @override
  bool operator ==(Object other) => other is GalleryItem && other.sourceJson == sourceJson;

  @override
  int get hashCode => sourceJson.hashCode;
}

/// The pictures and videos loaded in the channel shown, oldest first: what
/// the viewer goes on through past the one opened.
class ChannelMediaScope extends InheritedWidget {
  const ChannelMediaScope({super.key, required this.items, this.actions, required super.child});

  final List<GalleryItem> items;

  /// What the viewer can do in the channel: go to a picture's message,
  /// send a remix of it.
  final GalleryActions? actions;

  static List<GalleryItem>? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ChannelMediaScope>()?.items;

  static GalleryActions? actionsOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ChannelMediaScope>()?.actions;

  @override
  bool updateShouldNotify(ChannelMediaScope oldWidget) => false;
}

/// What the viewer does in the channel it was opened from.
@immutable
class GalleryActions {
  const GalleryActions({this.showMessage, this.remix});

  /// Scrolls the channel to message [eventId] (the viewer's closed first).
  final void Function(String eventId)? showMessage;

  /// [edited], someone's picture [of] as changed in the editor, put in the
  /// composer as a reply to its message (the viewer's closed first).
  final void Function(GalleryItem of, EditedPicture edited)? remix;
}

/// The channel's media in [entries], oldest first.
List<GalleryItem> channelMedia(Iterable<TimelineEntry> entries) => [
  for (final entry in entries)
    if (entry case TimelineEntry_Event(:final field0)) ...GalleryItem.allOf(field0),
];

/// Opens the viewer on [item], going through the channel's media around it
/// where there is some, or [around] if given.
Future<void> openInGallery(BuildContext context, GalleryItem item, {List<GalleryItem>? around}) {
  final items = around ?? ChannelMediaScope.maybeOf(context) ?? const [];
  final actions = ChannelMediaScope.actionsOf(context);
  final at = items.indexOf(item);
  return at < 0
      ? showMediaGallery(context, [item], 0, actions: actions)
      : showMediaGallery(context, items, at, actions: actions);
}

/// [items] full screen from [start], over a dark backdrop.
Future<void> showMediaGallery(BuildContext context, List<GalleryItem> items, int start, {GalleryActions? actions}) {
  // Dialogs sit above the screen's picture cache in the navigator: it's
  // brought along.
  final media = MediaScope.maybeOf(context);
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (_) {
      final gallery = MediaGallery(items: items, start: start, actions: actions);
      return media == null ? gallery : MediaScope(cache: media, child: gallery);
    },
  );
}

class MediaGallery extends StatefulWidget {
  const MediaGallery({super.key, required this.items, required this.start, this.actions});

  final List<GalleryItem> items;
  final int start;
  final GalleryActions? actions;

  @override
  State<MediaGallery> createState() => _MediaGalleryState();
}

class _MediaGalleryState extends State<MediaGallery> {
  late final _pages = PageController(initialPage: widget.start);
  final _strip = ScrollController();
  late int _at = widget.start;

  /// Slides under way that a key or the strip started.
  int _moving = 0;

  /// The one shown is zoomed in, so a drag moves it, not to the next.
  bool _zoomed = false;

  /// The name, buttons and strip are shown; a tap on the picture hides them.
  bool _chrome = true;

  /// Each picture's zoom, for the keys to change, and how far it's turned.
  final _zooms = <int, TransformationController>{};
  final _turns = <int, int>{};

  /// The pages' size, that the keys zoom about the middle of.
  Size _viewport = Size.zero;

  /// Opening the picture shown in the editor for a remix.
  bool _remixing = false;

  /// The viewer's own, that its notices show in.
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  final _scaffold = GlobalKey();

  /// Under the viewer's messenger: where saving tells of where it went.
  BuildContext get _inside => _scaffold.currentContext ?? context;

  void _tell(String text) => _messenger.currentState?.showSnackBar(SnackBar(content: Text(text)));

  TransformationController _zoomOf(int i) => _zooms[i] ??= TransformationController();

  static const _thumb = 56.0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _showInStrip(animate: false));
  }

  @override
  void dispose() {
    _pages.dispose();
    _strip.dispose();
    for (final zoom in _zooms.values) {
      zoom.dispose();
    }
    super.dispose();
  }

  void _go(int to) {
    if (to < 0 || to >= widget.items.length || to == _at) return;
    final from = _at;
    // Where it's going counts at once, so keys pressed while it slides go
    // on from there.
    setState(() {
      _at = to;
      _zoomed = false;
    });
    _zooms[from]?.value = Matrix4.identity();
    _showInStrip();
    // Next door slides; further jumps from the strip go straight there.
    if ((to - from).abs() == 1) {
      _moving++;
      unawaited(
        _pages
            .animateToPage(to, duration: const Duration(milliseconds: 220), curve: Curves.easeOut)
            .whenComplete(() => _moving--),
      );
    } else {
      _pages.jumpToPage(to);
    }
  }

  void _showInStrip({bool animate = true}) {
    if (!_strip.hasClients) return;
    final position = _strip.position;
    final target = (_at * (_thumb + 6) - (position.viewportDimension - _thumb) / 2).clamp(
      0.0,
      position.maxScrollExtent,
    );
    if (animate) {
      unawaited(_strip.animateTo(target, duration: const Duration(milliseconds: 200), curve: Curves.easeOut));
    } else {
      _strip.jumpTo(target);
    }
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _go(_at + 1);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _go(_at - 1);
      return KeyEventResult.handled;
    }
    if (widget.items[_at].video) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.equal || key == LogicalKeyboardKey.add || key == LogicalKeyboardKey.numpadAdd) {
      zoomAbout(_zoomOf(_at), 1.5, _viewport);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.minus || key == LogicalKeyboardKey.numpadSubtract) {
      zoomAbout(_zoomOf(_at), 1 / 1.5, _viewport);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.digit0 || key == LogicalKeyboardKey.numpad0) {
      _zoomOf(_at).value = Matrix4.identity();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyR) {
      _turn();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// The one shown turned a quarter clockwise, back to fitting.
  void _turn() {
    _zoomOf(_at).value = Matrix4.identity();
    setState(() => _turns[_at] = ((_turns[_at] ?? 0) + 1) % 4);
  }

  Future<Uint8List?> _bytes(GalleryItem item) async {
    final bytes = await MediaScope.maybeOf(context)?.attachmentBytes(item.sourceJson);
    if (bytes == null && mounted) _tell(context.l.couldntLoadTheImage);
    return bytes;
  }

  Future<void> _copy(GalleryItem item) async {
    final bytes = await _bytes(item);
    if (bytes == null || !mounted) return;
    final copied = await copyPicture(bytes);
    if (mounted) _tell(copied ? context.l.pictureCopied : context.l.couldntCopyPicture);
  }

  Future<void> _share(GalleryItem item) async {
    final media = MediaScope.maybeOf(context);
    if (media == null) return;
    final origin = shareOrigin(context);
    try {
      final file = await media.file(item.sourceJson, item.filename);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file)],
          fileNameOverrides: [safeFilename(item.filename)],
          sharePositionOrigin: origin,
        ),
      );
    } catch (e) {
      debugPrint('share picture: $e');
    }
  }

  /// Someone's picture opened in the editor; as changed, it goes to the
  /// composer as a reply to theirs.
  Future<void> _remix(GalleryItem item) async {
    final remix = widget.actions?.remix;
    if (remix == null || _remixing) return;
    setState(() => _remixing = true);
    try {
      final bytes = await _bytes(item);
      if (bytes == null || !mounted) return;
      final edited = await editPicture(
        context,
        bytes,
        item.filename,
        PictureFrame.message,
        tools: const {EditTool.tone, EditTool.draw, EditTool.hide},
      );
      if (edited == null || !mounted) return;
      Navigator.pop(context);
      remix(item, edited);
    } finally {
      if (mounted) setState(() => _remixing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    final item = items[_at];
    final many = items.length > 1;
    final touch = touchPlatform(context);
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final actions = widget.actions;
    final eventId = item.eventId;
    final showMessage = actions?.showMessage;
    final canRemix = actions?.remix != null && !item.video && eventId != null;
    final alt = item.alt?.trim();
    Widget button(IconData icon, String tooltip, VoidCallback? onPressed) => IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, color: onPressed == null ? Colors.white24 : Colors.white),
    );
    // Hidden by a tap on the picture, still there to come back.
    Widget chrome(Widget child) => IgnorePointer(
      ignoring: !_chrome,
      child: AnimatedOpacity(opacity: _chrome ? 1 : 0, duration: const Duration(milliseconds: 150), child: child),
    );
    final pages = PageView.builder(
      key: const ValueKey('gallery pages'),
      controller: _pages,
      itemCount: items.length,
      physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
      onPageChanged: (i) {
        // Passed on the way to where a key or the strip sent it.
        if (_moving > 0) return;
        setState(() {
          _at = i;
          _zoomed = false;
        });
        _showInStrip();
      },
      itemBuilder: (context, i) => _Page(
        item: items[i],
        zoom: _zoomOf(i),
        turns: _turns[i] ?? 0,
        onClose: () => Navigator.pop(context),
        onZoomed: (zoomed) {
          if (i == _at && zoomed != _zoomed) setState(() => _zoomed = zoomed);
        },
        onTap: () => setState(() => _chrome = !_chrome),
        // Swiped away with a finger; a mouse has the close button.
        onDismiss: touch ? () => Navigator.pop(context) : null,
      ),
    );
    // Its own messenger, so "Picture copied" and "Saved" show over the
    // viewer, not behind it.
    return ScaffoldMessenger(
      key: _messenger,
      child: Scaffold(
        key: _scaffold,
        backgroundColor: Colors.transparent,
        body: Focus(
          autofocus: true,
          onKeyEvent: _key,
          child: Stack(
            children: [
              Positioned.fill(child: GestureDetector(onTap: () => Navigator.pop(context))),
              Positioned.fill(
                top: 56,
                bottom: many ? _thumb + 24 : 16,
                child: LayoutBuilder(
                  builder: (context, box) {
                    // Where the keys zoom about: the middle of the page.
                    _viewport = box.biggest;
                    return pages;
                  },
                ),
              ),
              Positioned(
                top: 8,
                left: 16,
                right: 8,
                child: chrome(
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              item.filename,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
                            ),
                            if (item.sender case final sender?)
                              _SentBy(
                                sender: sender,
                                at: item.sentAt == null ? null : formatStamp(context, item.sentAt!),
                                onTap: showMessage == null || eventId == null
                                    ? null
                                    : () {
                                        Navigator.pop(context);
                                        showMessage(eventId);
                                      },
                              ),
                          ],
                        ),
                      ),
                      if (many)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            context.l.galleryPosition(_at + 1, items.length),
                            key: const ValueKey('gallery position'),
                            style: const TextStyle(color: Colors.white70, fontSize: 14),
                          ),
                        ),
                      if (canRemix)
                        IconButton(
                          key: const ValueKey('gallery remix'),
                          tooltip: context.l.remix,
                          onPressed: _remixing ? null : () => _remix(item),
                          icon: Icon(Icons.brush_rounded, color: _remixing ? Colors.white24 : Colors.white),
                        ),
                      if (touch && !item.video) button(Icons.share_rounded, context.l.share, () => _share(item)),
                      if (narrow)
                        PopupMenuButton<VoidCallback>(
                          key: const ValueKey('gallery more'),
                          tooltip: context.l.more,
                          icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
                          onSelected: (chosen) => chosen(),
                          itemBuilder: (context) => [
                            if (!item.video) ...[
                              PopupMenuItem(value: () => _copy(item), child: Text(context.l.copyPicture)),
                              PopupMenuItem(value: _turn, child: Text(context.l.rotate)),
                            ],
                            PopupMenuItem(
                              value: () => openAttachment(_inside, item.sourceJson, item.filename),
                              child: Text(context.l.open),
                            ),
                            PopupMenuItem(
                              value: () => saveAttachment(_inside, item.sourceJson, item.filename),
                              child: Text(context.l.download),
                            ),
                          ],
                        )
                      else ...[
                        if (!item.video) ...[
                          button(Icons.rotate_right_rounded, context.l.rotate, _turn),
                          button(Icons.copy_rounded, context.l.copyPicture, () => _copy(item)),
                        ],
                        button(
                          Icons.open_in_new_rounded,
                          context.l.open,
                          () => openAttachment(_inside, item.sourceJson, item.filename),
                        ),
                        button(
                          Icons.download_rounded,
                          context.l.download,
                          () => saveAttachment(_inside, item.sourceJson, item.filename),
                        ),
                      ],
                      button(Icons.close_rounded, context.l.close, () => Navigator.pop(context)),
                    ],
                  ),
                ),
              ),
              if (many && !touch) ...[
                Positioned(
                  left: 8,
                  top: 0,
                  bottom: _thumb + 24,
                  child: chrome(
                    Center(
                      child: button(
                        Icons.chevron_left_rounded,
                        context.l.previous,
                        _at > 0 ? () => _go(_at - 1) : null,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  right: 8,
                  top: 0,
                  bottom: _thumb + 24,
                  child: chrome(
                    Center(
                      child: button(
                        Icons.chevron_right_rounded,
                        context.l.next,
                        _at < items.length - 1 ? () => _go(_at + 1) : null,
                      ),
                    ),
                  ),
                ),
              ],
              if (alt != null && alt.isNotEmpty)
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: many ? _thumb + 28 : 20,
                  child: chrome(
                    Center(
                      child: Container(
                        key: const ValueKey('gallery alt'),
                        constraints: const BoxConstraints(maxWidth: 640),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(8)),
                        child: Text(
                          alt,
                          maxLines: 4,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white, fontSize: 14),
                        ),
                      ),
                    ),
                  ),
                ),
              if (many)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 12,
                  height: _thumb,
                  child: chrome(
                    Center(
                      child: ListView.separated(
                        key: const ValueKey('gallery strip'),
                        controller: _strip,
                        scrollDirection: Axis.horizontal,
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 6),
                        itemBuilder: (context, i) =>
                            _StripThumb(item: items[i], size: _thumb, current: i == _at, onTap: () => _go(i)),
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

/// One picture, zoomable, or one video, as big as fits.
class _Page extends StatefulWidget {
  const _Page({
    required this.item,
    required this.onClose,
    this.zoom,
    this.turns = 0,
    this.onZoomed,
    this.onTap,
    this.onDismiss,
  });

  final GalleryItem item;
  final TransformationController? zoom;

  /// Quarter turns clockwise, as the rotate button left it.
  final int turns;
  final VoidCallback onClose;
  final ValueChanged<bool>? onZoomed;
  final VoidCallback? onTap;
  final VoidCallback? onDismiss;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  Future<ImageProvider?>? _image;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.item.video || _image != null) return;
    _image = MediaScope.maybeOf(context)?.attachment(widget.item.sourceJson, null);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    // A tap beside what's shown closes, as on the backdrop; one on it doesn't.
    Widget around(Widget child) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onClose,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Center(
          child: GestureDetector(onTap: () {}, child: child),
        ),
      ),
    );
    if (item.video) {
      return around(
        FittedBox(
          child: VideoAttachment(
            filename: item.filename,
            sourceJson: item.sourceJson,
            thumbnailJson: item.thumbnailJson,
            width: item.width,
            height: item.height,
            duration: item.durationMs == null ? null : Duration(milliseconds: item.durationMs!),
            size: item.size,
          ),
        ),
      );
    }
    return FutureBuilder<ImageProvider?>(
      future: _image,
      builder: (context, snap) => switch (snap) {
        AsyncSnapshot(connectionState: ConnectionState.waiting) => const Center(child: CircularProgressIndicator()),
        AsyncSnapshot(data: final image?) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onClose,
          child: ZoomableImage(
            image: image,
            controller: widget.zoom,
            quarterTurns: widget.turns,
            semanticLabel: item.alt,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            onZoomed: widget.onZoomed,
            onTap: widget.onTap,
            onDismiss: widget.onDismiss,
          ),
        ),
        _ => Center(
          child: Text(context.l.couldntLoadTheImage, style: const TextStyle(color: Colors.white70)),
        ),
      },
    );
  }
}

/// Who sent the one shown and when; tapped, the channel goes to its message.
class _SentBy extends StatelessWidget {
  const _SentBy({required this.sender, this.at, this.onTap});

  final String sender;
  final String? at;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      at == null ? sender : '$sender · $at',
      key: const ValueKey('gallery sent by'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(color: Colors.white70, fontSize: 13),
    );
    if (onTap == null) return text;
    return Tooltip(
      message: context.l.goToMessage,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(onTap: onTap, child: text),
      ),
    );
  }
}

/// A little preview in the viewer's strip; the one shown is outlined.
class _StripThumb extends StatefulWidget {
  const _StripThumb({required this.item, required this.size, required this.current, required this.onTap});

  final GalleryItem item;
  final double size;
  final bool current;
  final VoidCallback onTap;

  @override
  State<_StripThumb> createState() => _StripThumbState();
}

class _StripThumbState extends State<_StripThumb> {
  Future<ImageProvider?>? _image;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_image != null) return;
    _image = mediaThumbnail(context, widget.item, widget.size);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: widget.current ? 1 : 0.55,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: widget.current ? Colors.white : Colors.transparent, width: 2),
            ),
            clipBehavior: Clip.antiAlias,
            child: MediaThumb(image: _image, video: widget.item.video),
          ),
        ),
      ),
    );
  }
}

/// [item]'s picture at about [side] pixels across: a video's poster, a
/// picture's thumbnail (or the picture, decoded small).
Future<ImageProvider?>? mediaThumbnail(BuildContext context, GalleryItem item, double side) {
  final media = MediaScope.maybeOf(context);
  if (media == null) return null;
  final decodeTo = ((side * MediaQuery.devicePixelRatioOf(context) / 200).ceil() * 200).clamp(200, 1600);
  final poster = item.thumbnailJson;
  if (item.video) return poster == null ? null : media.attachment(poster, null, decodeTo: decodeTo);
  // Data saver: the homeserver's small one, else (encrypted, with no
  // thumbnail of its own) nothing until it's opened.
  Future<ImageProvider?>? picture() => !DataSaverScope.saving(context)
      ? media.attachment(item.sourceJson, 800, decodeTo: decodeTo)
      : plainMxc(item.sourceJson) == null
      ? null
      : media.attachment(item.sourceJson, 320, decodeTo: decodeTo);
  return switch (poster) {
    final thumbnail? =>
      media.attachment(thumbnail, null, decodeTo: decodeTo).then((t) => t ?? picture() ?? Future.value()),
    null => picture(),
  };
}

/// A picture filling its box, or a placeholder until it comes; a video's
/// has a play mark over it.
class MediaThumb extends StatelessWidget {
  const MediaThumb({super.key, required this.image, required this.video});

  final Future<ImageProvider?>? image;
  final bool video;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        FutureBuilder<ImageProvider?>(
          future: image,
          builder: (context, snap) => snap.data == null
              ? ColoredBox(
                  color: Colors.white10,
                  child: Icon(video ? Icons.movie_outlined : Icons.image_outlined, color: Colors.white38),
                )
              : Image(image: snap.data!, fit: BoxFit.cover, gaplessPlayback: true),
        ),
        if (video)
          const Center(
            child: DecoratedBox(
              decoration: BoxDecoration(color: Colors.black45, shape: BoxShape.circle),
              child: Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.play_arrow_rounded, color: Colors.white, size: 22),
              ),
            ),
          ),
      ],
    );
  }
}

/// Pictures and videos sent one after another by the same person, with
/// nothing else to them (no caption, reactions, reply or thread): shown
/// together as one mosaic, in the first one's place. By where each run
/// starts in [entries], skipping [hidden].
Map<int, List<EventEntry>> mediaRuns(List<TimelineEntry> entries, Set<int> hidden) {
  bool plain(EventEntry e) {
    if (GalleryItem.of(e) == null) return false;
    final content = e.content as EntryContent_Media;
    return !content.animated &&
        (content.caption ?? '').trim().isEmpty &&
        e.reactions.isEmpty &&
        e.replyTo == null &&
        e.thread == null;
  }

  final runs = <int, List<EventEntry>>{};
  int? start;
  TimelineEntry? previous;
  for (var i = 0; i < entries.length; i++) {
    if (hidden.contains(i)) continue;
    final entry = entries[i];
    final media = entry is TimelineEntry_Event && plain(entry.field0);
    if (media && start != null && continuesGroup(previous, entry)) {
      runs.putIfAbsent(start, () => [(entries[start!] as TimelineEntry_Event).field0]).add(entry.field0);
    } else {
      start = media ? i : null;
    }
    previous = entry;
  }
  return runs;
}

/// Several pictures and videos as one block: two side by side, three as
/// one big and two small, then rows of two and three, the last showing how
/// many more there are. Each opens in the viewer, which goes through them
/// all.
class MediaMosaic extends StatelessWidget {
  const MediaMosaic({super.key, required this.items, this.onMenu});

  final List<GalleryItem> items;

  /// The menu of the one at an index: a long press (no place to open at)
  /// or a right-click.
  final void Function(int index, Offset? at)? onMenu;

  /// The most shown; the last of them says how many more.
  static const most = 8;
  static const _gap = 4.0;
  static const _width = 420.0;

  /// How many go in each row, for [shown] of them (not three, which is
  /// laid out on its own).
  static List<int> rows(int shown) => [
    if (shown % 3 == 1) ...[2, 2] else if (shown % 3 == 2) 2,
    for (var i = 0; i < (shown - (shown % 3 == 1 ? 4 : shown % 3)) ~/ 3; i++) 3,
  ];

  @override
  Widget build(BuildContext context) {
    final shown = items.length.clamp(0, most);
    final more = items.length - shown;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.clamp(0.0, _width);
          Widget cell(int i, double w, double h) => SizedBox(
            width: w,
            height: h,
            child: _MosaicCell(
              key: ValueKey('mosaic ${items[i].sourceJson}'),
              item: items[i],
              more: i == shown - 1 ? more : 0,
              onOpen: () => openInGallery(context, items[i], around: ChannelMediaScope.maybeOf(context) ?? items),
              onMenu: switch (onMenu) {
                null => null,
                final menu => (at) => menu(i, at),
              },
            ),
          );
          final Widget grid;
          if (shown == 3) {
            final h = width * 2 / 3;
            final small = (h - _gap) / 2;
            grid = Row(
              children: [
                cell(0, width - small - _gap, h),
                const SizedBox(width: _gap),
                Column(
                  children: [
                    cell(1, small, small),
                    const SizedBox(height: _gap),
                    cell(2, small, small),
                  ],
                ),
              ],
            );
          } else {
            var at = 0;
            final lines = <Widget>[];
            for (final n in rows(shown)) {
              final w = (width - _gap * (n - 1)) / n;
              final h = n == 2 ? w * 0.75 : w;
              if (lines.isNotEmpty) lines.add(const SizedBox(height: _gap));
              lines.add(
                Row(
                  children: [
                    for (var k = 0; k < n; k++) ...[if (k > 0) const SizedBox(width: _gap), cell(at + k, w, h)],
                  ],
                ),
              );
              at += n;
            }
            grid = Column(crossAxisAlignment: CrossAxisAlignment.start, children: lines);
          }
          return ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(width: width, child: grid),
          );
        },
      ),
    );
  }
}

class _MosaicCell extends StatefulWidget {
  const _MosaicCell({super.key, required this.item, required this.more, required this.onOpen, this.onMenu});

  final GalleryItem item;
  final int more;
  final VoidCallback onOpen;
  final void Function(Offset? at)? onMenu;

  @override
  State<_MosaicCell> createState() => _MosaicCellState();
}

class _MosaicCellState extends State<_MosaicCell> {
  Future<ImageProvider?>? _image;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _image ??= mediaThumbnail(context, widget.item, 320);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.item.video ? context.l.videoNamed(widget.item.filename) : context.l.picture2(widget.item.filename),
      child: GestureDetector(
        onTap: widget.onOpen,
        // Its own message's menu, not the first's.
        onLongPress: widget.onMenu != null && touchPlatform(context) ? () => widget.onMenu!(null) : null,
        onSecondaryTapUp: widget.onMenu != null && !touchPlatform(context)
            ? (d) => widget.onMenu!(d.globalPosition)
            : null,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Stack(
            fit: StackFit.expand,
            children: [
              MediaThumb(image: _image, video: widget.item.video && widget.more == 0),
              if (widget.more > 0)
                ColoredBox(
                  color: Colors.black54,
                  child: Center(
                    child: Text(
                      '+${widget.more}',
                      style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700),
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

/// What [ChannelMediaPage] needs of a channel's timeline: what's loaded,
/// and loading older.
abstract interface class ChannelHistory implements Listenable {
  List<TimelineEntry> get entries;
  bool get reachedStart;
  Future<void> loadOlder();
}

/// Every picture and video in a channel, newest first, as a grid: loading
/// older messages as it's scrolled down, till the channel's start. Each
/// opens in the viewer, which goes through them all.
class ChannelMediaPage extends StatefulWidget {
  const ChannelMediaPage({super.key, required this.name, required this.history});

  final String name;
  final ChannelHistory history;

  /// Opens it over [context]'s screen, with its picture cache.
  static Future<void> open(BuildContext context, {required String name, required ChannelHistory history}) =>
      Navigator.of(context).push(mediaRoute(context, (_) => ChannelMediaPage(name: name, history: history)));

  @override
  State<ChannelMediaPage> createState() => _ChannelMediaPageState();
}

class _ChannelMediaPageState extends State<ChannelMediaPage> {
  final _scroll = ScrollController();
  bool _loading = false;
  bool _failed = false;

  /// Pages of older messages loaded with nothing to show in a row: a long
  /// stretch of talk is gone through a little at a time, not all at once.
  int _empty = 0;
  static const _emptyMost = 5;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_nearEnd);
    WidgetsBinding.instance.addPostFrameCallback((_) => _fill());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _nearEnd() {
    if (_scroll.position.extentAfter < 400) {
      _empty = 0;
      unawaited(_fill());
    }
  }

  /// Loads older messages till the grid fills the screen or the channel's
  /// start is reached.
  Future<void> _fill() async {
    final history = widget.history;
    while (mounted && !_loading && !history.reachedStart && _empty < _emptyMost) {
      final before = channelMedia(history.entries).length;
      setState(() {
        _loading = true;
        _failed = false;
      });
      try {
        await history.loadOlder();
      } catch (_) {
        if (mounted) setState(() => _failed = true);
        return;
      } finally {
        if (mounted) setState(() => _loading = false);
      }
      if (!mounted) return;
      _empty = channelMedia(history.entries).length > before ? 0 : _empty + 1;
      // Wait for the grid to lay out what came before asking whether it's full.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !_scroll.hasClients) return;
      if (_scroll.position.extentAfter >= 400) return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(backgroundColor: c.chat, title: Text(context.l.mediaInChannel(widget.name))),
      body: ListenableBuilder(
        listenable: widget.history,
        builder: (context, _) {
          final items = channelMedia(widget.history.entries).reversed.toList();
          final done = widget.history.reachedStart || _empty >= _emptyMost;
          return CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.all(8),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 160,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, i) => ClipRRect(
                    key: ValueKey('media ${items[i].sourceJson}'),
                    borderRadius: BorderRadius.circular(4),
                    child: _MosaicCell(item: items[i], more: 0, onOpen: () => showMediaGallery(context, items, i)),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Center(
                    child: _loading
                        ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : _failed
                        ? TextButton(onPressed: _fill, child: Text(context.l.retry))
                        : widget.history.reachedStart
                        ? Text(
                            items.isEmpty ? context.l.noPicturesOrVideosHereYet : context.l.thatsEverything,
                            style: TextStyle(color: c.textMuted),
                          )
                        : done
                        ? TextButton(
                            onPressed: () {
                              _empty = 0;
                              _fill();
                            },
                            child: Text(context.l.lookFurtherBack),
                          )
                        : const SizedBox.shrink(),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
