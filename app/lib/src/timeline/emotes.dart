import 'dart:convert';

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import '../media.dart';
import '../theme.dart';
import '../rust/api/timeline_types.dart';

/// Draws `emote` elements as inline images, [size] tall; [onTap] gets the
/// picture's URL and alt text.
class EmoteBuilder extends MarkdownElementBuilder {
  EmoteBuilder({this.size = 22, this.onTap});

  final double size;
  final void Function(String url, String alt)? onTap;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    return Text.rich(WidgetSpan(alignment: PlaceholderAlignment.middle, child: emote(element)));
  }

  /// The picture of an `emote` element, opening its card when tapped.
  Widget emote(md.Element element) {
    final alt = element.attributes['alt'] ?? '';
    final url = element.attributes['src'] ?? '';
    final image = EmoteImage(url: url, alt: alt, size: size);
    return switch (onTap) {
      final tap? when url.startsWith('mxc://') => MouseRegion(
        cursor: SystemMouseCursors.click,
        // Read as its shortcode, in the text's flow; its card is a
        // pointer's extra, not a stop for Tab on every emoji.
        child: GestureDetector(excludeFromSemantics: true, onTap: () => tap(url, alt), child: image),
      ),
      _ => image,
    };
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

/// Shortcode → URL of every custom emoji in [packs], for a message to use.
Map<String, String> emoticonUrls(List<ImagePack> packs) => {for (final i in emoticonsOf(packs)) i.shortcode: i.url};

/// Finds which custom emoji a reaction key (an `mxc://` URI) is.
PackImage? emoteByUrl(List<ImagePack> packs, String url) {
  for (final p in packs) {
    for (final i in p.images) {
      if (i.url == url) return i;
    }
  }
  return null;
}

/// The `mxc://` URL of a media source that isn't encrypted; null otherwise.
String? plainMxc(String sourceJson) {
  try {
    final source = jsonDecode(sourceJson);
    if (source case {'url': final String url} when url.startsWith('mxc://')) return url;
  } catch (_) {}
  return null;
}

/// The pack of [packs] a picture is in, if any.
ImagePack? packOf(List<ImagePack> packs, String url) =>
    packs.where((p) => p.images.any((i) => i.url == url)).firstOrNull;

/// A custom emoji from a message as a pack image: the pack's own entry
/// when it's in one of [packs], else made from its alt text (`:wave:`).
PackImage emoteImage(List<ImagePack> packs, {required String url, required String alt}) =>
    emoteByUrl(packs, url) ??
    PackImage(shortcode: _shortcodeFrom(alt, 'emoji'), url: url, body: null, emoticon: true, sticker: false);

/// A sticker from a message as a pack image, likewise.
PackImage stickerImage(List<ImagePack> packs, {required String url, required String body, int? width, int? height}) =>
    emoteByUrl(packs, url) ??
    PackImage(
      shortcode: _shortcodeFrom(body, 'sticker'),
      url: url,
      body: body.isEmpty ? null : body,
      width: width,
      height: height,
      emoticon: false,
      sticker: true,
    );

String _shortcodeFrom(String text, String fallback) {
  final code = text
      .trim()
      .replaceAll(RegExp(r'^:|:$'), '')
      .replaceAll(RegExp(r'[^\p{L}\p{N}_+\-]+', unicode: true), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');
  return code.isEmpty ? fallback : (code.length > 60 ? code.substring(0, 60) : code);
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
  const StickerGrid({super.key, required this.packs, required this.onPick, this.size = const Size(360, 360)});

  final List<(ImagePack, List<PackImage>)> packs;
  final ValueChanged<PackImage> onPick;

  /// A popup's by default; a phone's panel gives its own.
  final Size size;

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
      width: widget.size.width,
      height: widget.size.height,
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
