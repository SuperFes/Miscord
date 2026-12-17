import 'dart:async';

import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:material_ui/material_ui.dart';

import 'errors.dart';
import 'l10n.dart';
import 'media.dart';
import 'proxy.dart';
import 'rust/api/call_watch.dart';
import 'rust/api/client.dart';
import 'theme.dart';

/// What [WatchTogether] asks of the core; a fake in tests.
abstract interface class WatchBackend {
  /// Our participant's identity in the call.
  String? identity();

  /// Says what's watched (null: nothing) as change [seq], to everyone or
  /// to participant [to].
  Future<void> send(int seq, WatchState? state, {String? to});

  /// Asks the call what's being watched.
  Future<void> ask();

  Stream<WatchHeard> watch();

  /// What a link plays, and its title.
  Future<WatchLink> resolve(String link);
}

class RustWatchBackend implements WatchBackend {
  RustWatchBackend(this.client);

  final MiscordClient client;

  @override
  String? identity() => client.callIdentity();

  @override
  Future<void> send(int seq, WatchState? state, {String? to}) =>
      client.sendCallWatch(seq: BigInt.from(seq), state: state, to: to);

  @override
  Future<void> ask() => client.askCallWatch();

  @override
  Stream<WatchHeard> watch() => client.watchCallTogether();

  @override
  Future<WatchLink> resolve(String link) => client.resolveWatchLink(link: link);
}

/// Plays what's watched, here; [MediaKitWatchPlayer], or a fake in tests.
abstract interface class WatchPlayer {
  /// Opens [state]'s video, paused at its start.
  Future<void> open(WatchState state);
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration at);
  Duration get position;
  Duration get duration;
  bool get playing;

  /// Still opening, or waiting on the network.
  bool get buffering;
  Future<void> dispose();
}

