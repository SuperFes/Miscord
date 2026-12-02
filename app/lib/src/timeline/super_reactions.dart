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

  /// Our own, burst straight away rather than once the server has it.
  void sent(String eventId, String key) => add(SuperReaction(roomId: '', eventId: eventId, key: key, sender: me));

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
/// whatever is beneath; then [onDone].
class SuperBurst extends StatefulWidget {
  const SuperBurst({super.key, required this.emoji, required this.onDone});

  /// An emoji, or a custom emoji's `mxc://` URI.
  final String emoji;
  final VoidCallback onDone;

  static const duration = Duration(milliseconds: 1400);

  /// The space it flies through, centred where it starts.
  static const size = Size(360, 220);

  @override
  State<SuperBurst> createState() => _SuperBurstState();
}

class _SuperBurstState extends State<SuperBurst> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: SuperBurst.duration)
    ..forward().whenComplete(widget.onDone);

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
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final reach = constraints.maxWidth / 2;
          return AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = _controller.value;
              final out = Curves.easeOutCubic.transform(t);
              final fade = t < 0.6 ? 1.0 : 1 - (t - 0.6) / 0.4;
              return Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  // A glow where it starts.
                  Opacity(
                    opacity: (1 - t * 2).clamp(0, 1) * 0.7,
                    child: Container(
                      width: 40 + 80 * out,
                      height: 40 + 80 * out,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(colors: [superColors[0], superColors[1].withValues(alpha: 0)]),
                      ),
                    ),
                  ),
                  for (final (angle, distance, size, spin) in _pieces)
                    Transform.translate(
                      offset:
                          Offset(math.cos(angle), math.sin(angle) * 0.6) * reach * distance * out +
                          // A little fall as they fade.
                          Offset(0, 30 * t * t),
                      child: Transform.rotate(
                        angle: spin * t * math.pi,
                        child: Opacity(opacity: fade.clamp(0, 1), child: piece(22 * size * (0.6 + 0.4 * out))),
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
}
