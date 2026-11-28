import 'package:material_ui/material_ui.dart';

import '../media.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'attachments.dart';

/// Discord's link embeds: a card per previewed page under the message.
class LinkPreviews extends StatelessWidget {
  const LinkPreviews({super.key, required this.urls, required this.onOpen});

  final List<String> urls;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final url in urls) _PreviewLoader(key: ValueKey(url), url: url, onOpen: onOpen)],
    );
  }
}

class _PreviewLoader extends StatefulWidget {
  const _PreviewLoader({super.key, required this.url, required this.onOpen});

  final String url;
  final ValueChanged<String> onOpen;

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
        return LinkPreviewCard(preview: preview, onOpen: widget.onOpen);
      },
    );
  }
}

/// One page's card: site, title, description and image.
class LinkPreviewCard extends StatelessWidget {
  const LinkPreviewCard({super.key, required this.preview, required this.onOpen});

  final LinkPreview preview;
  final ValueChanged<String> onOpen;

  static const maxWidth = 432.0;

  /// A wide image, like an article's 1200×630 card, goes under the text;
  /// anything else is a thumbnail beside it.
  bool get _largeImage {
    final w = preview.imageWidth, h = preview.imageHeight;
    return preview.image != null && w != null && h != null && w >= 400 && w >= h * 1.3;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final image = preview.image;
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
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => onOpen(preview.url),
                child: Tooltip(
                  message: preview.url,
                  waitDuration: const Duration(milliseconds: 600),
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: linkColor, fontSize: 15, fontWeight: FontWeight.w600),
                  ),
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

    Widget picture(Size size) => MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => onOpen(preview.url),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox.fromSize(
            size: size,
            child: MxcImage(
              mxc: image,
              size: size.longestSide,
              placeholder: ColoredBox(color: c.panel),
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
      decoration: BoxDecoration(color: c.sidebar, borderRadius: BorderRadius.circular(4)),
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
                if (image != null && !_largeImage) ...[const SizedBox(width: 12), picture(const Size(80, 80))],
              ],
            ),
            if (image != null && _largeImage)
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
