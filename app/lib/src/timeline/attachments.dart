import 'dart:async';

import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../proxy.dart' show proxyPlayer;
import '../downloads.dart';
import '../media.dart';
import '../rust/api/timeline_types.dart';
import '../theme.dart';
import '../widgets/pressable.dart';
import 'now_playing.dart';
import 'uploads.dart';
import '../share_origin.dart';
import 'voice_record.dart' show Waveform;
import '../errors.dart';
import '../voice.dart' show VoiceScope;
import '../l10n.dart';
import 'transcripts.dart';
import '../widgets/hover_tip.dart';

/// "0:07", "4:32", "1:02:09".
String formatDuration(Duration d) {
  final s = d.inSeconds;
  String two(int n) => n.toString().padLeft(2, '0');
  if (s >= 3600) return '${s ~/ 3600}:${two(s ~/ 60 % 60)}:${two(s % 60)}';
  return '${s ~/ 60}:${two(s % 60)}';
}

/// [width]×[height] scaled down to fit in [max], or [fallback] when the
/// sender didn't say how big it is.
Size fitSize(int? width, int? height, Size max, {Size fallback = const Size(400, 225)}) {
  final w = width?.toDouble();
  final h = height?.toDouble();
  if (w == null || h == null || w <= 0 || h <= 0) return fallback;
  final scale = [1.0, max.width / w, max.height / h].reduce((a, b) => a < b ? a : b);
  return Size(w * scale, h * scale);
}

/// [size] scaled down, keeping its shape, to no wider than [maxWidth]: a
/// player sized for a desktop's chat, on a phone's.
Size fitWidth(Size size, double maxWidth) {
  if (!maxWidth.isFinite || size.width <= maxWidth || size.width <= 0) return size;
  return size * (maxWidth / size.width);
}

/// Asks where to save an attachment and downloads it there. On Android it
/// goes where the user chose downloads to go (asked the first time):
/// Download/Miscord, a folder of theirs, or wherever the Save dialog says.
/// On iOS the share sheet saves it: to Photos, to Files, or anywhere else.
Future<void> saveAttachment(BuildContext context, String sourceJson, String filename) async {
  final cache = MediaScope.maybeOf(context);
  if (cache == null) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    if (!kIsWeb && Platform.isAndroid) {
      var chosen = await downloadPlace();
      // A picked folder that's gone, or no longer ours: ask again.
      if (chosen case (DownloadPlace.folder, final tree) when tree == null || await downloadFolderName(tree) == null) {
        chosen = null;
      }
      if (chosen == null) {
        if (!context.mounted) return;
        chosen = await askDownloadPlace(context);
        if (chosen == null) return;
      }
      final (place, tree) = chosen;
      final file = await cache.file(sourceJson, filename);
      final where = await placeDownload(place: place, tree: tree, file: file, name: safeFilename(filename));
      if (where == null) return; // cancelled
      messenger.showSnackBar(
        SnackBar(content: Text(place == DownloadPlace.ask ? words.saved2(filename) : words.savedTo2(filename, where))),
      );
      return;
    }
    if (!kIsWeb && Platform.isIOS) {
      final origin = shareOrigin(context);
      final file = await cache.file(sourceJson, filename);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file)], fileNameOverrides: [safeFilename(filename)], sharePositionOrigin: origin),
      );
      return;
    }
    String? path;
    try {
      path = (await getSaveLocation(suggestedName: filename))?.path;
      if (path == null) return; // cancelled
    } on UnimplementedError {
      final dir = await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory();
      path = '${dir.path}${Platform.pathSeparator}${safeFilename(filename)}';
    }
    await cache.saveTo(sourceJson, path);
    messenger.showSnackBar(SnackBar(content: Text('Saved $filename')));
  } on PlatformException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(words.couldntSave2(filename, e.message ?? e.code))));
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(words.couldntSave3(filename, errorText(e)))));
  }
}

