/// Video in calls: a texture the platform makes, which the core draws a
/// camera or screen into, and the tiles that show them.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../profiles.dart';
import 'avatar.dart' show displayName;
import '../rust/api/calls.dart';
import '../theme.dart';
import '../voice.dart';
import 'voice_widgets.dart' show showStreamVolume;

/// A texture for video, from the platform ("miscord/video"). [view] is
/// what the core draws into; [key] gives it back.
typedef VideoTexture = ({int texture, int view, int key});

/// Makes and frees [VideoTexture]s; a fake in tests.
class VideoTextures {
  const VideoTextures();

  static const _channel = MethodChannel('miscord/video');

  Future<VideoTexture?> create() async {
    try {
      final made = await _channel.invokeMapMethod<String, Object?>('create');
      if (made == null) return null;
      return (texture: made['texture']! as int, view: made['view']! as int, key: made['key']! as int);
    } on PlatformException catch (e) {
      debugPrint('video: $e');
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// The frames became [width]×[height]; Android sizes its surface to them.
  Future<void> resize(VideoTexture texture, int width, int height) async {
    try {
      await _channel.invokeMethod<void>('resize', {'key': texture.key, 'width': width, 'height': height});
    } on MissingPluginException {
      // Desktops size their textures from each frame.
    } on PlatformException catch (e) {
      debugPrint('video: $e');
    }
  }

  Future<void> dispose(VideoTexture texture) async {
    try {
      await _channel.invokeMethod<void>('dispose', texture.key);
    } on MissingPluginException {
      return;
    } on PlatformException catch (e) {
      debugPrint('video: $e');
    }
  }
}

/// Draws the video [trackSid] of the call we're in, kept to its shape and
/// turned upright, letterboxed in whatever space it's given.
class CallVideoView extends StatefulWidget {
  const CallVideoView({
    super.key,
    required this.voice,
    required String this.trackSid,
    this.textures = const VideoTextures(),
  }) : screen = false;

  /// Our own camera, mirrored as we'd see ourselves in a mirror.
  const CallVideoView.own({super.key, required this.voice, this.textures = const VideoTextures()})
    : trackSid = null,
      screen = false;

  /// The screen we're sharing.
  const CallVideoView.ownScreen({super.key, required this.voice, this.textures = const VideoTextures()})
    : trackSid = null,
      screen = true;

  final Voice voice;

  /// Null for our own camera or screen.
  final String? trackSid;

  /// Our own: the screen rather than the camera.
  final bool screen;
  final VideoTextures textures;

  @override
  State<CallVideoView> createState() => _CallVideoViewState();
}

class _CallVideoViewState extends State<CallVideoView> {
  VideoTexture? _texture;
  VideoSize? _size;
  StreamSubscription<VideoSize>? _sizes;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_create());
  }

  Future<void> _create() async {
    final texture = await widget.textures.create();
    if (texture == null) return;
    if (_disposed) {
      unawaited(widget.textures.dispose(texture));
      return;
    }
    setState(() => _texture = texture);
    _show();
  }

  void _show() {
    final texture = _texture;
    if (texture == null) return;
    _sizes?.cancel();
    final view = BigInt.from(texture.view);
    final sizes = switch (widget.trackSid) {
      final sid? => widget.voice.showVideo(view, sid),
      null when widget.screen => widget.voice.showScreen(view),
      null => widget.voice.showCamera(view),
    };
    _sizes = sizes.listen((size) {
      if (!mounted) return;
      setState(() => _size = size);
      unawaited(widget.textures.resize(texture, size.width, size.height));
    }, onError: (Object e) => debugPrint('video: $e'));
  }

  @override
  void didUpdateWidget(CallVideoView old) {
    super.didUpdateWidget(old);
    if (old.trackSid != widget.trackSid || old.screen != widget.screen) {
      _size = null;
      _show();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _sizes?.cancel();
    if (_texture case final texture?) {
      widget.voice.hideVideo(BigInt.from(texture.view));
      unawaited(widget.textures.dispose(texture));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final texture = _texture;
    final size = _size;
    if (texture == null || size == null || size.width == 0 || size.height == 0) {
      return const Center(child: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2)));
    }
    final turns = size.rotation ~/ 90;
    final upright = turns.isOdd ? size.height / size.width : size.width / size.height;
    final picture = RotatedBox(
      quarterTurns: turns,
      child: Texture(textureId: texture.texture),
    );
    return Center(
      child: AspectRatio(
        aspectRatio: upright,
        child: widget.trackSid == null && !widget.screen ? Transform.flip(flipX: true, child: picture) : picture,
      ),
    );
  }
}

