import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../rust/api/types.dart' show SuperReaction;
import 'emotes.dart' show EmoteImage;

/// Super reactions heard this run: which reactions on which messages are
/// super, and a burst for each as it arrives.
class SuperReactions {
  SuperReactions(this.me);

  /// Our user ID, for our own as we send them.
  final String me;

  final _bursts = StreamController<SuperReaction>.broadcast();
  final _remembered = StreamController<Set<String>>.broadcast();

  /// Event ID to the keys reacted with as super, with who by.
  final _seen = <String, Map<String, Set<String>>>{};

  /// Each super reaction once, as it comes in.
  Stream<SuperReaction> get bursts => _bursts.stream;

  /// Notes [reaction] and bursts it, unless it's one already heard, as
  /// when our own comes back from the server after bursting as we sent it.
  void add(SuperReaction reaction) {
    final senders = _seen.putIfAbsent(reaction.eventId, () => {}).putIfAbsent(reaction.key, () => {});
    if (senders.add(reaction.sender)) _bursts.add(reaction);
  }

  /// The messages whose reactions [remember] found super, to redraw.
  Stream<Set<String>> get remembered => _remembered.stream;

  /// Notes super reactions sent earlier, which the timeline doesn't keep
  /// (as after a restart), without bursting them.
  void remember(Iterable<SuperReaction> reactions) {
    final changed = <String>{};
    for (final r in reactions) {
      if (_seen.putIfAbsent(r.eventId, () => {}).putIfAbsent(r.key, () => {}).add(r.sender)) changed.add(r.eventId);
    }
    if (changed.isNotEmpty) _remembered.add(changed);
  }

  /// Our own, burst straight away rather than once the server has it;
  /// [upgraded] when it takes the place of our plain reaction.
  void sent(String eventId, String key, {bool upgraded = false}) =>
      add(SuperReaction(roomId: '', eventId: eventId, key: key, sender: me, upgraded: upgraded));

  /// Whether anyone reacted to [eventId] with [key] as a super reaction.
  bool isSuper(String eventId, String key) => _seen[eventId]?[key]?.isNotEmpty ?? false;

  void dispose() {
    _bursts.close();
    _remembered.close();
  }
}

class SuperReactionScope extends InheritedWidget {
  const SuperReactionScope({super.key, required this.reactions, required super.child});

  final SuperReactions reactions;

  static SuperReactions? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SuperReactionScope>()?.reactions;

  /// The store, without depending on it (outside a build).
  static SuperReactions? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SuperReactionScope>()?.reactions;

  @override
  bool updateShouldNotify(SuperReactionScope oldWidget) => oldWidget.reactions != reactions;
}

/// The colours a super reaction is drawn in, Discord's sparkle.
const superColors = [Color(0xFFFF73FA), Color(0xFFFFC94D), Color(0xFF6AE3FF)];

/// A burst of [emoji] flying out from the middle and fading, once, over
/// whatever is beneath; then [onDone]. An [upgrade] (a plain reaction made
/// super) levels up first: rings sweep out and sparks rise from the
/// reaction, then it bursts.
class SuperBurst extends StatefulWidget {
  const SuperBurst({super.key, required this.emoji, required this.onDone, this.upgrade = false});

  /// An emoji, or a custom emoji's `mxc://` URI.
  final String emoji;
  final VoidCallback onDone;
  final bool upgrade;

  static const duration = Duration(milliseconds: 1400);

  /// An upgrade's, the level-up before the burst included.
  static const upgradeDuration = Duration(milliseconds: 2000);

  /// The share of an upgrade's time that the level-up takes.
  static const _levelUp = 0.3;

  /// The space it flies through, centred where it starts.
  static const size = Size(360, 220);

  @override
  State<SuperBurst> createState() => _SuperBurstState();
}

