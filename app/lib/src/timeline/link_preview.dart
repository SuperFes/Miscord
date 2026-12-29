import 'package:material_ui/material_ui.dart';

import '../media.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'attachments.dart';
import '../widgets/pressable.dart';
import '../l10n.dart';
import '../widgets/hover_tip.dart';
import '../data_saver.dart';

/// Discord's link embeds: a card per previewed page under the message.
class LinkPreviews extends StatelessWidget {
  const LinkPreviews({super.key, this.urls = const [], this.bundled = const [], required this.onOpen, this.onRemove});

  /// Pages to ask the homeserver about.
  final List<String> urls;

  /// Previews the sender bundled in the message.
  final List<LinkPreview> bundled;
  final ValueChanged<String> onOpen;

  /// Takes the previews off the message; only for its sender.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final p in bundled) LinkPreviewCard(key: ValueKey(p.url), preview: p, onOpen: onOpen, onRemove: onRemove),
        for (final url in urls) _PreviewLoader(key: ValueKey(url), url: url, onOpen: onOpen, onRemove: onRemove),
      ],
    );
  }
}

class _PreviewLoader extends StatefulWidget {
  const _PreviewLoader({super.key, required this.url, required this.onOpen, this.onRemove});

  final String url;
  final ValueChanged<String> onOpen;
  final VoidCallback? onRemove;

  @override
  State<_PreviewLoader> createState() => _PreviewLoaderState();
}

class _PreviewLoaderState extends State<_PreviewLoader> {
  Future<LinkPreview?>? _preview;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _preview ??= MediaScope.maybeOf(context)?.linkPreview(widget.url);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<LinkPreview?>(
      future: _preview,
      builder: (context, snap) {
        final preview = snap.data;
        // Nothing until it's here: a placeholder for a page with no preview
        // would only flash.
        if (preview == null) return const SizedBox.shrink();
        return LinkPreviewCard(preview: preview, onOpen: widget.onOpen, onRemove: widget.onRemove);
      },
    );
  }
}

/// One page's card: site, title, description and image.
class LinkPreviewCard extends StatelessWidget {
  const LinkPreviewCard({super.key, required this.preview, required this.onOpen, this.onRemove});

  final LinkPreview preview;
  final ValueChanged<String> onOpen;

  /// Discord's ✕ on its sender's embeds: takes them off the message.
  final VoidCallback? onRemove;

  bool get _hasImage => preview.image != null || preview.imageSource != null;

  static const maxWidth = 432.0;

  /// A wide image, like an article's 1200×630 card, goes under the text;
  /// anything else is a thumbnail beside it.
  bool get _largeImage {
    final w = preview.imageWidth, h = preview.imageHeight;
    return _hasImage && w != null && h != null && w >= 400 && w >= h * 1.3;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final image = preview.image;
    // Data saver: the card without its picture.
    final pictured = _hasImage && !DataSaverScope.saving(context);
    final host = Uri.tryParse(preview.url)?.host;
    final site = preview.siteName ?? (host == null || host.isEmpty ? null : host.replaceFirst(RegExp(r'^www\.'), ''));
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (site != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              site,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c.textMuted, fontSize: 12),
            ),
          ),
        if (preview.title case final title?)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Pressable(
              onTap: () => onOpen(preview.url),
              child: Tooltip(
                excludeFromSemantics: true,
                message: preview.url,
                triggerMode: hoverOnly(context),
                waitDuration: const Duration(milliseconds: 600),
                child: Text(
                  title,
                  semanticsLabel: title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: context.colors.link, fontSize: 15, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        if (preview.description case final description?)
          Text(
            description,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.text, fontSize: 14, height: 1.3),
          ),
      ],
    );

    // The picture opens the link as its title does: a link to a screen
    // reader, named by the title.
    Widget picture(Size size) => Semantics(
      container: true,
      link: true,
      image: true,
      label: context.l.picture(preview.title ?? preview.url),
      onTap: () => onOpen(preview.url),
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => onOpen(preview.url),
          child: ShapeClip(
            shape: context.shapes.surface(4),
            child: SizedBox.fromSize(
              size: size,
              child: switch (preview.imageSource) {
                // Encrypted, bundled by the sender: downloaded and decrypted.
                final source? => FutureBuilder<ImageProvider?>(
                  future: MediaScope.maybeOf(context)?.attachment(
                    source,
                    null,
                    decodeTo: _decodeTo(size.longestSide * MediaQuery.devicePixelRatioOf(context)),
                  ),
                  builder: (context, snap) => snap.data == null
                      ? ColoredBox(color: c.panel)
                      : Image(image: snap.data!, fit: BoxFit.cover, gaplessPlayback: true),
                ),
                null => MxcImage(
                  mxc: image,
                  size: size.longestSide,
                  placeholder: ColoredBox(color: c.panel),
                ),
              },
            ),
          ),
        ),
      ),
    );

    // Rounded corners can't go on a one-sided border, so the card clips a
    // bordered box instead.
    return Container(
      constraints: const BoxConstraints(maxWidth: maxWidth),
      margin: const EdgeInsets.only(top: 6),
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(color: c.sidebar, shape: context.shapes.control(4)),
      child: Container(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: c.elevated, width: 4)),
        ),
        padding: const EdgeInsets.fromLTRB(12, 8, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: text),
                if (pictured && !_largeImage) ...[const SizedBox(width: 12), picture(const Size(80, 80))],
                if (onRemove case final remove?)
                  SizedBox.square(
                    dimension: 24,
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      iconSize: 16,
                      tooltip: context.l.removeEmbeds,
                      onPressed: remove,
                      icon: Icon(Icons.close_rounded, color: c.textFaint),
                    ),
                  ),
              ],
            ),
            if (pictured && _largeImage)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: LayoutBuilder(
                  builder: (context, box) =>
                      picture(fitSize(preview.imageWidth, preview.imageHeight, Size(box.maxWidth.clamp(0, 400), 300))),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Pixels to decode a picture to for [shown] of them, in steps so sizes share.
int _decodeTo(double shown) => ((shown / 200).ceil() * 200).clamp(200, 1600);
