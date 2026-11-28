import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// A curated emoji set by category. Not the full Unicode list: enough for
/// everyday reactions until we ship a searchable picker with names.
const emojiCategories = <(IconData, String, List<String>)>[
  (
    Icons.emoji_emotions_outlined,
    'Smileys',
    [
      '😀', '😃', '😄', '😁', '😆', '😅', '🤣', '😂', '🙂', '🙃', '😉', '😊', '😇', '🥰', '😍', '🤩', //
      '😘', '😗', '😚', '😋', '😛', '😜', '🤪', '😝', '🤑', '🤗', '🤭', '🤫', '🤔', '🤐', '🤨', '😐', //
      '😑', '😶', '😏', '😒', '🙄', '😬', '😮‍💨', '🤥', '😌', '😔', '😪', '🤤', '😴', '😷', '🤒', '🤕', //
      '🤢', '🤮', '🥵', '🥶', '🥴', '😵', '🤯', '🤠', '🥳', '😎', '🤓', '🧐', '😕', '😟', '🙁', '😮', //
      '😯', '😲', '😳', '🥺', '😦', '😧', '😨', '😰', '😥', '😢', '😭', '😱', '😖', '😣', '😞', '😓', //
      '😩', '😫', '🥱', '😤', '😡', '😠', '🤬', '😈', '👿', '💀', '☠️', '💩', '🤡', '👻', '👽', '🤖',
    ],
  ),
  (
    Icons.waving_hand_outlined,
    'People',
    [
      '👋', '🤚', '🖐️', '✋', '🖖', '👌', '🤌', '🤏', '✌️', '🤞', '🤟', '🤘', '🤙', '👈', '👉', '👆', //
      '👇', '☝️', '👍', '👎', '✊', '👊', '🤛', '🤜', '👏', '🙌', '👐', '🤲', '🤝', '🙏', '✍️', '💪', //
      '🧠', '👀', '👁️', '👅', '👄', '🫶', '🙋', '🙆', '🙅', '🤷', '🤦', '💁', '🙇', '🧑‍💻', '🧙', '🥷',
    ],
  ),
  (
    Icons.favorite_border_rounded,
    'Symbols',
    [
      '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍', '🤎', '💔', '❣️', '💕', '💞', '💓', '💗', '💖', //
      '💘', '💝', '💯', '💢', '💥', '💫', '💦', '💨', '🕳️', '💬', '💭', '💤', '✅', '❌', '❓', '❗', //
      '⚠️', '🚫', '⭐', '🌟', '✨', '⚡', '🔥', '🎵', '➕', '➖', '✔️', '🔴', '🟢', '🔵', '🟡', '🟣',
    ],
  ),
  (
    Icons.pets_outlined,
    'Nature',
    [
      '🐶', '🐱', '🐭', '🐹', '🐰', '🦊', '🐻', '🐼', '🐨', '🐯', '🦁', '🐮', '🐷', '🐸', '🐵', '🙈', //
      '🙉', '🙊', '🐔', '🐧', '🐦', '🦆', '🦅', '🦉', '🐺', '🐗', '🐴', '🦄', '🐝', '🐛', '🦋', '🐌', //
      '🐢', '🐍', '🦖', '🐙', '🦀', '🐬', '🐳', '🦈', '🌵', '🌲', '🌴', '🍀', '🍁', '🌸', '🌻', '🌈',
    ],
  ),
  (
    Icons.local_pizza_outlined,
    'Food',
    [
      '🍏', '🍎', '🍐', '🍊', '🍋', '🍌', '🍉', '🍇', '🍓', '🫐', '🍒', '🍑', '🥭', '🍍', '🥥', '🥝', //
      '🍅', '🥑', '🌶️', '🌽', '🥕', '🥐', '🍞', '🧀', '🥚', '🍳', '🥓', '🍔', '🍟', '🍕', '🌭', '🌮', //
      '🍜', '🍣', '🍩', '🍪', '🎂', '🍰', '🍫', '🍿', '☕', '🍵', '🧃', '🍺', '🍻', '🍷', '🥃', '🧉',
    ],
  ),
  (
    Icons.sports_esports_outlined,
    'Activities',
    [
      '⚽', '🏀', '🏈', '⚾', '🎾', '🏐', '🎱', '🏓', '🥊', '🎯', '🎮', '🕹️', '🎲', '🧩', '♟️', '🎨', //
      '🎬', '🎤', '🎧', '🎸', '🎹', '🥁', '🎉', '🎊', '🎈', '🎁', '🏆', '🥇', '🥈', '🥉', '🏅', '🎖️', //
      '💻', '🖥️', '⌨️', '🖱️', '📱', '🔋', '💾', '📷', '🔍', '💡', '📚', '✏️', '📌', '🔒', '🔑', '🚀',
    ],
  ),
];