/// Downloads an attachment and opens it in the system's app for its type.
Future<void> openAttachment(BuildContext context, String sourceJson, String filename) async {
  final cache = MediaScope.maybeOf(context);
  if (cache == null) return;
  final messenger = ScaffoldMessenger.of(context);
  try {
    final result = await OpenFilex.open(await cache.file(sourceJson, filename));
    if (result.type != ResultType.done) {
      messenger.showSnackBar(SnackBar(content: Text(words.couldntOpen3(filename, result.message))));
    }
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(words.couldntOpen4(filename, errorText(e)))));
  }
}

/// A small icon button that shows a spinner while its action runs.
class _BusyButton extends StatefulWidget {
  const _BusyButton({required this.icon, required this.tooltip, required this.onPressed, this.color, this.progress});

  final IconData icon;
  final String tooltip;
  final Future<void> Function() onPressed;
  final Color? color;

  /// The download the action waits on, to show how far it's got.
  final ValueListenable<Download?>? progress;

  @override
  State<_BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<_BusyButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = widget.progress;
    if (progress == null) return _button(context, _busy);
    // A download under way, started from here before the message scrolled
    // away or the room was left, or from the other button: busy too.
    return ValueListenableBuilder(
      valueListenable: progress,
      builder: (context, download, _) => _button(context, _busy || download != null),
    );
  }

  Widget _button(BuildContext context, bool busy) => IconButton(
    tooltip: widget.tooltip,
    visualDensity: VisualDensity.compact,
    onPressed: busy ? null : _run,
    icon: busy
        ? SizedBox.square(dimension: 18, child: DownloadSpinner(progress: widget.progress, strokeWidth: 2))
        : Icon(widget.icon, color: widget.color ?? context.colors.textMuted, size: 20),
  );
}

/// Download and open-in-app buttons for an attachment.
List<Widget> _fileButtons(BuildContext context, String sourceJson, String filename, {Color? color}) {
  final progress = MediaScope.maybeOf(context)?.download(sourceJson);
  return [
    _BusyButton(
      icon: Icons.open_in_new_rounded,
      tooltip: context.l.open,
      color: color,
      progress: progress,
      onPressed: () => openAttachment(context, sourceJson, filename),
    ),
    _BusyButton(
      icon: Icons.download_rounded,
      tooltip: context.l.download,
      color: color,
      progress: progress,
      onPressed: () => saveAttachment(context, sourceJson, filename),
    ),
  ];
}

/// Puts the video on for everyone in the call we're in, to watch together;
/// none outside a call.
Widget? _watchTogetherButton(BuildContext context, {String? source, String? link, required String filename}) {
  // Read, not listened to: the call changes many times a second while
  // people talk, and the buttons are built again as they show anyway.
  final watch = VoiceScope.read(context)?.together;
  if (watch == null || (source == null && link == null)) return null;
  final messenger = ScaffoldMessenger.maybeOf(context);
  return IconButton(
    icon: const Icon(Icons.live_tv_rounded, size: 20),
    tooltip: context.l.watchTogetherInTheCall,
    color: Colors.white,
    visualDensity: VisualDensity.compact,
    onPressed: () {
      if (source != null) return watch.startRoomVideo(source, filename);
      watch.startLink(link!).catchError((Object e) {
        messenger?.showSnackBar(SnackBar(content: Text(errorText(e))));
      });
    },
  );
}

/// Opens a linked video or song on its site.
Widget _openLinkButton(VoidCallback onPressed, {Color? color}) => IconButton(
  icon: const Icon(Icons.open_in_new_rounded, size: 20),
  tooltip: words.openLink,
  color: color,
  visualDensity: VisualDensity.compact,
  onPressed: onPressed,
);

/// A spinner that fills as [progress] does, and spins while the size is
/// unknown.
class DownloadSpinner extends StatelessWidget {
  const DownloadSpinner({super.key, this.progress, this.strokeWidth = 2.5, this.color});

