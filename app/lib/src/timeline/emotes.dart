import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import '../media.dart';
import '../theme.dart';
import '../rust/api/timeline_types.dart';

/// A custom emoji in a message: its `:shortcode:` text and image.
typedef Emote = ({String alt, String url});

final _img = RegExp(r'<img\s[^>]*>', caseSensitive: false);
String? _attr(String tag, String name) {
  final m = RegExp('\\b$name=(?:"([^"]*)"|\'([^\']*)\')', caseSensitive: false).firstMatch(tag);
  return m == null ? null : m[1] ?? m[2];
}

String _unescape(String s) =>
    s.replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&quot;', '"').replaceAll('&amp;', '&');

/// Custom emoji in an HTML body, which other clients send as
/// `<img data-mx-emoticon src="mxc://…" alt=":name:">`.
List<Emote> htmlEmotes(String? html) {
  if (html == null || !html.contains('<img')) return const [];
  return [
    for (final m in _img.allMatches(html))
      if (m[0]!.contains('data-mx-emoticon'))
        if ((_attr(m[0]!, 'src'), _attr(m[0]!, 'alt') ?? _attr(m[0]!, 'title')) case (final src?, final alt?)
            when src.startsWith('mxc://') && alt.trim().isNotEmpty)
          (alt: _unescape(alt).trim(), url: src),
  ];
}

/// Whether a message is only custom emoji, emoji and spaces, so it's shown big.
bool onlyEmotes(String body, List<Emote> emotes) {
  if (emotes.isEmpty) return false;
  var rest = body;
  for (final e in emotes) {
    rest = rest.replaceAll(e.alt, '');
  }
  rest = rest.replaceAll(RegExp(r'\s'), '');
  // What's left must be emoji, which have no letters, digits or punctuation.
  return !RegExp(r'[\p{L}\p{N}\p{P}]', unicode: true).hasMatch(rest);
}

/// Replaces the [emotes]' `:shortcode:` text in a plain body with `emote`
/// elements for [EmoteBuilder].
class EmoteSyntax extends md.InlineSyntax {
  EmoteSyntax(List<Emote> emotes) : _byAlt = {for (final e in emotes) e.alt: e.url}, super(_pattern(emotes));

  final Map<String, String> _byAlt;

  static String _pattern(List<Emote> emotes) {
    final alts = emotes.map((e) => e.alt).toSet().toList()..sort((a, b) => b.length - a.length);
    return '(${alts.map(RegExp.escape).join('|')})';
  }

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final url = _byAlt[match[1]!];
    if (url == null) return false;
    parser.addNode(
      md.Element.text('emote', match[1]!)
        ..attributes['src'] = url
        ..attributes['alt'] = match[1]!,
    );
    return true;
  }
}

/// Draws `emote` elements as inline images, [size] tall.
class EmoteBuilder extends MarkdownElementBuilder {
  EmoteBuilder({this.size = 22});

  final double size;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final alt = element.attributes['alt'] ?? '';
    return Text.rich(
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: EmoteImage(url: element.attributes['src'] ?? '', alt: alt, size: size),
      ),
    );
  }
}

/// A custom emoji, with its shortcode as a tooltip and as the fallback.
class EmoteImage extends StatelessWidget {
  const EmoteImage({super.key, required this.url, required this.alt, this.size = 22});

  final String url;
  final String alt;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: alt,
      waitDuration: const Duration(milliseconds: 400),
      child: SizedBox(
        height: size,
        width: size,
        child: MxcImage(
          mxc: url,
          size: size,
          fit: BoxFit.contain,
          placeholder: Center(
            child: Text(
              alt,
              maxLines: 1,
              overflow: TextOverflow.clip,
              style: TextStyle(fontSize: size * 0.4),
            ),
          ),
        ),
      ),
    );
  }
}

/// Every custom emoji usable here, first pack first, one per shortcode.
List<PackImage> emoticonsOf(List<ImagePack> packs) {
  final seen = <String>{};
  return [
    for (final p in packs)
      for (final i in p.images)
        if (i.emoticon && seen.add(i.shortcode)) i,
  ];
}