/// A video played in step for everyone in the call, as Discord's Watch
/// Together; each of us streams it ourselves (core: call_watch.rs). Anyone
/// can start one, play, pause, move it along or stop it, and everyone's
/// follows. Where it's got to is counted on our own clock from when we
/// heard it, so nobody's clock needs to agree with anyone else's.
class WatchTogether extends ChangeNotifier {
  WatchTogether(this._backend, {required WatchPlayer Function() player, Duration Function()? clock})
    : _newPlayer = player,
      _clock = clock ?? _stopwatch() {
    _me = _backend.identity() ?? '';
    _sub = _backend.watch().listen(_heard, onError: (Object e) => debugPrint('watch together: $e'));
    unawaited(_backend.ask().catchError((Object e) => debugPrint('watch together: $e')));
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  static Duration Function() _stopwatch() {
    final watch = Stopwatch()..start();
    return () => watch.elapsed;
  }

  /// How far from where everyone is a playing video may drift before it's
  /// moved back into step; a paused one, a little.
  static const drift = Duration(milliseconds: 1500);
  static const pausedDrift = Duration(milliseconds: 500);

  /// How often whoever changed it last says where it's got to, while it
  /// plays.
  static const tellEvery = Duration(seconds: 5);

  final WatchBackend _backend;
  final WatchPlayer Function() _newPlayer;
  final Duration Function() _clock;
  late final String _me;
  StreamSubscription<WatchHeard>? _sub;
  Timer? _timer;

  int _seq = 0;
  WatchState? _state;

  /// Our clock's time as [_state] was heard or made.
  Duration _stateAt = Duration.zero;

  /// We made the latest change, so we say where it's got to.
  bool _ours = false;
  Duration _toldAt = Duration.zero;

  WatchPlayer? _player;

  /// The video [_player] has open.
  WatchState? _opened;
  bool _opening = false;
  String? _error;
  bool _disposed = false;

  /// What's watched, as of the latest change; null when nothing is.
  WatchState? get state => _state;

  /// Why it couldn't be played here.
  String? get error => _error;

  /// The player for the call's tile, once there's something on.
  WatchPlayer? get player => _player;

  /// Where everyone's video should be now.
  Duration get position {
    final state = _state;
    if (state == null) return Duration.zero;
    final at = Duration(milliseconds: state.positionMs.toInt());
    final now = state.playing ? at + (_clock() - _stateAt) : at;
    final length = _player?.duration ?? Duration.zero;
    return length > Duration.zero && now > length ? length : now;
  }

  /// Puts on a link for everyone: a video file, or a PeerTube video.
  Future<void> startLink(String link) async {
    final resolved = await _backend.resolve(link);
    _change(WatchState(title: resolved.title, url: resolved.url, playing: true, positionMs: BigInt.zero));
  }

  /// Puts on a video from the room for everyone, by its message's source.
  void startRoomVideo(String sourceJson, String filename) => _change(
    WatchState(title: filename, roomSource: sourceJson, filename: filename, playing: true, positionMs: BigInt.zero),
  );

  void play() => _changeWith(playing: true);
  void pause() => _changeWith(playing: false);
  void seek(Duration at) => _changeWith(at: at < Duration.zero ? Duration.zero : at);

  /// Stops it for everyone.
  void stop() => _change(null);

  void _changeWith({bool? playing, Duration? at}) {
    final state = _state;
    if (state == null) return;
    _change(_at(state, at ?? position, playing: playing ?? state.playing));
  }

  static WatchState _at(WatchState state, Duration at, {required bool playing}) => WatchState(
    url: state.url,
    roomSource: state.roomSource,
    filename: state.filename,
    title: state.title,
    playing: playing,
    positionMs: BigInt.from(at.inMilliseconds),
  );

  void _change(WatchState? state) {
    _seq++;
    _adopt(state);
    _ours = state != null;
    _toldAt = _clock();
    unawaited(_backend.send(_seq, state).catchError((Object e) => debugPrint('watch together: $e')));
  }

  void _adopt(WatchState? state) {
    _state = state;
    _stateAt = _clock();
    _ours = false;
    unawaited(_align());
    if (!_disposed) notifyListeners();
  }

  void _heard(WatchHeard heard) {
    switch (heard) {
      // A later change than ours wins; the same one again says where it's
      // got to (or is someone telling us, as we came).
      case WatchHeard_State(:final seq, :final state):
        final number = seq.toInt();
        if (number < _seq) return;
        _seq = number;
        _adopt(state);
      case WatchHeard_Ask(:final from):
        _tell(from);
      case WatchHeard_Joined(:final identity):
        _tell(identity);
    }
  }

  /// Tells [who], just come, what's on, if anything is.
  void _tell(String who) {
    final state = _state;
    if (state == null || who == _me) return;
    unawaited(
      _backend
          .send(_seq, _at(state, position, playing: state.playing), to: who)
          .catchError((Object e) => debugPrint('watch together: $e')),
    );
  }

  void _tick() {
    final state = _state;
    if (state != null && _ours && state.playing && _clock() - _toldAt >= tellEvery) {
      _toldAt = _clock();
      unawaited(
        _backend
            .send(_seq, _at(state, position, playing: true))
            .catchError((Object e) => debugPrint('watch together: $e')),
      );
    }
    unawaited(_align());
    if (state != null && !_disposed) notifyListeners();
  }

  /// Brings our player into step with everyone's.
  Future<void> _align() async {
    if (_opening || _disposed) return;
    final state = _state;
    if (state == null) {
      final player = _player;
      _player = null;
      _opened = null;
      _error = null;
      await player?.dispose();
      return;
    }
    if (!_same(_opened, state)) {
      _opening = true;
      _error = null;
      final old = _player;
      _player = null;
      await old?.dispose();
      final player = _newPlayer();
      _player = player;
      try {
        await player.open(state);
        _opened = state;
      } catch (e) {
        _error = errorText(e);
        _opened = state;
      } finally {
        _opening = false;
      }
      if (_disposed) {
        await player.dispose();
        return;
      }
      notifyListeners();
    }
    final player = _player;
    if (player == null || _error != null || player.buffering) return;
    final want = position;
    final off = (player.position - want).abs();
    if (state.playing) {
      if (off > drift) await player.seek(want);
      if (!player.playing) await player.play();
    } else {
      if (player.playing) await player.pause();
      if (off > pausedDrift) await player.seek(want);
    }
  }

  static bool _same(WatchState? a, WatchState b) =>
      a != null && a.url == b.url && a.roomSource == b.roomSource && a.title == b.title;

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    unawaited(_sub?.cancel());
    unawaited(_player?.dispose());
    _player = null;
    super.dispose();
  }
}

/// [WatchPlayer] through media_kit (libmpv), the video drawn by [video].
class MediaKitWatchPlayer implements WatchPlayer {
  MediaKitWatchPlayer(this._media);

  final MediaCache? _media;
  final player = Player();
  late final video = VideoController(player);