  final ValueListenable<Download?>? progress;
  final double strokeWidth;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final progress = this.progress;
    if (progress == null) return CircularProgressIndicator(strokeWidth: strokeWidth, color: color);
    return ValueListenableBuilder<Download?>(
      valueListenable: progress,
      builder: (context, download, _) =>
          CircularProgressIndicator(strokeWidth: strokeWidth, color: color, value: download?.fraction),
    );
  }
}

/// The card's frame, shared by files and audio.
class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      constraints: const BoxConstraints(maxWidth: 432),
      decoration: ShapeDecoration(
        color: c.panel,
        shape: context.shapes.control().copyWith(side: BorderSide(color: c.border)),
      ),
      child: child,
    );
  }
}

class _FileHeader extends StatelessWidget {
  const _FileHeader({required this.filename, this.size, this.sourceJson, this.subtitle, this.onOpenLink});

  final String filename;
  final int? size;
  final String? sourceJson;
  final String? subtitle;
  final VoidCallback? onOpenLink;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final size = this.size;
    final source = sourceJson;
    final details = [?subtitle, if (size != null) formatBytes(size)].join(' · ');
    return Row(
      children: [
        Icon(fileIcon(filename), color: c.accent, size: 32),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                filename,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.accent, fontSize: 15, fontWeight: FontWeight.w500),
              ),
              if (details.isNotEmpty) Text(details, style: TextStyle(color: c.textFaint, fontSize: 12)),
            ],
          ),
        ),
        if (source != null)
          ..._fileButtons(context, source, filename)
        else if (onOpenLink case final open?)
          _openLinkButton(open),
      ],
    );
  }
}

/// A file Discord-style: icon, name, size, and buttons to open or download
/// it. [sourceJson] is null while it is still uploading.
class FileAttachment extends StatelessWidget {
  const FileAttachment({super.key, required this.filename, this.size, this.sourceJson});

  final String filename;
  final int? size;
  final String? sourceJson;

  @override
  Widget build(BuildContext context) => _Card(
    child: _FileHeader(filename: filename, size: size, sourceJson: sourceJson),
  );
}

/// What [NowPlaying] knows a linked video or song by, beside attachments'
/// sources.
String linkSource(String url) => 'link:$url';

