import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../rust/api/types.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import 'timeline_controller.dart';
import '../l10n.dart';

/// Height of the strip under the message box. Kept when nobody is typing so
/// the box doesn't jump.
const typingStripHeight = 24.0;

/// Discord's "Mira is typing…" line under the message box (on a phone,
/// over the messages just above it).
class TypingIndicator extends StatelessWidget {
  const TypingIndicator({super.key, required this.controller, this.memberOf, this.overlay = false});

  final TimelineController controller;
  final Member? Function(String userId)? memberOf;

  /// Over the messages: fades them out behind the line while it shows.
  final bool overlay;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: typingStripHeight,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          final names = [for (final id in controller.typing) displayName(id, memberOf?.call(id)?.name)];
          if (names.isEmpty) return const SizedBox.shrink();
          final line = Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 16, 0),
            child: Row(
              children: [
                const TypingDots(),
                const SizedBox(width: 6),
                Expanded(child: TypingText(names: names)),
              ],
            ),
          );
          if (!overlay) return line;
          final chat = context.colors.chat;
          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [chat.withValues(alpha: 0), chat.withValues(alpha: 0.92), chat],
                stops: const [0, 0.45, 1],
              ),
            ),
            child: line,
          );
        },
      ),
    );
  }
}

/// "**Mira** is typing…", "**Mira** and **Theo** are typing…", up to three
/// names, then "Several people are typing…".
class TypingText extends StatelessWidget {
  const TypingText({super.key, required this.names});

  final List<String> names;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bold = TextStyle(color: c.text, fontWeight: FontWeight.w700);
    final spans = <InlineSpan>[];
    if (names.length > 3) {
      spans.add(TextSpan(text: context.l.severalPeople, style: bold));
      spans.add(TextSpan(text: context.l.areTyping));
    } else {
      for (var i = 0; i < names.length; i++) {
        if (i > 0) spans.add(TextSpan(text: i == names.length - 1 ? ' and ' : ', '));
        spans.add(TextSpan(text: names[i], style: bold));
      }
      spans.add(TextSpan(text: names.length == 1 ? context.l.isTyping : context.l.areTyping));
    }
    return Text.rich(
      TextSpan(children: spans),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: c.textMuted, fontSize: 12.5),
    );
  }
}

/// Three dots that pulse in turn.
class TypingDots extends StatefulWidget {
  const TypingDots({super.key});

  @override
  State<TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<TypingDots> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = context.colors.text;
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [for (var i = 0; i < 3; i++) _dot(color, (_anim.value - i * 0.15) % 1.0)],
      ),
    );
  }

  /// A dot at [phase] (0–1) of its cycle: it swells and brightens in the
  /// first half and rests in the second.
  Widget _dot(Color color, double phase) {
    final t = phase < 0.5 ? math.sin(phase * 2 * math.pi) : 0.0;
    final lift = t.clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1.5),
      child: Transform.scale(
        scale: 0.8 + 0.25 * lift,
        child: Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.35 + 0.65 * lift),
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}