  @override
  Future<void> open(WatchState state) async {
    await proxyPlayer(player);
    final Media media;
    if (state.url case final url?) {
      media = Media(url);
    } else {
      final cache = _media;
      final source = state.roomSource;
      if (cache == null || source == null) throw StateError('nothing to play');
      final stream = await cache.loader.stream(source).catchError((Object _) => null);
      media = stream != null
          ? Media(stream.url, httpHeaders: {'Authorization': ?stream.authorization})
          : Media(await cache.file(source, state.filename ?? state.title));
    }
    await player.open(media, play: false);
  }

  @override
  Future<void> play() => player.play();

  @override
  Future<void> pause() => player.pause();

  @override
  Future<void> seek(Duration at) => player.seek(at);

  @override
  Duration get position => player.state.position;

  @override
  Duration get duration => player.state.duration;

  @override
  bool get playing => player.state.playing;

  @override
  bool get buffering => player.state.buffering;

  @override
  Future<void> dispose() => player.dispose();
}

/// The call's tile for what's watched together: the video, and controls
/// that move it along for everyone.
class WatchTile extends StatelessWidget {
  const WatchTile({super.key, required this.watch, this.compact = false});

  final WatchTogether watch;

  /// Picture-in-picture: the video alone.
  final bool compact;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: watch,
    builder: (context, _) {
      final state = watch.state;
      if (state == null) return const SizedBox.shrink();
      final player = watch.player;
      final picture = switch (player) {
        final MediaKitWatchPlayer p => Video(controller: p.video, controls: NoVideoControls, fill: Colors.black),
        _ => const ColoredBox(color: Colors.black),
      };
      if (compact) return picture;
      final c = context.colors;
      final length = player?.duration ?? Duration.zero;
      final at = watch.position;
      return Stack(
        fit: StackFit.expand,
        children: [
          picture,
          if (watch.error case final error?)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  context.l.couldntPlay(state.title, error),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Colors.black87, Colors.transparent],
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 2),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: state.playing ? context.l.pauseForEveryone : context.l.playForEveryone,
                      color: Colors.white,
                      icon: Icon(state.playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                      onPressed: state.playing ? watch.pause : watch.play,
                    ),
                    Text(_time(at), style: const TextStyle(color: Colors.white, fontSize: 12)),
                    Expanded(
                      child: Slider(
                        value: length > Duration.zero ? (at.inMilliseconds / length.inMilliseconds).clamp(0.0, 1.0) : 0,
                        activeColor: c.accent,
                        onChanged: length > Duration.zero
                            ? (v) => watch.seek(Duration(milliseconds: (v * length.inMilliseconds).round()))
                            : null,
                      ),
                    ),
                    Text(_time(length), style: const TextStyle(color: Colors.white, fontSize: 12)),
                    IconButton(
                      tooltip: context.l.stopWatchingForEveryone,
                      color: Colors.white,
                      icon: const Icon(Icons.stop_rounded),
                      onPressed: watch.stop,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  static String _time(Duration d) {
    final s = d.inSeconds;
    final hours = s ~/ 3600;
    final minutes = (s % 3600 ~/ 60).toString().padLeft(hours > 0 ? 2 : 1, '0');
    final seconds = (s % 60).toString().padLeft(2, '0');
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }
}

/// Asks for a link to watch together, and puts it on.
Future<void> showWatchTogetherDialog(BuildContext context, WatchTogether watch) => showDialog<void>(
  context: context,
  builder: (_) => _WatchDialog(watch: watch),
);

class _WatchDialog extends StatefulWidget {
  const _WatchDialog({required this.watch});

  final WatchTogether watch;

  @override
  State<_WatchDialog> createState() => _WatchDialogState();
}

class _WatchDialogState extends State<_WatchDialog> {
  final _link = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_link.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.watch.startLink(_link.text);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      title: Text(context.l.watchTogether),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l.watchTogetherExplained, style: TextStyle(color: c.textMuted, height: 1.4)),
            const SizedBox(height: 12),
            TextField(
              controller: _link,
              autofocus: true,
              enabled: !_busy,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(hintText: context.l.watchTogetherLinkHint, errorText: _error),
              onSubmitted: (_) => _start(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l.cancel)),
        FilledButton(onPressed: _busy ? null : _start, child: Text(context.l.watch)),
      ],
    );
  }
}