/// Plays one attachment through [NowPlaying], which keeps its player once
/// the message scrolls away; showing the message again picks it back up.
mixin _Playback<T extends StatefulWidget> on State<T> {
  PlayingMedia? playing;
  Player? get player => playing?.player;
  final _subscriptions = <StreamSubscription<Object?>>[];
  bool loading = false;
  String? error;

  /// The attachment played (or a [linkSource]); null while it's uploading.
  String? get playbackSource;
  bool get isVideo => false;

  @override
  void initState() {
    super.initState();
    if (playbackSource case final source?) {
      if (NowPlaying.instance.find(source) case final existing?) _adopt(existing);
    }
  }

  void _adopt(PlayingMedia media) {
    playing = media;
    NowPlaying.instance.shown(media);
    created(media.player);
  }

  /// Starts playing the attachment: unencrypted ones stream from the
  /// homeserver, encrypted ones are downloaded and decrypted first.
  Future<bool> start(String sourceJson, String filename) async {
    final cache = MediaScope.maybeOf(context);
    if (cache == null) return false;
    return _open(sourceJson, filename, () async {
      final stream = await cache.loader.stream(sourceJson).catchError((Object _) => null);
      if (stream != null) {
        return Media(stream.url, httpHeaders: {'Authorization': ?stream.authorization});
      }
      return Media(await cache.file(sourceJson, filename));
    });
  }

  /// Starts playing what a link points straight at, streamed from its site.
  Future<bool> startLink(String url, String filename) => _open(linkSource(url), filename, () async => Media(url));

  Future<bool> _open(String source, String filename, Future<Media> Function() open) async {
    if (loading) return false;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final media = await NowPlaying.instance.open(sourceJson: source, filename: filename, video: isVideo, media: open);
      if (!mounted) return false;
      setState(() => _adopt(media));
      await media.player.play();
      return true;
    } catch (e) {
      if (mounted) setState(() => error = errorText(e));
      return false;
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  /// Called once there's a player, new or picked back up.
  void created(Player player) {}

  /// Rebuilds whenever [stream] changes.
  void redrawOn(Stream<Object?> stream) => _subscriptions.add(
    stream.listen((_) {
      if (mounted) setState(() {});
    }),
  );

  @override
  void dispose() {
    for (final s in _subscriptions) {
      s.cancel();
    }
    if (playing case final media?) NowPlaying.instance.hidden(media);
    super.dispose();
  }
}

/// An inline video: its poster frame (or a dark box) with a play button,
/// then the player with seek bar, volume and fullscreen.
class VideoAttachment extends StatefulWidget {
  const VideoAttachment({
    super.key,
    required this.filename,
    this.sourceJson,
    this.thumbnailJson,
    this.width,
    this.height,
    this.duration,
    this.size,
    this.link,
    this.onOpenLink,
    this.posterUrl,
    this.mutedPreview = false,
    this.loopPreview = false,
  });

  final String filename;
  final String? sourceJson;
  final String? thumbnailJson;

  /// A linked video plays by itself, silent, while it's on screen; a tap
  /// plays it properly, with sound and controls.
  final bool mutedPreview;

  /// The silent preview starts over when it ends (a GIF); otherwise it plays
  /// once and stops at its end.
  final bool loopPreview;

  /// A picture of a linked video from the web, shown until it plays.
  final String? posterUrl;

  /// A link straight to the video, played from its site instead of an
  /// attachment; [onOpenLink] opens it in the browser.
  final String? link;
  final VoidCallback? onOpenLink;
  final int? width;
  final int? height;
  final Duration? duration;
  final int? size;

  static const max = Size(480, 320);

  @override
  State<VideoAttachment> createState() => _VideoAttachmentState();
}

class _VideoAttachmentState extends State<VideoAttachment> with _Playback {
  Future<ImageProvider?>? _poster;
  bool _hover = false;

  /// The silent preview, apart from [NowPlaying]: it never pauses what the
  /// user is playing, nor carries on in the mini player.
  Player? _preview;
  VideoController? _previewVideo;
  ScrollPosition? _scroll;
  bool _routeActive = true;

  /// The preview played to its end: it isn't started again by scrolling.
  bool _previewDone = false;
  StreamSubscription<bool>? _previewEnd;

  bool get _wantsPreview =>
      widget.mutedPreview &&
      !_previewDone &&
      mediaPlayersReady &&
      widget.link != null &&
      widget.sourceJson == null &&
      playing == null;

  /// Most of it is in sight, in its scrolling list or the window.
  bool _onScreen() {
    final box = context.findRenderObject();
    if (!_routeActive || box is! RenderBox || !box.attached || !box.hasSize) return false;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final viewport = Scrollable.maybeOf(context)?.context.findRenderObject();
    final view = viewport is RenderBox && viewport.hasSize
        ? viewport.localToGlobal(Offset.zero) & viewport.size
        : Offset.zero & MediaQuery.sizeOf(context);
    final seen = rect.intersect(view);
    return seen.width > 0 && seen.height >= rect.height / 2;
  }

  void _checkPreview() {
    if (!mounted) return;
    if (!_wantsPreview) {
      _stopPreview();
      return;
    }
    final onScreen = _onScreen();
    final preview = _preview;
    if (preview == null) {
      if (onScreen) unawaited(_startPreview());
    } else if (onScreen != preview.state.playing) {
      unawaited(onScreen ? preview.play() : preview.pause());
    }
  }

  Future<void> _startPreview() async {
    final link = widget.link;
    if (link == null) return;
    final preview = Player();
    setState(() {
      _preview = preview;
      _previewVideo = VideoController(preview);
    });
    try {
      await proxyPlayer(preview);
      await preview.setVolume(0);
      await preview.setPlaylistMode(widget.loopPreview ? PlaylistMode.loop : PlaylistMode.none);
      if (!widget.loopPreview) {
        _previewEnd = preview.stream.completed.listen((done) {
          if (!done || !mounted || _preview != preview) return;
          // Once through, then back to its picture and play button.
          _previewDone = true;
          _stopPreview();
        });
      }
      await preview.open(Media(link));
    } catch (e) {
      debugPrint('preview: $e');
      if (mounted && _preview == preview) _stopPreview();
    }
  }

  void _stopPreview() {
    final preview = _preview;
    if (preview == null) return;
    _preview = null;
    _previewVideo = null;
    unawaited(_previewEnd?.cancel());
    _previewEnd = null;
    unawaited(preview.dispose());
    if (mounted) setState(() {});
  }

  /// A tap on the preview plays it properly, from where it had got to.
  Future<void> _playFromPreview() async {
    final link = widget.link;
    if (link == null) return;
    final at = _preview?.state.position ?? Duration.zero;
    _stopPreview();
    if (await startLink(link, widget.filename) && at > const Duration(seconds: 1)) {
      await player?.seek(at);
    }
  }

  @override
  void dispose() {
    _scroll?.removeListener(_checkPreview);
    unawaited(_previewEnd?.cancel());
    unawaited(_preview?.dispose());
    super.dispose();
  }

  @override
  String? get playbackSource =>
      widget.sourceJson ??
      switch (widget.link) {
        final link? => linkSource(link),
        null => null,
      };

  @override
  bool get isVideo => true;

  /// Starts it, or null when there's nothing to play yet.
  VoidCallback? get _play => switch ((widget.sourceJson, widget.link)) {
    (final source?, _) => () => start(source, widget.filename),
    (null, final link?) => () => startLink(link, widget.filename),
    _ => null,
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final thumb = widget.thumbnailJson;
    final posterUrl = widget.posterUrl;
    if (thumb != null) {
      _poster ??= MediaScope.maybeOf(context)?.attachment(thumb, 800);
    } else if (posterUrl != null) {
      _poster ??= MediaScope.maybeOf(context)?.network(posterUrl);
    }
    if (widget.mutedPreview) {
      _routeActive = TickerMode.valuesOf(context).enabled;
      final scroll = Scrollable.maybeOf(context)?.position;
      if (scroll != _scroll) {
        _scroll?.removeListener(_checkPreview);
        _scroll = scroll?..addListener(_checkPreview);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkPreview());
    }
  }

  @override
  void didUpdateWidget(VideoAttachment old) {
    super.didUpdateWidget(old);
    if (old.mutedPreview != widget.mutedPreview || old.loopPreview != widget.loopPreview || old.link != widget.link) {
      if (old.link != widget.link) {
        _stopPreview();
        _previewDone = false;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => _checkPreview());
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) => _build(context, box.maxWidth));

  Widget _build(BuildContext context, double room) {
    final c = context.colors;
    final source = widget.sourceJson;
    final play = _play;
    final video = playing?.video;
    final size = fitWidth(fitSize(widget.width, widget.height, VideoAttachment.max), room);
    final duration = widget.duration;

    final preview = _previewVideo;
    final Widget body;
    if (video == null && preview != null) {
      body = Pressable(
        onTap: _playFromPreview,
        label: context.l.playVideo,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Video(controller: preview, fill: Colors.black, controls: NoVideoControls),
              Positioned(
                right: 8,
                bottom: 8,
                child: Tooltip(
                  message: context.l.playingWithoutSoundTapForSound,
                  child: _Badge(text: context.l.muted, icon: Icons.volume_off_rounded),
                ),
              ),
            ],
          ),
        ),
      );
    } else if (video != null) {
      final speed = SpeedButton(player: video.player, color: Colors.white);
      final controls = MaterialDesktopVideoControlsThemeData(
        seekBarPositionColor: c.accent,
        seekBarThumbColor: c.accent,
        seekBarColor: Colors.white24,
        seekBarBufferColor: Colors.white38,
        bottomButtonBar: [
          const MaterialDesktopPlayOrPauseButton(),
          const MaterialDesktopVolumeButton(),
          const MaterialDesktopPositionIndicator(),
          const Spacer(),
          speed,
          const MaterialDesktopFullscreenButton(),
        ],
      );
      final touch = MaterialVideoControlsThemeData(
        seekBarPositionColor: c.accent,
        seekBarThumbColor: c.accent,
        seekBarColor: Colors.white24,
        seekBarBufferColor: Colors.white38,
        bottomButtonBar: [const MaterialPositionIndicator(), const Spacer(), speed, const MaterialFullscreenButton()],
      );
      body = MaterialDesktopVideoControlsTheme(
        normal: controls,
        fullscreen: controls,
        child: MaterialVideoControlsTheme(
          normal: touch,
          fullscreen: touch,
          child: Video(controller: video, fill: Colors.black),
        ),
      );
    } else {
      final poster = _poster;
      body = Pressable(
        onTap: play,
        label: context.l.playVideo,
        child: MouseRegion(
          cursor: play == null ? MouseCursor.defer : SystemMouseCursors.click,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: Colors.black),
              if (poster != null)
                FutureBuilder<ImageProvider?>(
                  future: poster,
                  builder: (context, snap) =>
                      snap.data == null ? const SizedBox() : Image(image: snap.data!, fit: BoxFit.cover),
                )
              else
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    widget.filename,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w500),
                  ),
                ),
              if (play != null)
                Center(
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
                    child: loading
                        ? Padding(
                            padding: const EdgeInsets.all(16),
                            child: DownloadSpinner(
                              progress: source == null ? null : MediaScope.maybeOf(context)?.download(source),
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            error == null ? Icons.play_arrow_rounded : Icons.error_outline_rounded,
                            color: Colors.white,
                            size: 34,
                          ),
                  ),
                ),
              if (duration != null) Positioned(left: 8, bottom: 8, child: _Badge(text: formatDuration(duration))),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Tooltip(
          message: error == null ? widget.filename : context.l.couldntPlay(widget.filename, errorText(error!)),
          triggerMode: hoverOnly(context),
          waitDuration: const Duration(milliseconds: 800),
          child: ShapeClip(
            shape: context.shapes.surface(8),
            child: SizedBox.fromSize(
              size: size,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  body,
                  if ((source != null || widget.onOpenLink != null) && (_hover || video == null))
                    Positioned(
                      top: 6,
                      right: 6,
                      child: DecoratedBox(
                        decoration: ShapeDecoration(color: Colors.black54, shape: context.shapes.control()),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ?_watchTogetherButton(
                              context,
                              source: source,
                              link: widget.link,
                              filename: widget.filename,
                            ),
                            ...source != null
                                ? _fileButtons(context, source, widget.filename, color: Colors.white)
                                : [_openLinkButton(widget.onOpenLink!, color: Colors.white)],
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// White text on a dark pill, for a video's length or a GIF label.
class _Badge extends StatelessWidget {
  const _Badge({required this.text, this.icon});

  final String text;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      text,
      style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700),
    );
    return Container(
      padding: EdgeInsets.fromLTRB(icon == null ? 6 : 3, 2, 6, 2),
      decoration: ShapeDecoration(color: Colors.black.withValues(alpha: 0.65), shape: context.shapes.control(4)),
      child: icon == null
          ? label
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: Colors.white, size: 15),
                label,
              ],
            ),
    );
  }
}