/// The cameras and screens shared in the call we're in, as tiles; one
/// tapped fills the space, as Discord's focus, until tapped again.
class CallVideos extends StatefulWidget {
  const CallVideos({super.key, required this.voice, this.textures = const VideoTextures()});

  final Voice voice;
  final VideoTextures textures;

  @override
  State<CallVideos> createState() => _CallVideosState();
}

/// Our own camera's and screen's places among the tiles.
const _own = CallVideo(userId: '', participant: '', trackSid: '', screen: false);
const _ownScreen = CallVideo(userId: '', participant: '', trackSid: '#screen', screen: true);

class _CallVideosState extends State<CallVideos> {
  String? _focused;

  @override
  Widget build(BuildContext context) {
    final videos = [if (widget.voice.screenShared) _ownScreen, if (widget.voice.cameraOn) _own, ...widget.voice.videos];
    if (videos.isEmpty) return const SizedBox.shrink();
    final focused = videos.where((v) => v.trackSid == _focused).firstOrNull;
    if (focused != null) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: _tile(context, focused, onTap: () => setState(() => _focused = null)),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = switch (videos.length) {
          1 => 1,
          2 || 4 => 2,
          _ => (constraints.maxWidth / 320).floor().clamp(1, 4),
        };
        const gap = 8.0;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final video in videos)
              SizedBox(
                width: width,
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: _tile(context, video, onTap: () => setState(() => _focused = video.trackSid)),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _tile(BuildContext context, CallVideo video, {required VoidCallback onTap}) {
    final c = context.colors;
    final own = identical(video, _own) || identical(video, _ownScreen);
    final userId = own ? widget.voice.ownId : video.userId;
    final name = displayName(userId, ProfileScope.maybeOf(context)?.of(userId)?.displayName);
    final speaking = !video.screen && widget.voice.speaking(userId);
    return Semantics(
      label: own
          ? (video.screen ? 'Your screen' : 'Your camera')
          : video.screen
          ? '$name\'s screen'
          : '$name\'s camera',
      button: true,
      child: GestureDetector(
        onTap: onTap,
        // Someone else's screen: its sound's volume, as Discord's stream volume.
        onSecondaryTapUp: own || !video.screen
            ? null
            : (details) => showStreamVolume(context, widget.voice, userId, details.globalPosition),
        onLongPressStart: own || !video.screen
            ? null
            : (details) => showStreamVolume(context, widget.voice, userId, details.globalPosition),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: ShapeDecoration(
            color: Colors.black,
            shape: context.shapes.surface().copyWith(
              side: BorderSide(color: speaking ? c.online : Colors.transparent, width: 2),
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (own && video.screen)
                CallVideoView.ownScreen(key: const ValueKey(#ownScreen), voice: widget.voice, textures: widget.textures)
              else if (own)
                CallVideoView.own(key: const ValueKey(#own), voice: widget.voice, textures: widget.textures)
              else
                CallVideoView(
                  key: ValueKey(video.trackSid),
                  voice: widget.voice,
                  trackSid: video.trackSid,
                  textures: widget.textures,
                ),
              Positioned(
                left: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: ShapeDecoration(color: Colors.black54, shape: context.shapes.control()),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (video.screen) ...[
                        const Icon(Icons.screen_share_rounded, size: 14, color: Colors.white),
                        const SizedBox(width: 4),
                      ],
                      Text(name, style: const TextStyle(color: Colors.white, fontSize: 12)),
                    ],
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

/// [CallVideos] for [roomId]'s chat, while we're in its call and someone
/// shares a camera or screen; scrolls within half the screen's height.
class RoomCallVideos extends StatelessWidget {
  const RoomCallVideos({super.key, required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context) {
    final voice = VoiceScope.maybeOf(context);
    if (voice == null || voice.roomId != roomId || (voice.videos.isEmpty && !voice.cameraOn && !voice.screenShared)) {
      return const SizedBox.shrink();
    }
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height / 2),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
        child: CallVideos(voice: voice),
      ),
    );
  }
}
