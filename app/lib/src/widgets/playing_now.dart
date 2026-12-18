/// What someone's playing, as their rich presence says (MSC4544): a game
/// with how long it's been on, or a track with how far in it is.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../clock.dart';
import '../media.dart';
import '../profiles.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../l10n.dart';

/// "Playing HOG", "Listening to Song by Artist", "Live", for a line of its
/// own.
String playingLine(PlayingNow p) => p.live
    ? words.liveNow
    : p.game
    ? words.playing(p.name)
    : p.artist == null
    ? words.listeningTo(p.name)
    : 'Listening to ${p.name} by ${p.artist}';

/// The heading over it on a profile card.
String playingHeading(PlayingNow p) => p.live
    ? words.liveHeading
    : p.game
    ? 'PLAYING'
    : switch (p.app) {
        final app? => words.listeningOn(app.toUpperCase()),
        null => words.listeningToMusic,
      };

/// "1:05" or "1:02:05".
String _clockOf(Duration d) {
  final s = d.inSeconds.clamp(0, 359999);
  String two(int n) => n.toString().padLeft(2, '0');
  final h = s ~/ 3600, m = s % 3600 ~/ 60, sec = s % 60;
  return h > 0 ? '$h:${two(m)}:${two(sec)}' : '$m:${two(sec)}';
}

/// "for 2 hours", "for 25 minutes": how long a game's been on.
String _forHowLong(Duration d) => switch (d) {
  _ when d.inHours >= 2 => 'for ${d.inHours} hours',
  _ when d.inHours == 1 => 'for an hour',
  _ when d.inMinutes >= 2 => 'for ${d.inMinutes} minutes',
  _ => 'just now',
};

/// The side of the picture beside it.
const double _art = 56;

/// One of them, kept up to the second while it shows.
class PlayingNowView extends StatefulWidget {
  const PlayingNowView({super.key, required this.playing});

  final PlayingNow playing;

  @override
  State<PlayingNowView> createState() => _PlayingNowViewState();
}

class _PlayingNowViewState extends State<PlayingNowView> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    if (widget.playing.since != null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final p = widget.playing;
    final now = clock();
    DateTime? at(BigInt? ms) => ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms.toInt());
    final since = at(p.since), ends = at(p.ends);
    final muted = TextStyle(color: c.textMuted, fontSize: 13);
    final under = [
      if (p.live) ...[?p.app] else if (p.game) ...[?p.details] else ...[?p.artist, ?p.album],
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // The cover or the game's art, or what kind it is while there's none.
        ClipPath(
          clipper: ShapeBorderClipper(shape: context.shapes.surface(8)),
          child: SizedBox.square(
            dimension: _art,
            child: MxcImage(
              mxc: p.picture,
              size: _art,
              placeholder: ColoredBox(
                color: c.elevated,
                child: Icon(
                  p.live
                      ? Icons.sensors_rounded
                      : p.game
                      ? Icons.sports_esports_rounded
                      : Icons.music_note_rounded,
                  color: p.live ? c.mention : c.textMuted,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                p.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.text, fontSize: 14, fontWeight: FontWeight.w600),
              ),
              for (final line in under) Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
              if ((p.game || p.live) && since != null) Text(_forHowLong(now.difference(since)), style: muted),
              if (!p.game && !p.live && since != null && ends != null && ends.isAfter(since)) ...[
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: (now.difference(since).inMilliseconds / ends.difference(since).inMilliseconds).clamp(
                      0.0,
                      1.0,
                    ),
                    minHeight: 4,
                    backgroundColor: c.elevated,
                    color: c.text,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(_clockOf(now.difference(since)), style: muted.copyWith(fontSize: 11)),
                    const Spacer(),
                    Text(_clockOf(ends.difference(since)), style: muted.copyWith(fontSize: 11)),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Joining a friend's game, or listening along to their track: their
/// track's page in your own player, or else looking it up.
class PlayingActions extends StatelessWidget {
  const PlayingActions({super.key, required this.playing, this.onJoin, this.open = _openOutside});

  final PlayingNow playing;

  /// Asks to join; only offered where the game can be joined.
  final VoidCallback? onJoin;
  final void Function(Uri) open;

  static void _openOutside(Uri uri) => unawaited(launchUrl(uri, mode: LaunchMode.externalApplication));

  @override
  Widget build(BuildContext context) {
    final p = playing;
    final small = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 32)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 12)),
      visualDensity: VisualDensity.compact,
    );
    final search = [p.name, ?p.artist].join(' ');
    final buttons = <Widget>[
      if (p.game && p.join != null && onJoin != null)
        FilledButton.tonal(style: small, onPressed: onJoin, child: Text(context.l.join)),
      if (p.live && p.link != null)
        OutlinedButton.icon(
          key: const ValueKey('watch-stream'),
          style: small,
          onPressed: () => open(Uri.parse(p.link!)),
          icon: const Icon(Icons.live_tv_rounded, size: 16),
          label: Text(context.l.watchStream),
        ),
      if (!p.game && !p.live && p.link != null)
        OutlinedButton.icon(
          style: small,
          onPressed: () => open(Uri.parse(p.link!)),
          icon: const Icon(Icons.headphones_rounded, size: 16),
          label: Text(context.l.listenAlong),
        ),
      if (!p.game && !p.live && p.link == null)
        MenuAnchor(
          menuChildren: [
            for (final (site, url) in [
              ('Spotify', Uri.https('open.spotify.com', '/search/$search')),
              (context.l.youtubeMusic, Uri.https('music.youtube.com', '/search', {'q': search})),
            ])
              MenuItemButton(onPressed: () => open(url), child: Text(context.l.onLabel3(site))),
          ],
          builder: (context, menu, _) => OutlinedButton.icon(
            style: small,
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            icon: const Icon(Icons.search_rounded, size: 16),
            label: Text(context.l.findIt),
          ),
        ),
    ];
    if (buttons.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(spacing: 8, runSpacing: 8, children: buttons),
    );
  }
}

/// A small red LIVE beside someone's name while they stream, as their
/// profile says; nothing otherwise.
class LiveMark extends StatelessWidget {
  const LiveMark({super.key, required this.userId, this.size = 10});

  final String userId;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (!isLive(ProfileScope.maybeOf(context)?.of(userId), now: clock())) return const SizedBox.shrink();
    final c = context.colors;
    return Tooltip(
      message: context.l.streamingNow,
      child: Container(
        key: ValueKey('live-$userId'),
        margin: const EdgeInsets.only(left: 6),
        padding: EdgeInsets.symmetric(horizontal: size * 0.5, vertical: size * 0.1),
        decoration: ShapeDecoration(color: c.mention, shape: const StadiumBorder()),
        child: Text(
          words.liveMark,
          style: TextStyle(color: Colors.white, fontSize: size, fontWeight: FontWeight.w800, letterSpacing: 0.5),
        ),
      ),
    );
  }
}