/// The "GIF" label on animated images; with a play arrow on one that's
/// resting, to say a tap plays it again.
class GifBadge extends StatelessWidget {
  const GifBadge({super.key, this.paused = false});

  final bool paused;

  @override
  Widget build(BuildContext context) =>
      paused ? _Badge(text: context.l.gif, icon: Icons.play_arrow_rounded) : _Badge(text: context.l.gif);
}

/// A voice message or song: the file card with a play button, time and
/// seek bar underneath.
class AudioAttachment extends StatefulWidget {
  const AudioAttachment({
    super.key,
    required this.filename,
    this.sourceJson,
    this.duration,
    this.size,
    this.link,
    this.onOpenLink,
    this.voice = false,
    this.waveform,
  });

  final String filename;
  final String? sourceJson;

  /// A voice message: its waveform and time, no file card.
  final bool voice;

  /// Loudness over time, each 0 to 1, when the sender said.
  final List<double>? waveform;

  /// A link straight to the song, played from its site instead of an
  /// attachment; [onOpenLink] opens it in the browser.
  final String? link;
  final VoidCallback? onOpenLink;
  final Duration? duration;
  final int? size;

  @override
  State<AudioAttachment> createState() => _AudioAttachmentState();
}

class _AudioAttachmentState extends State<AudioAttachment> with _Playback {
  /// Where the user dragged the seek bar to, while they're dragging it.
  double? _dragging;

