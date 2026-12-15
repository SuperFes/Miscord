import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../gifs.dart';
import '../theme.dart';
import '../favourite_gifs.dart';
import '../rust/api/timeline_types.dart' show ExternalGif;
import '../l10n.dart';

/// Wraps [builder]'s button in a popup GIF and sticker search, as Discord's
/// GIF button; picking one sends it and closes the popup.
class GifPickerAnchor extends StatelessWidget {
  const GifPickerAnchor({
    super.key,
    required this.search,
    required this.onPick,
    required this.builder,
    this.favourites,
  });

  final GifSearch search;

  /// Starred GIFs: shown first, and starred from the results.
  final FavouriteGifs? favourites;
  final ValueChanged<FoundGif> onPick;
  final Widget Function(BuildContext context, VoidCallback toggle, bool open) builder;

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      style: const MenuStyle(padding: WidgetStatePropertyAll(EdgeInsets.zero)),
      menuChildren: [
        Builder(
          builder: (context) => GifPicker(
            search: search,
            favourites: favourites,
            onPick: (gif) {
              MenuController.maybeOf(context)?.close();
              onPick(gif);
            },
          ),
        ),
      ],
      builder: (context, controller, _) =>
          builder(context, () => controller.isOpen ? controller.close() : controller.open(), controller.isOpen),
    );
  }
}

/// Forgets the GIF categories kept, for tests.
@visibleForTesting
void forgetGifCategories() => _GifPickerState._categories.clear();

class GifPicker extends StatefulWidget {
  const GifPicker({
    super.key,
    required this.search,
    required this.onPick,
    this.size,
    this.autofocus = true,
    this.favourites,
  });

  final GifSearch search;

  /// Starred GIFs: a tile of their own first, and a star on every result.
  final FavouriteGifs? favourites;
  final ValueChanged<FoundGif> onPick;

  /// Its size: a popup's by default; a phone's panel gives its own.
  final Size? size;

  /// Whether the search takes the keyboard as it opens: not on a phone,
  /// where the panel stands in for the keyboard.
  final bool autofocus;

  @override
  State<GifPicker> createState() => _GifPickerState();
}

/// What the picker shows: categories to browse, or results.
sealed class _View {
  const _View();
}

class _Browse extends _View {
  const _Browse();
}

class _Trending extends _View {
  const _Trending();
}

class _Favourites extends _View {
  const _Favourites();
}

class _Search extends _View {
  const _Search(this.query);

  final String query;
}