/// Wraps [builder]'s button in a popup emoji grid. Picking keeps the popup
/// open unless [closeOnPick] is set.
class EmojiPickerAnchor extends StatelessWidget {
  const EmojiPickerAnchor({super.key, required this.onPick, required this.builder, this.closeOnPick = true});

  final ValueChanged<String> onPick;
  final bool closeOnPick;
  final Widget Function(BuildContext context, VoidCallback toggle, bool open) builder;

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      style: const MenuStyle(padding: WidgetStatePropertyAll(EdgeInsets.zero)),
      menuChildren: [
        Builder(
          builder: (context) => EmojiGrid(
            onPick: (emoji) {
              onPick(emoji);
              if (closeOnPick) MenuController.maybeOf(context)?.close();
            },
          ),
        ),
      ],
      builder: (context, controller, _) =>
          builder(context, () => controller.isOpen ? controller.close() : controller.open(), controller.isOpen),
    );
  }
}

class EmojiGrid extends StatefulWidget {
  const EmojiGrid({super.key, required this.onPick});

  final ValueChanged<String> onPick;

  @override
  State<EmojiGrid> createState() => _EmojiGridState();
}

class _EmojiGridState extends State<EmojiGrid> {
  int _category = 0;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (_, label, emoji) = emojiCategories[_category];
    return SizedBox(
      width: 352,
      height: 340,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
            child: Row(
              children: [
                for (final (i, (icon, name, _)) in emojiCategories.indexed)
                  Expanded(
                    child: Tooltip(
                      message: name,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => setState(() => _category = i),
                        child: Container(
                          height: 34,
                          decoration: BoxDecoration(
                            color: i == _category ? c.selected : null,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Icon(icon, size: 20, color: i == _category ? c.text : c.textFaint),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                label.toUpperCase(),
                style: TextStyle(color: c.textFaint, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.5),
              ),
            ),
          ),
          Expanded(
            child: GridView.count(
              crossAxisCount: 8,
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
              children: [
                for (final e in emoji)
                  InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () => widget.onPick(e),
                    child: Center(child: EmojiGlyph(e, size: 24)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One emoji, drawn from a layout kept for the whole run. Shaping an emoji
/// means searching the system's fallback fonts, which made every open of the
/// picker and every category switch stall; this way each one is laid out once.
class EmojiGlyph extends LeafRenderObjectWidget {
  const EmojiGlyph(this.emoji, {super.key, this.size = 24});

  final String emoji;
  final double size;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderEmojiGlyph(_layout(emoji, size));

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderEmojiGlyph).painter = _layout(emoji, size);

  static final _cache = <(String, double), TextPainter>{};

  // No font family: emoji come from the system's emoji font either way.
  static TextPainter _layout(String emoji, double size) => _cache[(emoji, size)] ??= TextPainter(
    text: TextSpan(
      text: emoji,
      style: TextStyle(fontSize: size, height: 1.2, fontFamilyFallback: const ['Noto Color Emoji']),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  /// Lays out the picker's emoji a few after each frame, so even the first
  /// look at a category is quick. Takes a few dozen frames, early on.
  static void warmUp({double size = 24}) {
    final pending = [for (final (_, _, emoji) in emojiCategories) ...emoji];
    final scheduler = SchedulerBinding.instance;
    void next(Duration _) {
      final count = pending.length < 8 ? pending.length : 8;
      for (final e in pending.take(count)) {
        _layout(e, size);
      }
      pending.removeRange(0, count);
      if (pending.isEmpty) return;
      scheduler.addPostFrameCallback(next);
      scheduler.scheduleFrame();
    }

    scheduler.addPostFrameCallback(next);
  }
}

class _RenderEmojiGlyph extends RenderBox {
  _RenderEmojiGlyph(this._painter);

  TextPainter _painter;
  set painter(TextPainter value) {
    if (identical(value, _painter)) return;
    _painter = value;
    markNeedsLayout();
  }

  @override
  void performLayout() => size = constraints.constrain(_painter.size);

  @override
  void paint(PaintingContext context, Offset offset) => _painter.paint(context.canvas, offset);
}
