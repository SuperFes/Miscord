import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'attachments.dart' show GifBadge;

/// How many times an animated picture in a message plays before it rests
/// on its first frame.
const gifPlays = 3;

/// How long one whose frames can't be counted plays.
const _fallbackPlay = Duration(seconds: 10);

/// An animated picture in a message: plays a few times ([gifPlays]), then
/// rests with the GIF badge, until tapped to play again. Tapped while
/// playing, it opens bigger ([onOpen]). Reduced motion starts it resting.
class GifPlayer extends StatefulWidget {
  const GifPlayer({
    super.key,
    required this.image,
    this.fit = BoxFit.cover,
    this.semanticLabel,
    this.onOpen,
    this.badge = true,
  });

  final ImageProvider image;
  final BoxFit fit;
  final String? semanticLabel;
  final VoidCallback? onOpen;

  /// The GIF badge while it rests; stickers go without.
  final bool badge;

  @override
  State<GifPlayer> createState() => _GifPlayerState();
}

class _GifPlayerState extends State<GifPlayer> {
  bool _playing = true;
  bool _started = false;

  /// Frames in one play; null until counted, or when they can't be.
  int? _frames;

  /// The last frame shown, counted from the first ever, and the one to
  /// rest on.
  int _shown = 0;
  int? _restAt;
  Timer? _fallback;

  @override
  void initState() {
    super.initState();
    _count();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) _playing = false;
  }

  @override
  void didUpdateWidget(GifPlayer old) {
    super.didUpdateWidget(old);
    if (old.image != widget.image) {
      _frames = null;
      _restAt = null;
      _fallback?.cancel();
      _count();
    }
  }

  @override
  void dispose() {
    _fallback?.cancel();
    super.dispose();
  }

  Future<void> _count() async {
    final image = widget.image;
    int? frames;
    if (image is MemoryImage) {
      try {
        final codec = await ui.instantiateImageCodec(image.bytes);
        frames = codec.frameCount;
        codec.dispose();
      } catch (_) {
        // Drawn or not, Image says; it plays for a while.
      }
    }
    if (!mounted || image != widget.image) return;
    setState(() => _frames = frames);
    if (_playing) _playFromHere();
  }

  /// Plays [gifPlays] times from the frame shown now.
  void _playFromHere() {
    _fallback?.cancel();
    final frames = _frames;
    if (frames != null) {
      _restAt = _shown + frames * gifPlays;
    } else {
      _restAt = null;
      _fallback = Timer(_fallbackPlay, () {
        if (mounted) setState(() => _playing = false);
      });
    }
  }

  void _play() {
    setState(() => _playing = true);
    _playFromHere();
  }

  void _onFrame(int frame) {
    _shown = frame;
    final restAt = _restAt;
    if (_playing && restAt != null && frame >= restAt) {
      // Not while building.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _playing) setState(() => _playing = false);
      });
    }
  }

  /// One frame, or not known to move: nothing to play or rest.
  bool get _still => _frames == 1;

  @override
  Widget build(BuildContext context) {
    final resting = !_playing && !_still;
    return GestureDetector(
      onTap: resting ? _play : widget.onOpen,
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          // A resting picture stays on the frame it's at.
          TickerMode(
            enabled: _playing,
            child: Image(
              image: widget.image,
              fit: widget.fit,
              gaplessPlayback: true,
              semanticLabel: widget.semanticLabel,
              frameBuilder: (context, child, frame, _) {
                if (frame != null) _onFrame(frame);
                return child;
              },
            ),
          ),
          if (resting && widget.badge) const Positioned(left: 8, bottom: 8, child: GifBadge(paused: true)),
        ],
      ),
    );
  }
}