class _GifPickerState extends State<GifPicker> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  var _kind = GifKind.gifs;
  _View _view = const _Browse();
  Timer? _typing;

  /// Each provider's categories, kept for the run: they change slowly, so
  /// opening the picker again doesn't ask for them, for an hour.
  static final _categories = <(String, GifKind), (Future<List<GifCategory>>, DateTime)>{};
  static const _categoriesFor = Duration(hours: 1);

  List<FoundGif> _items = const [];
  int _page = 0;
  bool _more = false;
  bool _loading = false;
  Object? _error;

  /// Bumped on every new view, so a slow page for an old one is dropped.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    widget.favourites?.addListener(_favouritesChanged);
  }

  void _favouritesChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.favourites?.removeListener(_favouritesChanged);
    _typing?.cancel();
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Stars or unstars [item], on whatever star was tapped.
  void _toggleFavourite(FoundGif item) =>
      widget.favourites?.toggle(item.gif).catchError((Object e) => debugPrint('favourite GIF: $e'));

  Future<List<GifCategory>> get _categoryList {
    final key = (widget.search.name, _kind);
    if (_categories[key] case (final list, final at) when DateTime.now().difference(at) < _categoriesFor) return list;
    final list = widget.search.categories(_kind).catchError((Object e) {
      // Asked again next time rather than remembered broken.
      _categories.remove(key);
      throw e;
    });
    _categories[key] = (list, DateTime.now());
    return list;
  }

  void _show(_View view) {
    _generation++;
    setState(() {
      _view = view;
      _items = const [];
      _page = 0;
      _more = false;
      _error = null;
      _loading = false;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (view is! _Browse && view is! _Favourites) _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    final generation = _generation;
    final view = _view;
    final page = _page + 1;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = switch (view) {
        _Search(:final query) => await widget.search.search(_kind, query, page: page),
        _ => await widget.search.trending(_kind, page: page),
      };
      if (!mounted || generation != _generation) return;
      setState(() {
        final seen = {for (final i in _items) i.slug};
        _items = [..._items, ...result.items.where((i) => seen.add(i.slug))];
        _page = page;
        _more = result.more && result.items.isNotEmpty;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _typed(String text) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 350), () {
      final query = text.trim();
      _show(query.isEmpty ? const _Browse() : _Search(query));
    });
  }

  void _browse(_View view, [String text = '']) {
    _typing?.cancel();
    _query.text = text;
    _show(view);
  }

  void _switchKind(GifKind kind) {
    if (kind == _kind) return;
    _kind = kind;
    _show(_view);
  }

  bool _nearEnd(ScrollNotification n) {
    if (_more && !_loading && _error == null && n.metrics.extentAfter < 400) _load();
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final screen = MediaQuery.sizeOf(context);
    final browsing = _view is _Browse;
    return SizedBox(
      width: widget.size?.width ?? math.min(420, screen.width - 16),
      height: widget.size?.height ?? math.min(460, screen.height * 0.6),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 0),
            child: Row(
              children: [
                for (final (kind, label) in [
                  (GifKind.gifs, 'GIFs'),
                  if (widget.search.stickers) (GifKind.stickers, 'Stickers'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: TextButton(
                      key: ValueKey('kind:${kind.name}'),
                      onPressed: () => _switchKind(kind),
                      style: TextButton.styleFrom(
                        backgroundColor: kind == _kind ? c.text.withValues(alpha: 0.1) : null,
                        foregroundColor: kind == _kind ? c.text : c.textMuted,
                        visualDensity: VisualDensity.compact,
                        shape: context.shapes.control(6),
                      ),
                      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: TextField(
              controller: _query,
              autofocus: widget.autofocus,
              onChanged: _typed,
              onSubmitted: (text) {
                _typing?.cancel();
                if (text.trim().isNotEmpty) _show(_Search(text.trim()));
              },
              style: TextStyle(color: c.text, fontSize: 14),
              decoration: InputDecoration(
                // KLIPY and GIPHY ask for this wording.
                hintText: context.l.search2(widget.search.name),
                hintStyle: TextStyle(color: c.textFaint),
                isDense: true,
                filled: true,
                fillColor: c.panel,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: BorderSide.none),
                prefixIcon: browsing
                    ? Icon(Icons.search_rounded, size: 18, color: c.textMuted)
                    : IconButton(
                        tooltip: context.l.back,
                        icon: Icon(Icons.arrow_back_rounded, size: 18, color: c.textMuted),
                        onPressed: () => _browse(const _Browse()),
                      ),
              ),
            ),
          ),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: _nearEnd,
              child: switch (_view) {
                _Browse() => _browseGrid(context),
                _ => _results(context),
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 2, 10, 6),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                widget.search.credit,
                style: TextStyle(color: c.textFaint, fontSize: 11, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _browseGrid(BuildContext context) {
    final c = context.colors;
    return FutureBuilder<List<GifCategory>>(
      future: _categoryList,
      builder: (context, snap) {
        final categories = snap.data ?? const [];
        return GridView.count(
          controller: _scroll,
          primary: false,
          crossAxisCount: 2,
          childAspectRatio: 2.2,
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
          children: [
            if (widget.favourites?.of(stickers: _kind == GifKind.stickers) case final starred? when starred.isNotEmpty)
              _CategoryTile(
                key: const ValueKey('favourites'),
                label: context.l.favourites,
                icon: Icons.star_rounded,
                preview: starred.first.url,
                color: c.panel,
                onTap: () => _browse(const _Favourites()),
              ),
            _CategoryTile(
              key: const ValueKey('trending'),
              label: _kind == GifKind.gifs ? context.l.trendingGifs : context.l.trendingStickers,
              icon: Icons.trending_up_rounded,
              color: c.accent,
              onTap: () => _browse(const _Trending()),
            ),
            for (final category in categories)
              _CategoryTile(
                key: ValueKey('category:${category.query}'),
                label: category.name,
                preview: category.preview,
                color: c.panel,
                onTap: () => _browse(_Search(category.query), category.query),
              ),
          ],
        );
      },
    );
  }

  Widget _results(BuildContext context) {
    final c = context.colors;
    final items = switch (_view) {
      _Favourites() => [
        for (final g in widget.favourites?.of(stickers: _kind == GifKind.stickers) ?? const <ExternalGif>[])
          foundFavourite(g),
      ],
      _ => _items,
    };
    if (_view is _Favourites && items.isEmpty) {
      return Center(
        child: Text(context.l.starAGifToKeepIt, style: TextStyle(color: c.textMuted)),
      );
    }
    if (items.isEmpty) {
      if (_error != null) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(context.l.couldntReach(widget.search.name), style: TextStyle(color: c.textMuted)),
              const SizedBox(height: 6),
              TextButton(onPressed: _load, child: Text(context.l.retry)),
            ],
          ),
        );
      }
      if (_loading || _page == 0) return const Center(child: CircularProgressIndicator());
      final what = _kind == GifKind.gifs ? 'GIFs' : 'stickers';
      return Center(
        child: Text(switch (_view) {
          _Search(:final query) => context.l.noFor(what, query),
          _ => 'No $what',
        }, style: TextStyle(color: c.textMuted)),
      );
    }
    final stickers = _kind == GifKind.stickers;
    final columns = stickers ? 4 : 2;
    // Each GIF goes under the shortest column so far, as Discord's do.
    final lists = List.generate(columns, (_) => <FoundGif>[]);
    final heights = List.filled(columns, 0.0);
    for (final item in items) {
      var shortest = 0;
      for (var i = 1; i < columns; i++) {
        if (heights[i] < heights[shortest]) shortest = i;
      }
      lists[shortest].add(item);
      heights[shortest] += stickers ? 1 : item.previewHeight / item.previewWidth;
    }
    return SingleChildScrollView(
      controller: _scroll,
      primary: false,
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, list) in lists.indexed) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    children: [
                      for (final item in list)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: _GifTile(
                            item: item,
                            sticker: stickers,
                            onTap: () => widget.onPick(item),
                            starred: widget.favourites?.contains(item.gif),
                            onStar: () => _toggleFavourite(item),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          if (_error != null)
            TextButton(onPressed: _load, child: Text(context.l.couldntLoadMoreRetry))
          else if (_loading)
            const Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator()),
        ],
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    super.key,
    required this.label,
    required this.color,
    required this.onTap,
    this.preview,
    this.icon,
  });

  final String label;
  final String? preview;
  final IconData? icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ShapeClip(
      shape: context.shapes.control(6),
      child: Material(
        color: color,
        child: InkWell(
          onTap: onTap,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (preview case final url?)
                Image.network(
                  url,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox(),
                ),
              const ColoredBox(color: Color(0x73000000)),
              Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon case final icon?) ...[Icon(icon, color: Colors.white, size: 18), const SizedBox(width: 6)],
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GifTile extends StatefulWidget {
  const _GifTile({required this.item, required this.sticker, required this.onTap, this.starred, this.onStar});

  final FoundGif item;
  final bool sticker;
  final VoidCallback onTap;

  /// Whether it's a favourite; no star without favourites.
  final bool? starred;
  final VoidCallback? onStar;

  @override
  State<_GifTile> createState() => _GifTileState();
}

/// A result, with a star in its corner while hovered or starred, as on
/// Discord; long-pressing one stars it on a phone.
class _GifTileState extends State<_GifTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final starred = widget.starred;
    final star = widget.onStar;
    final tile = _tile(context);
    if (starred == null || star == null) return tile;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onLongPress: star,
        child: Stack(
          children: [
            tile,
            if (_hover || starred)
              Positioned(
                top: 2,
                right: 2,
                child: IconButton(
                  tooltip: starred ? context.l.removeFromFavourites : context.l.addToFavourites,
                  visualDensity: VisualDensity.compact,
                  onPressed: star,
                  style: IconButton.styleFrom(backgroundColor: Colors.black.withValues(alpha: 0.45)),
                  icon: Icon(
                    starred ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: starred ? const Color(0xFFF0B232) : Colors.white,
                    size: 18,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tile(BuildContext context) {
    final c = context.colors;
    final item = widget.item;
    final sticker = widget.sticker;
    final onTap = widget.onTap;
    return Tooltip(
      message: item.title,
      // A long press stars it instead.
      triggerMode: widget.onStar != null ? TooltipTriggerMode.manual : null,
      waitDuration: const Duration(milliseconds: 600),
      child: ShapeClip(
        key: ValueKey('gif:${item.slug}'),
        shape: context.shapes.control(6),
        child: Material(
          color: sticker ? Colors.transparent : c.panel,
          child: InkWell(
            onTap: onTap,
            child: AspectRatio(
              aspectRatio: sticker ? 1 : item.previewWidth / item.previewHeight,
              child: Padding(
                padding: EdgeInsets.all(sticker ? 4 : 0),
                child: Image.network(
                  item.preview,
                  fit: sticker ? BoxFit.contain : BoxFit.cover,
                  gaplessPlayback: true,
                  semanticLabel: item.title,
                  errorBuilder: (_, _, _) => const SizedBox(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