/// Every sticker usable here, by pack.
List<(ImagePack, List<PackImage>)> stickersOf(List<ImagePack> packs) => [
  for (final p in packs)
    if (p.images.where((i) => i.sticker).toList() case final stickers when stickers.isNotEmpty) (p, stickers),
];

/// The custom emoji [text] uses, shortcode → `mxc://` URI, for sending.
Map<String, String> emotesIn(String text, List<ImagePack> packs) {
  if (!text.contains(':') || packs.isEmpty) return const {};
  final byCode = {for (final i in emoticonsOf(packs)) i.shortcode: i.url};
  return {
    for (final m in RegExp(r':([^\s:]+):').allMatches(text))
      if (byCode.containsKey(m[1]!)) m[1]!: byCode[m[1]!]!,
  };
}

/// Finds which custom emoji a reaction key (an `mxc://` URI) is.
PackImage? emoteByUrl(List<ImagePack> packs, String url) {
  for (final p in packs) {
    for (final i in p.images) {
      if (i.url == url) return i;
    }
  }
  return null;
}

/// Wraps [builder]'s button in a popup of the stickers in [packs]; picking
/// one sends it and closes the popup.
class StickerPickerAnchor extends StatelessWidget {
  const StickerPickerAnchor({super.key, required this.packs, required this.onPick, required this.builder});

  final List<(ImagePack, List<PackImage>)> packs;
  final ValueChanged<PackImage> onPick;
  final Widget Function(BuildContext context, VoidCallback toggle, bool open) builder;

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      style: const MenuStyle(padding: WidgetStatePropertyAll(EdgeInsets.zero)),
      menuChildren: [
        Builder(
          builder: (context) => StickerGrid(
            packs: packs,
            onPick: (image) {
              MenuController.maybeOf(context)?.close();
              onPick(image);
            },
          ),
        ),
      ],
      builder: (context, controller, _) =>
          builder(context, () => controller.isOpen ? controller.close() : controller.open(), controller.isOpen),
    );
  }
}

class StickerGrid extends StatefulWidget {
  const StickerGrid({super.key, required this.packs, required this.onPick});

  final List<(ImagePack, List<PackImage>)> packs;
  final ValueChanged<PackImage> onPick;

  @override
  State<StickerGrid> createState() => _StickerGridState();
}

class _StickerGridState extends State<StickerGrid> {
  int _pack = 0;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final selected = _pack.clamp(0, widget.packs.length - 1);
    final (pack, stickers) = widget.packs[selected];
    return SizedBox(
      width: 360,
      height: 360,
      child: Column(
        children: [
          if (widget.packs.length > 1)
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
                children: [
                  for (final (i, (p, s)) in widget.packs.indexed)
                    Tooltip(
                      message: p.name,
                      child: InkWell(
                        customBorder: context.shapes.control(6),
                        onTap: () => setState(() => _pack = i),
                        child: Container(
                          width: 38,
                          padding: const EdgeInsets.all(5),
                          decoration: ShapeDecoration(
                            color: i == selected ? c.onSurface.withValues(alpha: 0.12) : null,
                            shape: context.shapes.control(6),
                          ),
                          child: MxcImage(
                            mxc: p.avatarUrl ?? s.first.url,
                            size: 28,
                            fit: BoxFit.contain,
                            placeholder: const SizedBox.shrink(),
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
                pack.name.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: c.onSurface.withValues(alpha: 0.55),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
          Expanded(
            child: GridView.count(
              // The menu around it scrolls too; both claiming the primary
              // controller breaks its scrollbar on phones.
              primary: false,
              crossAxisCount: 4,
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
              children: [
                for (final s in stickers)
                  Tooltip(
                    message: s.body ?? ':${s.shortcode}:',
                    waitDuration: const Duration(milliseconds: 400),
                    child: InkWell(
                      customBorder: context.shapes.control(),
                      onTap: () => widget.onPick(s),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: HoverPlay(
                          child: MxcImage(
                            mxc: s.url,
                            size: 80,
                            fit: BoxFit.contain,
                            placeholder: const SizedBox.shrink(),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
