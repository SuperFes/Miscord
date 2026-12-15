import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../proxy.dart' show proxyPlayer;
import '../theme.dart';
import '../l10n.dart';

/// One attachment being played. Its player outlives the message it's in,
/// so scrolling away doesn't stop it.
class PlayingMedia {
  PlayingMedia._(this.sourceJson, this.filename, this.player, this.video);

  final String sourceJson;
  final String filename;
  final Player player;

  /// For a video: draws it, inline or in the mini player.
  final VideoController? video;

  /// Messages on screen showing it.
  int _shown = 0;
}

/// Speeds playback goes through, from the speed button.
const playbackSpeeds = [1.0, 1.25, 1.5, 2.0, 0.5, 0.75];

/// The attachments with players, and the one played last. Only one plays
/// at a time; once the message it's in is out of sight, it carries on in
/// the [MiniPlayer].
/// media_kit has been set up: off in tests, which have no libmpv, and in a
/// push's background run.
bool mediaPlayersReady = false;

class NowPlaying extends ChangeNotifier {
  NowPlaying._();

  static final instance = NowPlaying._();

  final _live = <String, PlayingMedia>{};
  final _following = <PlayingMedia, StreamSubscription<bool>>{};
  PlayingMedia? _current;

  /// The player [sourceJson] already has, as when its message scrolls back.
  PlayingMedia? find(String sourceJson) => _live[sourceJson];

  /// The one played last, while it's kept.
  PlayingMedia? get current => _current;

  /// What the mini player shows: the one played last, with its message out
  /// of sight.
  PlayingMedia? get detached => _current?._shown == 0 ? _current : null;

  /// A player for [sourceJson], opening what [media] gives: a stream or a
  /// downloaded file. One it already has is handed back.
  Future<PlayingMedia> open({
    required String sourceJson,
    required String filename,
    required bool video,
    required Future<Media> Function() media,
  }) async {
    if (_live[sourceJson] case final existing?) return existing;
    final player = Player();
    final playing = PlayingMedia._(sourceJson, filename, player, video ? VideoController(player) : null);
    _live[sourceJson] = playing;
    _following[playing] = player.stream.playing.listen((on) {
      if (on) _started(playing);
    });
    try {
      await proxyPlayer(player);
      await player.open(await media());
    } catch (_) {
      _drop(playing);
      rethrow;
    }
    return playing;
  }

  void _started(PlayingMedia playing) {
    final previous = _current;
    if (previous == playing) return;
    _current = playing;
    if (previous != null) {
      // One out of sight isn't coming back; one on screen just pauses.
      if (previous._shown == 0) {
        _drop(previous);
      } else {
        unawaited(previous.player.pause());
      }
    }
    _changed();
  }

  /// A message started showing [playing].
  void shown(PlayingMedia playing) {
    playing._shown++;
    _changed();
  }

  /// A message stopped showing [playing]: while it's playing it carries on
  /// in the mini player; otherwise it goes.
  void hidden(PlayingMedia playing) {
    playing._shown--;
    if (playing._shown > 0) return;
    if (playing == _current && playing.player.state.playing) {
      _changed();
    } else {
      _drop(playing);
    }
  }

  /// The mini player's close: stops it for good.
  void close(PlayingMedia playing) {
    if (playing._shown == 0) {
      _drop(playing);
    } else {
      unawaited(playing.player.pause());
    }
  }

  void _drop(PlayingMedia playing) {
    _live.remove(playing.sourceJson);
    _following.remove(playing)?.cancel();
    if (_current == playing) _current = null;
    unawaited(playing.player.dispose());
    _changed();
  }

  // Messages come and go while the tree is being built and torn down, when
  // nothing may rebuild; the mini player hears about it straight after.
  void _changed() => scheduleMicrotask(notifyListeners);
}

/// Cycles through [playbackSpeeds], showing the current one: "1×", "1.5×".
class SpeedButton extends StatelessWidget {
  const SpeedButton({super.key, required this.player, this.color});

  final Player player;
  final Color? color;

  static String label(double rate) => '${rate == rate.roundToDouble() ? rate.toInt() : rate}×';

  @override
  Widget build(BuildContext context) => StreamBuilder<double>(
    stream: player.stream.rate,
    initialData: player.state.rate,
    builder: (context, snap) {
      final rate = snap.data ?? 1;
      final next = playbackSpeeds[(playbackSpeeds.indexOf(rate) + 1) % playbackSpeeds.length];
      return TextButton(
        style: TextButton.styleFrom(
          minimumSize: const Size(44, 32),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          foregroundColor: color ?? context.colors.textMuted,
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
        onPressed: () => player.setRate(next),
        child: Tooltip(message: context.l.playbackSpeed, child: Text(label(rate))),
      );
    },
  );
}

/// What's playing with its message out of sight: a small card in the
/// corner with the video (if it is one), play/pause, speed and close.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key, this.nowPlaying});

  /// For tests; the app's own otherwise.
  final NowPlaying? nowPlaying;

  @override
  Widget build(BuildContext context) {
    final now = nowPlaying ?? NowPlaying.instance;
    return ListenableBuilder(
      listenable: now,
      builder: (context, _) {
        final playing = now.detached;
        if (playing == null) return const SizedBox.shrink();
        final c = context.colors;
        final video = playing.video;
        return Material(
          color: c.elevated,
          elevation: 8,
          shape: context.shapes.surface(10).copyWith(side: BorderSide(color: c.border)),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: 300,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (video != null)
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Video(controller: video, controls: NoVideoControls, fill: Colors.black),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 2, 4, 2),
                  child: Row(
                    children: [
                      StreamBuilder<bool>(
                        stream: playing.player.stream.playing,
                        initialData: playing.player.state.playing,
                        builder: (context, snap) {
                          final on = snap.data ?? false;
                          return IconButton(
                            tooltip: on ? context.l.pause : context.l.play,
                            onPressed: playing.player.playOrPause,
                            icon: Icon(on ? Icons.pause_rounded : Icons.play_arrow_rounded, color: c.text),
                          );
                        },
                      ),
                      Expanded(
                        child: Text(
                          playing.filename,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.text, fontWeight: FontWeight.w500, fontSize: 13),
                        ),
                      ),
                      SpeedButton(player: playing.player),
                      IconButton(
                        tooltip: context.l.close,
                        onPressed: () => now.close(playing),
                        icon: Icon(Icons.close_rounded, color: c.textMuted, size: 20),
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