  @override
  String? get playbackSource =>
      widget.sourceJson ??
      switch (widget.link) {
        final link? => linkSource(link),
        null => null,
      };

  @override
  void created(Player player) {
    redrawOn(player.stream.position);
    redrawOn(player.stream.duration);
    redrawOn(player.stream.playing);
  }

  void _toggle() {
    final player = this.player;
    final source = widget.sourceJson;
    final link = widget.link;
    if (player != null) {
      unawaited(player.playOrPause());
    } else if (source != null) {
      unawaited(start(source, widget.filename));
    } else if (link != null) {
      unawaited(startLink(link, widget.filename));
    }
  }

  /// A voice message: play, its waveform (tap or drag to seek), and time.
  Widget _voice(BuildContext context) {
    final c = context.colors;
    final player = this.player;
    final state = player?.state;
    final total = state != null && state.duration > Duration.zero ? state.duration : (widget.duration ?? Duration.zero);
    final position = state?.position ?? Duration.zero;
    final fraction = total > Duration.zero ? (position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0) : 0.0;
    final playing = state?.playing ?? false;
    void seek(double x, double width) {
      if (player == null || width <= 0) return;
      final v = (x / width).clamp(0.0, 1.0);
      setState(() => _dragging = v);
      unawaited(player.seek(total * v).whenComplete(() => mounted ? setState(() => _dragging = null) : null));
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
        decoration: ShapeDecoration(color: c.panel, shape: context.shapes.surface(24)),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 36,
              child: IconButton.filled(
                padding: EdgeInsets.zero,
                style: IconButton.styleFrom(backgroundColor: c.accent, foregroundColor: c.onAccent),
                tooltip: playing ? context.l.pause : context.l.play,
                onPressed: widget.sourceJson == null || loading ? null : _toggle,
                icon: loading
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 22),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) => seek(d.localPosition.dx, box.maxWidth),
                  onHorizontalDragUpdate: (d) => seek(d.localPosition.dx, box.maxWidth),
                  child: Waveform(
                    levels: widget.waveform ?? const [],
                    color: c.textFaint,
                    played: c.accent,
                    progress: _dragging ?? fraction,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              formatDuration(playing || position > Duration.zero ? position : total),
              style: TextStyle(color: c.textMuted, fontSize: 12, fontFeatures: const [FontFeature.tabularFigures()]),
            ),
            if (player != null) SpeedButton(player: player),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.voice) {
      final source = widget.sourceJson;
      if (source == null) return _voice(context);
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _voice(context),
          VoiceTranscript(sourceJson: source),
        ],
      );
    }
    final c = context.colors;
    final player = this.player;
    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _FileHeader(
            filename: widget.filename,
            size: widget.size,
            sourceJson: widget.sourceJson,
            subtitle: error == null ? null : context.l.couldntPlayIt,
            onOpenLink: widget.onOpenLink,
          ),
          const SizedBox(height: 6),
          Builder(
            builder: (context) {
              final state = player?.state;
              final total = state != null && state.duration > Duration.zero
                  ? state.duration
                  : (widget.duration ?? Duration.zero);
              final position = state?.position ?? Duration.zero;
              final fraction = total > Duration.zero
                  ? (position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0)
                  : 0.0;
              final playing = state?.playing ?? false;
              return Row(
                children: [
                  SizedBox.square(
                    dimension: 34,
                    child: IconButton.filled(
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(backgroundColor: c.accent, foregroundColor: c.onAccent),
                      tooltip: playing ? context.l.pause : context.l.play,
                      onPressed: (widget.sourceJson == null && widget.link == null) || loading ? null : _toggle,
                      icon: loading
                          ? SizedBox.square(
                              dimension: 16,
                              child: DownloadSpinner(
                                progress: switch (widget.sourceJson) {
                                  final source? => MediaScope.maybeOf(context)?.download(source),
                                  null => null,
                                },
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 22),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${formatDuration(position)} / ${formatDuration(total)}',
                    style: TextStyle(
                      color: c.textMuted,
                      fontSize: 12,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 4,
                        activeTrackColor: c.accent,
                        inactiveTrackColor: c.elevated,
                        thumbColor: c.accent,
                        // Before the first play it can't seek, but shouldn't look switched off.
                        disabledActiveTrackColor: c.accent,
                        disabledInactiveTrackColor: c.elevated,
                        disabledThumbColor: c.accent,
                        overlayShape: SliderComponentShape.noOverlay,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Slider(
                          value: _dragging ?? fraction,
                          onChanged: player == null ? null : (v) => setState(() => _dragging = v),
                          onChangeEnd: player == null
                              ? null
                              : (v) {
                                  setState(() => _dragging = null);
                                  unawaited(player.seek(total * v));
                                },
                        ),
                      ),
                    ),
                  ),
                  if (player != null) ...[SpeedButton(player: player), _VolumeButton(player: player)],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _VolumeButton extends StatelessWidget {
  const _VolumeButton({required this.player});

  final Player player;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<double>(
      stream: player.stream.volume,
      initialData: player.state.volume,
      builder: (context, snap) {
        final muted = (snap.data ?? 100) == 0;
        return IconButton(
          tooltip: muted ? context.l.unmute2 : context.l.mute,
          visualDensity: VisualDensity.compact,
          onPressed: () => player.setVolume(muted ? 100 : 0),
          icon: Icon(
            muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            color: context.colors.textMuted,
            size: 20,
          ),
        );
      },
    );
  }
}

/// Picks the attachment widget for a non-image [kind].
Widget mediaAttachment(EntryContent_Media media, {required bool sent}) {
  // Nothing to fetch until it has finished uploading.
  final source = sent ? media.sourceJson : null;
  final duration = media.durationMs == null ? null : Duration(milliseconds: media.durationMs!.toInt());
  return switch (media.kind) {
    MediaKind.video => VideoAttachment(
      filename: media.filename,
      sourceJson: source,
      thumbnailJson: media.thumbnailJson,
      width: media.width,
      height: media.height,
      duration: duration,
      size: media.size?.toInt(),
    ),
    MediaKind.audio => AudioAttachment(
      filename: media.filename,
      sourceJson: source,
      duration: duration,
      size: media.size?.toInt(),
      voice: media.voice,
      waveform: media.waveform?.map((w) => w / 1024).toList(),
    ),
    _ => FileAttachment(filename: media.filename, sourceJson: source, size: media.size?.toInt()),
  };
}
