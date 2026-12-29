/// Video in calls: a texture the platform makes, which the core draws a
/// camera or screen into, and the tiles that show them.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../rust/api/calls.dart';
import '../voice.dart';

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
    required Voice this.voice,
    required String this.trackSid,
    this.textures = const VideoTextures(),
    this.overlay,
  }) : screen = false,
       mirror = false;

  /// Our own camera, mirrored as we'd see ourselves in a mirror, unless
  /// not [mirror]: for reading a code, which is the right way round.
  const CallVideoView.own({super.key, required this.voice, this.textures = const VideoTextures(), this.mirror = true})
    : trackSid = null,
      screen = false,
      overlay = null;

  /// The screen we're sharing.
  const CallVideoView.ownScreen({
    super.key,
    required Voice this.voice,
    this.textures = const VideoTextures(),
    this.overlay,
  }) : trackSid = null,
       screen = true,
       mirror = false;

  /// The call's, except for our own camera, which may be a [LoneCamera].
  final ScanCamera voice;

  /// Null for our own camera or screen.
  final String? trackSid;

  /// Our own: the screen rather than the camera.
  final bool screen;

  /// Drawn as in a mirror: our own camera, as we're used to seeing ourselves.
  final bool mirror;
  final VideoTextures textures;

  /// Over the picture, exactly as big as it shows: what's drawn on a
  /// screen, say.
  final Widget? overlay;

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
      // A [Voice], by the constructors.
      final sid? => (widget.voice as Voice).showVideo(view, sid),
      null when widget.screen => (widget.voice as Voice).showScreen(view),
      null => widget.voice.showCamera(view),
    };
    _sizes = sizes.listen((size) {
      if (!mounted) return;
      setState(() => _size = size);
      unawaited(widget.textures.resize(texture, size.width, size.height));
    }, onError: (Object e) => debugPrint('video: $e'));
  }

  int? _tall;

  /// Tells the call how tall the video's drawn, once each time it changes.
  void _shownAt(int tall, VideoTexture texture) {
    if (tall == _tall) return;
    _tall = tall;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed && _tall == tall) widget.voice.videoShownAt(BigInt.from(texture.view), tall);
    });
  }

  @override
  void didUpdateWidget(CallVideoView old) {
    super.didUpdateWidget(old);
    if (old.trackSid != widget.trackSid || old.screen != widget.screen) {
      _size = null;
      _tall = null;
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
    final shown = widget.mirror ? Transform.flip(flipX: true, child: picture) : picture;
    final video = Center(
      child: AspectRatio(
        aspectRatio: upright,
        child: switch (widget.overlay) {
          final overlay? => Stack(fit: StackFit.expand, children: [shown, overlay]),
          null => shown,
        },
      ),
    );
    if (widget.trackSid == null) return video;
    return LayoutBuilder(
      builder: (context, constraints) {
        // As tall as it's drawn, in the screen's own pixels, so a camera
        // comes at the size that's sharp there.
        final tall = constraints.hasBoundedWidth
            ? (constraints.maxWidth / upright).clamp(0.0, constraints.maxHeight)
            : constraints.maxHeight;
        if (tall.isFinite) _shownAt((tall * MediaQuery.devicePixelRatioOf(context)).round(), texture);
        return video;
      },
    );
  }
}