class _SuperBurstState extends State<SuperBurst> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: widget.upgrade ? SuperBurst.upgradeDuration : SuperBurst.duration,
  )..forward().whenComplete(widget.onDone);

  /// Rising sparks of an upgrade: across, how fast, size and colour.
  late final List<(double, double, double, Color)> _sparks = () {
    final random = math.Random(widget.emoji.hashCode ^ 0x5eed);
    return [
      for (var i = 0; i < 10; i++)
        (
          (random.nextDouble() - 0.5) * 70,
          0.7 + random.nextDouble() * 0.6,
          8 + random.nextDouble() * 8,
          superColors[i % superColors.length],
        ),
    ];
  }();

  /// Each piece's direction, distance, size and spin, the same for every
  /// frame of one burst.
  late final List<(double, double, double, double)> _pieces = () {
    final random = math.Random(widget.emoji.hashCode);
    return [
      for (var i = 0; i < 14; i++)
        (
          i / 14 * math.pi * 2 + random.nextDouble() * 0.4,
          0.55 + random.nextDouble() * 0.45,
          0.7 + random.nextDouble() * 0.6,
          (random.nextDouble() - 0.5) * 2,
        ),
    ];
  }();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final custom = widget.emoji.startsWith('mxc://');
    Widget piece(double size) => custom
        ? EmoteImage(url: widget.emoji, alt: '', size: size)
        : Text(widget.emoji, style: TextStyle(fontSize: size * 0.85, height: 1));
    // Each piece is built once, at its full size, and only moved, turned
    // and scaled from frame to frame: laying an emoji out again at a new
    // size every frame was most of the burst's cost.
    final pieces = [for (final (_, _, size, _) in _pieces) piece(22 * size)];
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final reach = constraints.maxWidth / 2;
          return AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final all = _controller.value;
              // An upgrade's level-up, 0 to 1, then the burst's own time.
              final up = widget.upgrade ? (all / SuperBurst._levelUp).clamp(0.0, 1.0) : 1.0;
              final t = widget.upgrade
                  ? ((all - SuperBurst._levelUp * 0.6) / (1 - SuperBurst._levelUp * 0.6)).clamp(0.0, 1.0)
                  : all;
              final out = Curves.easeOutCubic.transform(t);
              final fade = t < 0.6 ? 1.0 : 1 - (t - 0.6) / 0.4;
              final glow = (1 - t * 2).clamp(0.0, 1.0) * 0.7;
              return Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  if (widget.upgrade && up < 1) ..._levelUpPieces(up),
                  // A glow where it starts, faded in its colours rather
                  // than through a layer of its own.
                  if (glow > 0)
                    Container(
                      width: 40 + 80 * out,
                      height: 40 + 80 * out,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            superColors[0].withValues(alpha: superColors[0].a * glow),
                            superColors[1].withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  if (t > 0 && fade > 0)
                    // One layer fades them all, as they fade together.
                    Opacity(
                      opacity: fade.clamp(0.0, 1.0),
                      child: Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.center,
                        children: [
                          for (final (i, (angle, distance, _, spin)) in _pieces.indexed)
                            Transform(
                              alignment: Alignment.center,
                              transform:
                                  Matrix4.translationValues(
                                      math.cos(angle) * reach * distance * out,
                                      math.sin(angle) * 0.6 * reach * distance * out +
                                          // A little fall as they fade.
                                          30 * t * t,
                                      0,
                                    )
                                    ..rotateZ(spin * t * math.pi)
                                    ..multiply(Matrix4.diagonal3Values(0.6 + 0.4 * out, 0.6 + 0.4 * out, 1)),
                              child: pieces[i],
                            ),
                        ],
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  /// The level-up: two rings sweeping out in the sparkle's colours, and
  /// sparks rising and fading, at [up] of the way.
  List<Widget> _levelUpPieces(double up) {
    final ring = Curves.easeOutCubic.transform(up);
    final fade = (1 - up).clamp(0.0, 1.0);
    return [
      for (final (i, color) in [superColors[0], superColors[2]].indexed)
        Container(
          width: 24 + (70 + i * 30) * ring,
          height: 24 + (70 + i * 30) * ring,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: color.withValues(alpha: color.a * fade * 0.9),
              width: 3 - 2 * up,
            ),
          ),
        ),
      for (final (dx, speed, size, color) in _sparks)
        Transform.translate(
          offset: Offset(dx * ring, -90 * speed * ring),
          child: Icon(
            Icons.auto_awesome,
            size: size,
            color: color.withValues(alpha: color.a * fade),
          ),
        ),
    ];
  }
}
