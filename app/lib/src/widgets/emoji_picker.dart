import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../emoji.dart';
import '../media.dart';
import '../recent_emoji.dart';
import '../rust/api/timeline_types.dart';
import '../emoji_style.dart';
import '../theme.dart';
import '../l10n.dart';

/// The picker's sections for Unicode's groups, in order, with their icons.
List<(EmojiGroup, IconData, String)> get emojiGroupTabs => <(EmojiGroup, IconData, String)>[
  (EmojiGroup.smileys, Icons.emoji_emotions_outlined, words.smileysEmotion),
  (EmojiGroup.people, Icons.waving_hand_outlined, words.peopleBody),
  (EmojiGroup.nature, Icons.pets_outlined, words.animalsNature),
  (EmojiGroup.food, Icons.local_pizza_outlined, words.foodDrink),
  (EmojiGroup.travel, Icons.directions_car_outlined, words.travelPlaces),
  (EmojiGroup.activities, Icons.sports_esports_outlined, words.activities),
  (EmojiGroup.objects, Icons.lightbulb_outline_rounded, words.objects),
  (EmojiGroup.symbols, Icons.favorite_border_rounded, words.symbols),
  (EmojiGroup.flags, Icons.flag_outlined, words.flags),
];

final Map<EmojiGroup, List<Emoji>> _byGroup = () {
  final groups = {for (final g in EmojiGroup.values) g: <Emoji>[]};
  for (final e in allEmoji) {
    groups[e.group]!.add(e);
  }
  return groups;
}();

/// Each emoji by its key, in every skin tone too.
final Map<String, Emoji> _byKey = {
  for (final e in allEmoji) ...{
    emojiKey(e.emoji): e,
    for (final skin in e.skins ?? const <String>[]) emojiKey(skin): e,
  },
};

/// The skin tone emoji are picked and suggested in, 1 to 5 light to dark,
/// or 0 for none: Discord's, on this device as Element keeps it.
final emojiSkinTone = ValueNotifier(0);
const _skinToneKey = 'emoji.skinTone';

Future<void> loadSkinTone() async {
  try {
    emojiSkinTone.value = ((await SharedPreferences.getInstance()).getInt(_skinToneKey) ?? 0).clamp(0, 5);
  } catch (e) {
    debugPrint('skin tone: $e');
  }
}

Future<void> setSkinTone(int tone) async {
  emojiSkinTone.value = tone;
  try {
    await (await SharedPreferences.getInstance()).setInt(_skinToneKey, tone);
  } catch (e) {
    debugPrint('skin tone: $e');
  }
}

/// The hand on the skin tone button, in each tone.
const _hand = Emoji(
  '✋',
  'raised hand',
  ['raised_hand'],
  EmojiGroup.people,
  '',
  skins: ['✋🏻', '✋🏼', '✋🏽', '✋🏾', '✋🏿'],
);
List<String> get _toneNames => [
  words.defaultLabel,
  words.light,
  words.mediumLight,
  words.medium,
  words.mediumDark,
  words.dark,
];

/// Wraps [builder]'s button in a popup emoji grid. Picking keeps the popup
/// open unless [closeOnPick] is set.
class EmojiPickerAnchor extends StatelessWidget {
  const EmojiPickerAnchor({
    super.key,
    required this.onPick,
    required this.builder,
    this.closeOnPick = true,
    this.packs = const [],
    this.onPickImage,
    this.onOpenChanged,
  });

  final ValueChanged<String> onPick;

  /// Told when the picker opens and closes.
  final ValueChanged<bool>? onOpenChanged;

  /// Custom emoji packs, shown first; picking one calls [onPickImage].
  final List<ImagePack> packs;
  final ValueChanged<PackImage>? onPickImage;
  final bool closeOnPick;
  final Widget Function(BuildContext context, VoidCallback toggle, bool open) builder;

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      style: const MenuStyle(padding: WidgetStatePropertyAll(EdgeInsets.zero)),
      onOpen: onOpenChanged == null ? null : () => onOpenChanged!(true),
      onClose: onOpenChanged == null ? null : () => onOpenChanged!(false),
      menuChildren: [
        Builder(
          builder: (context) => EmojiGrid(
            onPick: (emoji) {
              onPick(emoji);
              if (closeOnPick) MenuController.maybeOf(context)?.close();
            },
            packs: onPickImage == null ? const [] : packs,
            onPickImage: (image) {
              onPickImage?.call(image);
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

/// The emoji picker in a sheet from the bottom, as phones show it: from the
/// message menu, which has no room to open one beside a button. Closes on
/// a pick.
Future<void> showEmojiSheet(
  BuildContext context, {
  required ValueChanged<String> onPick,
  List<ImagePack> packs = const [],
  ValueChanged<PackImage>? onPickImage,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (sheet) => SafeArea(
    child: Padding(
      // Up with the keyboard, for searching.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(sheet).bottom),
      child: LayoutBuilder(
        builder: (context, box) => EmojiGrid(
          width: box.maxWidth,
          height: (MediaQuery.sizeOf(sheet).height * 0.6).clamp(300, 520),
          onPick: (emoji) {
            Navigator.pop(sheet);
            onPick(emoji);
          },
          packs: onPickImage == null ? const [] : packs,
          onPickImage: onPickImage == null
              ? null
              : (image) {
                  Navigator.pop(sheet);
                  onPickImage(image);
                },
        ),
      ),
    ),
  ),
);

class EmojiGrid extends StatefulWidget {
  const EmojiGrid({
    super.key,
    required this.onPick,
    this.packs = const [],
    this.onPickImage,
    this.width = 352,
    this.height = 400,
  });

  final ValueChanged<String> onPick;

  /// Its size: a popup's by default; a phone's sheet gives it the width.
  final double width;
  final double height;

  /// Custom emoji packs, as tabs before the standard categories.
  final List<ImagePack> packs;
  final ValueChanged<PackImage>? onPickImage;

  @override
  State<EmojiGrid> createState() => _EmojiGridState();
}

/// One run of the picker's list: what we use most, a custom pack, or a
/// Unicode group.
class _Section {
  const _Section(this.name, this.icon, this.count, this.cell);

  final String name;
  final Widget icon;
  final int count;
  final Widget Function(int) cell;
}

class _EmojiGridState extends State<EmojiGrid> {
  static const _columns = 8;
  static const _headerHeight = 30.0;
  static const _gridPadding = 6.0;

  final _scroll = ScrollController();
  final _search = TextEditingController();

  final _searchFocus = FocusNode();

  /// Escape closes the picker, as it would without the field. Caught before
  /// the focused widgets get it, as the field keeps it from the menu.
  bool _escape(KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.escape || !_searchFocus.hasFocus) {
      return false;
    }
    final menu = MenuController.maybeOf(context);
    if (menu == null) return false;
    menu.close();
    return true;
  }

  int _current = 0;
  double _cell = 38;

  /// The skin tones are open, under their button.
  bool _choosingTone = false;

  /// What we use most, as it stood when the picker opened: picking doesn't
  /// shuffle the row under the pointer. Null until the store has it.
  List<String>? _frequent;

  RecentEmojiStore? _recent;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final recent = RecentEmojiScope.maybeOf(context);
    if (recent != _recent) {
      _recent = recent;
      _frequent = null;
      // Another device may have used some since the last open.
      recent?.refresh();
    }
    if (_frequent == null && recent != null && recent.loaded) _frequent = recent.frequent();
  }

  void _toneChanged() => setState(() {});

  void _pick(String emoji) {
    _recent?.use(emoji);
    widget.onPick(emoji);
  }

  void _pickImage(PackImage image) {
    _recent?.use(image.url);
    widget.onPickImage?.call(image);
  }

  /// Where each section starts in the list, from the cell size.
  List<double> _starts = const [];

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_scrolled);
    emojiSkinTone.addListener(_toneChanged);
    HardwareKeyboard.instance.addHandler(_escape);
    _search.addListener(
      () => setState(() {
        // The list comes back from the top.
        if (_search.text.isNotEmpty) _current = 0;
      }),
    );
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_escape);
    emojiSkinTone.removeListener(_toneChanged);
    _scroll.dispose();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  List<ImagePack> get _packs => [
    for (final p in widget.packs)
      if (p.images.any((i) => i.emoticon)) p,
  ];

  void _scrolled() {
    final offset = _scroll.offset;
    var current = 0;
    for (final (i, start) in _starts.indexed) {
      if (start <= offset + 0.5) current = i;
    }
    if (current != _current) setState(() => _current = current);
  }

  void _jump(int section) {
    if (_search.text.isNotEmpty) _search.clear();
    setState(() => _current = section);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients || section >= _starts.length) return;
      _scroll.jumpTo(_starts[section].clamp(0, _scroll.position.maxScrollExtent));
      _current = section;
    });
  }

  bool get _touch => switch (Theme.of(context).platform) {
    TargetPlatform.android || TargetPlatform.iOS => true,
    _ => false,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final packs = _packs;
    final query = _search.text.trim().toLowerCase();
    final tone = emojiSkinTone.value;

    Widget imageCell(PackImage image) => Tooltip(
      message: ':${image.shortcode}:',
      waitDuration: const Duration(milliseconds: 400),
      child: InkWell(
        customBorder: context.shapes.control(6),
        onTap: () => _pickImage(image),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: HoverPlay(
            child: MxcImage(mxc: image.url, size: 28, fit: BoxFit.contain, placeholder: const SizedBox.shrink()),
          ),
        ),
      ),
    );

    // [shortcode] is between its colons already.
    Widget glyphCell(String emoji, String? shortcode) {
      final cell = InkWell(
        customBorder: context.shapes.control(6),
        onTap: () => _pick(emoji),
        child: Center(child: EmojiGlyph(emoji, size: 24)),
      );
      if (shortcode == null) return cell;
      return Tooltip(message: shortcode, waitDuration: const Duration(milliseconds: 400), child: cell);
    }

    Widget emojiCell(Emoji e) => glyphCell(e.inTone(tone), e.shortcodeInTone(tone));

    // What we use most, as cells: custom emoji only where this picker has
    // their pack, and Unicode's drawn as in the groups below.
    final images = {
      for (final p in packs)
        for (final i in p.images)
          if (i.emoticon) i.url: i,
    };
    final frequent = [
      for (final f in _frequent ?? const <String>[])
        if (f.startsWith('mxc://')) ?images[f] else f,
    ];
    Widget frequentCell(int i) => switch (frequent[i]) {
      final PackImage image => imageCell(image),
      final String emoji => switch (_byKey[emojiKey(emoji)]) {
        // As it was used, in whatever tone that was.
        final e? => () {
          final used = (e.skins ?? const []).indexWhere((t) => emojiKey(t) == emojiKey(emoji)) + 1;
          return glyphCell(e.inTone(used), e.shortcodeInTone(used));
        }(),
        null => glyphCell(emoji, null),
      },
      _ => const SizedBox.shrink(),
    };

    final sections = [
      if (frequent.isNotEmpty)
        _Section(context.l.frequentlyUsed, const Icon(Icons.schedule_rounded, size: 20), frequent.length, frequentCell),
      for (final p in packs)
        _Section(
          p.name,
          SizedBox.square(
            dimension: 22,
            child: ShapeClip(
              shape: context.shapes.surface(5),
              child: MxcImage(
                mxc: p.avatarUrl ?? p.images.firstWhere((i) => i.emoticon).url,
                size: 22,
                fit: BoxFit.contain,
                placeholder: Icon(Icons.emoji_emotions_outlined, size: 20, color: c.textFaint),
              ),
            ),
          ),
          p.images.where((i) => i.emoticon).length,
          (j) => imageCell(p.images.where((i) => i.emoticon).elementAt(j)),
        ),
      for (final (group, icon, name) in emojiGroupTabs)
        _Section(name, Icon(icon, size: 20), _byGroup[group]!.length, (j) => emojiCell(_byGroup[group]![j])),
    ];
    final current = query.isEmpty ? _current.clamp(0, sections.length - 1) : -1;

    Widget tab(int i) {
      final s = sections[i];
      final on = i == current;
      return Tooltip(
        message: s.name,
        child: InkWell(
          customBorder: context.shapes.control(6),
          onTap: () => _jump(i),
          child: Container(
            height: 30,
            margin: const EdgeInsets.only(bottom: 2),
            alignment: Alignment.center,
            decoration: ShapeDecoration(color: on ? c.selected : null, shape: context.shapes.control(6)),
            child: IconTheme.merge(
              data: IconThemeData(color: on ? c.text : c.textFaint),
              child: s.icon,
            ),
          ),
        ),
      );
    }

    SliverGrid grid(int count, Widget Function(int) cell) => SliverGrid(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: _columns),
      delegate: SliverChildBuilderDelegate((context, i) => cell(i), childCount: count),
    );

    Widget header(String name) => Container(
      height: _headerHeight,
      color: c.elevated,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.only(left: 6),
      child: Text(
        name.toUpperCase(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: c.textFaint, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.5),
      ),
    );

    // Searching: what matches, custom emoji first, with Enter taking the first.
    final matchedImages = query.isEmpty
        ? const <PackImage>[]
        : [
            for (final p in packs)
              for (final i in p.images)
                if (i.emoticon && i.shortcode.toLowerCase().contains(query.replaceAll(':', ''))) i,
          ];
    final matchedEmoji = query.isEmpty ? const <Emoji>[] : searchEmoji(query.replaceAll(':', ''), limit: 400);

    void pickFirst() {
      if (matchedImages.isNotEmpty) {
        _pickImage(matchedImages.first);
      } else if (matchedEmoji.isNotEmpty) {
        _pick(matchedEmoji.first.inTone(tone));
      }
    }

    final list = LayoutBuilder(
      builder: (context, constraints) {
        _cell = (constraints.maxWidth - 2 * _gridPadding) / _columns;
        final starts = <double>[];
        var at = 0.0;
        for (final s in sections) {
          starts.add(at);
          at += _headerHeight + (s.count / _columns).ceil() * _cell;
        }
        _starts = starts;
        if (query.isNotEmpty && matchedImages.isEmpty && matchedEmoji.isEmpty) {
          return Center(
            child: Text(context.l.noEmojiMatchThat, style: TextStyle(color: c.textMuted)),
          );
        }
        return CustomScrollView(
          // The menu around it scrolls too; both claiming the primary
          // controller breaks its scrollbar on phones.
          primary: false,
          controller: query.isEmpty ? _scroll : null,
          key: ValueKey(query.isEmpty),
          slivers: [
            if (query.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsets.all(_gridPadding),
                sliver: grid(
                  matchedImages.length + matchedEmoji.length,
                  (i) => i < matchedImages.length
                      ? imageCell(matchedImages[i])
                      : emojiCell(matchedEmoji[i - matchedImages.length]),
                ),
              )
            else ...[
              for (final s in sections)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: _gridPadding),
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      PinnedHeaderSliver(child: header(s.name)),
                      grid(s.count, s.cell),
                    ],
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: _gridPadding)),
            ],
          ],
        );
      },
    );

    Widget toneButton(int t, {required bool on, required String tooltip, required VoidCallback onTap}) => Tooltip(
      message: tooltip,
      child: InkWell(
        customBorder: context.shapes.control(6),
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: ShapeDecoration(color: on ? c.selected : null, shape: context.shapes.control(6)),
          child: EmojiGlyph(_hand.inTone(t), size: 22),
        ),
      ),
    );

    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: Stack(
        children: [
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _search,
                        focusNode: _searchFocus,
                        autofocus: !_touch,
                        textInputAction: TextInputAction.search,
                        onSubmitted: (_) => pickFirst(),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: context.l.findThePerfectEmoji,
                          prefixIcon: Icon(Icons.search_rounded, color: c.textFaint, size: 20),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    toneButton(
                      tone,
                      on: _choosingTone,
                      tooltip: context.l.skinTone,
                      onTap: () => setState(() => _choosingTone = !_choosingTone),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 42,
                      child: ListView(
                        primary: false,
                        padding: const EdgeInsets.fromLTRB(6, 4, 0, 6),
                        children: [for (var i = 0; i < sections.length; i++) tab(i)],
                      ),
                    ),
                    Expanded(child: list),
                  ],
                ),
              ),
            ],
          ),
          if (_choosingTone)
            Positioned(
              top: 46,
              right: 6,
              child: Material(
                color: c.elevated,
                elevation: 6,
                shadowColor: Colors.black54,
                shape: context.shapes.control(),
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var t = 0; t <= 5; t++)
                        toneButton(
                          t,
                          on: t == tone,
                          tooltip: _toneNames[t],
                          onTap: () {
                            setState(() => _choosingTone = false);
                            setSkinTone(t);
                          },
                        ),
                    ],
                  ),
                ),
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

  /// The fonts [_cache] was laid out with: a new emoji style lays out again.
  static List<String> _cachedFonts = const [];

  // No font family: emoji come from the emoji fonts either way.
  static TextPainter _layout(String emoji, double size) {
    final fonts = emojiFonts;
    if (!listEquals(fonts, _cachedFonts)) {
      for (final painter in _cache.values) {
        painter.dispose();
      }
      _cache.clear();
      _cachedFonts = fonts;
    }
    return _cache[(emoji, size)] ??= TextPainter(
      text: TextSpan(
        text: emoji,
        style: TextStyle(fontSize: size, height: 1.2, fontFamilyFallback: emojiFonts),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  /// Lays out the picker's emoji a few after each frame, in its order, so
  /// even the first scroll through it is quick. Takes a few seconds, early on.
  static void warmUp({double size = 24}) {
    final pending = [for (final e in allEmoji) e.emoji];
    final scheduler = SchedulerBinding.instance;
    void next(Duration _) {
      final count = pending.length < 12 ? pending.length : 12;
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
  bool hitTestSelf(Offset position) => true;

  @override
  void paint(PaintingContext context, Offset offset) => _painter.paint(context.canvas, offset);
}
