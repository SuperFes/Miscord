import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../media.dart';
import '../rust/api/client.dart';
import '../rust/api/timeline_types.dart';
import '../theme.dart';

/// What the pack browser and the emoji card ask of the client; tests give
/// their own.
class PackCalls {
  const PackCalls({
    required this.browse,
    required this.at,
    required this.servers,
    required this.serverPack,
    required this.copyImages,
    required this.copyPack,
    required this.setEverywhere,
  });

  factory PackCalls.of(MiscordClient client) => PackCalls(
    browse: client.browsePacks,
    at: (link) => client.packsAt(link: link),
    servers: client.packServers,
    serverPack: (roomId) async {
      final room = await client.roomPacks(roomId: roomId);
      return room.packs.where((p) => p.roomId != null).firstOrNull?.id ?? room.newPackId;
    },
    copyImages: (packId, images) => client.copyPackImages(packId: packId, images: images),
    copyPack: (roomId, pack) => client.copyPackInto(roomId: roomId, pack: pack),
    setEverywhere: (packId, on) => client.setPackEverywhere(packId: packId, enabled: on),
  );

  /// Every pack in our rooms and servers, ours first.
  final Future<List<FoundPack>> Function() browse;

  /// The packs of the room at a link, joined or not.
  final Future<List<FoundPack>> Function(String link) at;

  /// Servers whose emoji we may change.
  final Future<List<PackServer>> Function() servers;

  /// The pack a picture added to a server goes in.
  final Future<String> Function(String roomId) serverPack;

  /// Adds pictures to one of our packs (`user` for our own): how many went in.
  final Future<int> Function(String packId, List<PackImage> images) copyImages;

  /// A whole pack copied into a server as a pack of its own: its ID.
  final Future<String> Function(String roomId, ImagePack pack) copyPack;
  final Future<void> Function(String packId, bool on) setEverywhere;
}

String _count(int n, String one) => '$n $one${n == 1 ? '' : 's'}';

/// "12 emoji · 3 stickers".
String packSummary(ImagePack pack) {
  final emoji = pack.images.where((i) => i.emoticon).length;
  final stickers = pack.images.where((i) => i.sticker && !i.emoticon).length;
  return [if (emoji > 0) '$emoji emoji', if (stickers > 0) _count(stickers, 'sticker')].join(' · ');
}

/// Every emoji and sticker pack in the rooms and servers you're in, and any
/// room's from its link: see one, use it everywhere or copy it to your own
/// emoji or a server you run.
class PackBrowser extends StatefulWidget {
  const PackBrowser({super.key, required this.calls});

  final PackCalls calls;

  @override
  State<PackBrowser> createState() => _PackBrowserState();
}

/// The packs found last, kept so the browser opens with them at once while
/// it asks again: whether each is joined or used everywhere changes from
/// other screens too.
List<FoundPack>? _browsed;

/// Forgets the packs found, for tests.
@visibleForTesting
void forgetBrowsedPacks() => _browsed = null;

class _PackBrowserState extends State<PackBrowser> {
  late List<FoundPack>? _packs = _browsed;
  List<FoundPack>? _linked;
  Object? _error;
  String _query = '';
  final _link = TextEditingController();
  bool _looking = false;
  String? _linkError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final packs = await widget.calls.browse();
      _browsed = packs;
      if (mounted) setState(() => _packs = packs);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _lookUp() async {
    final link = _link.text.trim();
    if (link.isEmpty) return;
    setState(() {
      _looking = true;
      _linkError = null;
    });
    try {
      final found = await widget.calls.at(link);
      if (mounted) setState(() => _linked = found);
    } catch (e) {
      if (mounted) setState(() => _linkError = errorText(e));
    } finally {
      if (mounted) setState(() => _looking = false);
    }
  }

  Future<void> _open(FoundPack found) async {
    final changed = await showPackPage(context, calls: widget.calls, found: found);
    if (changed && mounted) _load();
  }

  bool _matches(FoundPack f) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return f.pack.name.toLowerCase().contains(q) ||
        f.roomName.toLowerCase().contains(q) ||
        f.pack.images.any((i) => i.shortcode.toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final packs = _packs?.where((f) => f.pack.images.isNotEmpty && _matches(f)).toList();
    final yours = packs?.where((f) => f.pack.roomId == null).toList() ?? const [];
    final servers = packs?.where((f) => f.pack.roomId != null && f.inServer).toList() ?? const [];
    final rooms = packs?.where((f) => f.pack.roomId != null && !f.inServer).toList() ?? const [];

    Widget section(String title, List<FoundPack> list) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
          child: Text(
            title.toUpperCase(),
            style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
          ),
        ),
        for (final f in list)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: PackTile(found: f, onTap: () => _open(f)),
          ),
      ],
    );

    final Widget body;
    if (_error != null) {
      body = Center(
        child: Text('Couldn\'t look for packs: ${errorText(_error!)}', style: TextStyle(color: c.textMuted)),
      );
    } else if (packs == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 48),
        children: [
          Text(
            'Emoji and sticker packs from your servers and rooms. Use one in all your rooms, or copy it to your '
            'own emoji or a server you run. Packs made in Element, Cinny or FluffyChat work too.',
            style: TextStyle(color: c.textMuted),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('pack-link'),
            controller: _link,
            onSubmitted: (_) => _lookUp(),
            decoration: InputDecoration(
              hintText: 'Paste a room\'s link or address to see its packs',
              prefixIcon: const Icon(Icons.link_rounded),
              errorText: _linkError,
              suffixIcon: _looking
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : IconButton(tooltip: 'Look', icon: const Icon(Icons.arrow_forward_rounded), onPressed: _lookUp),
            ),
          ),
          if (_linked case final linked?) section('From the link', linked),
          const SizedBox(height: 12),
          TextField(
            key: const Key('pack-search'),
            onChanged: (q) => setState(() => _query = q),
            decoration: const InputDecoration(
              hintText: 'Search packs and emoji',
              prefixIcon: Icon(Icons.search_rounded),
            ),
          ),
          if (yours.isNotEmpty) section('Yours', yours),
          if (servers.isNotEmpty) section('From your servers', servers),
          if (rooms.isNotEmpty) section('From your rooms', rooms),
          if (yours.isEmpty && servers.isEmpty && rooms.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Column(
                children: [
                  Icon(Icons.collections_outlined, size: 48, color: c.textFaint),
                  const SizedBox(height: 12),
                  Text(
                    _query.isEmpty ? 'No packs in your rooms yet' : 'No packs match',
                    style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                ],
              ),
            ),
        ],
      );
    }
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(backgroundColor: c.sidebar, foregroundColor: c.text, title: const Text('Emoji packs')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: body),
      ),
    );
  }
}

/// A pack in the browser: its icon, name, where it's from, and a strip of
/// its pictures.
class PackTile extends StatelessWidget {
  const PackTile({super.key, required this.found, required this.onTap});

  final FoundPack found;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pack = found.pack;
    final where = pack.roomId == null ? 'Your own' : found.roomName;
    return Material(
      color: c.sidebar,
      shape: context.shapes.control(12).copyWith(side: BorderSide(color: c.border)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: HoverPlay(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _PackIcon(pack: pack, size: 36),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pack.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: c.text, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            '$where · ${packSummary(pack)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: c.textMuted, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    if (found.everywhere && pack.roomId != null)
                      Tooltip(
                        message: 'In your picker in every room',
                        child: Icon(Icons.public_rounded, size: 18, color: c.accent),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 36,
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final fits = (box.maxWidth / 42).floor().clamp(1, 32);
                      return Row(
                        children: [
                          for (final image in pack.images.take(fits))
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: SizedBox.square(
                                dimension: 36,
                                child: MxcImage(
                                  mxc: image.url,
                                  size: 36,
                                  fit: BoxFit.contain,
                                  placeholder: const SizedBox.shrink(),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PackIcon extends StatelessWidget {
  const _PackIcon({required this.pack, required this.size});

  final ImagePack pack;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = pack.avatarUrl ?? pack.images.firstOrNull?.url;
    return ShapeClip(
      shape: context.shapes.icon(size),
      child: Container(
        width: size,
        height: size,
        color: context.colors.panel,
        child: url == null
            ? Icon(Icons.emoji_emotions_outlined, size: size * 0.6, color: context.colors.textMuted)
            : MxcImage(mxc: url, size: size, fit: BoxFit.contain, placeholder: const SizedBox.shrink()),
      ),
    );
  }
}

/// Where pictures can go: your own emoji, or a server you run.
sealed class PackDestination {
  const PackDestination();
}

class ToMine extends PackDestination {
  const ToMine();
}

class ToServer extends PackDestination {
  const ToServer(this.server);
  final PackServer server;
}

/// A button that copies to your own emoji, with a menu of the servers you
/// run beside it.
class _CopyButtons extends StatefulWidget {
  const _CopyButtons({required this.calls, required this.onCopy, this.mineLabel = 'Add to my emoji'});

  final PackCalls calls;
  final Future<void> Function(PackDestination to) onCopy;
  final String mineLabel;

  @override
  State<_CopyButtons> createState() => _CopyButtonsState();
}

class _CopyButtonsState extends State<_CopyButtons> {
  List<PackServer> _servers = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.calls.servers().then((s) {
      if (mounted) setState(() => _servers = s);
    }, onError: (Object _) {});
  }

  Future<void> _copy(PackDestination to) async {
    setState(() => _busy = true);
    try {
      await widget.onCopy(to);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          onPressed: _busy ? null : () => _copy(const ToMine()),
          icon: _busy
              ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.add_reaction_outlined, size: 18),
          label: Text(widget.mineLabel),
        ),
        if (_servers.isNotEmpty)
          MenuAnchor(
            menuChildren: [
              for (final s in _servers)
                MenuItemButton(
                  leadingIcon: ShapeClip(
                    shape: context.shapes.icon(22),
                    child: SizedBox.square(
                      dimension: 22,
                      child: s.avatarUrl == null
                          ? ColoredBox(color: c.panel)
                          : MxcImage(mxc: s.avatarUrl!, size: 22, placeholder: const SizedBox.shrink()),
                    ),
                  ),
                  onPressed: () => _copy(ToServer(s)),
                  child: Text(s.name),
                ),
            ],
            builder: (context, controller, _) => OutlinedButton.icon(
              onPressed: _busy ? null : () => controller.isOpen ? controller.close() : controller.open(),
              icon: const Icon(Icons.dns_outlined, size: 18),
              label: const Text('Add to a server'),
            ),
          ),
      ],
    );
  }
}

/// A dialog's builder with [context]'s pictures: dialogs open above the
/// [MediaScope] they're opened from.
WidgetBuilder _withMedia(BuildContext context, WidgetBuilder builder) {
  final media = MediaScope.maybeOf(context);
  return media == null
      ? builder
      : (dialog) => MediaScope(
          cache: media,
          child: Builder(builder: builder),
        );
}

/// A pack up close: every picture, using it everywhere, copying it.
/// Whether anything changed.
Future<bool> showPackPage(BuildContext context, {required PackCalls calls, required FoundPack found}) async {
  return await showDialog<bool>(
        context: context,
        builder: _withMedia(context, (_) => _PackPage(calls: calls, found: found)),
      ) ??
      false;
}

class _PackPage extends StatefulWidget {
  const _PackPage({required this.calls, required this.found});

  final PackCalls calls;
  final FoundPack found;

  @override
  State<_PackPage> createState() => _PackPageState();
}

class _PackPageState extends State<_PackPage> {
  late bool _everywhere = widget.found.everywhere;
  bool _changed = false;

  void _toast(String message) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(message)));

  Future<void> _setEverywhere(bool on) async {
    setState(() => _everywhere = on);
    try {
      await widget.calls.setEverywhere(widget.found.pack.id, on);
      _changed = true;
    } catch (e) {
      if (mounted) setState(() => _everywhere = !on);
      _toast('Couldn\'t change that: ${errorText(e)}');
    }
  }

  Future<void> _copy(PackDestination to) async {
    final pack = widget.found.pack;
    try {
      switch (to) {
        case ToMine():
          final added = await widget.calls.copyImages('user', pack.images);
          _toast(added == 0 ? 'You have all of these already' : 'Added ${_count(added, 'picture')} to your emoji');
        case ToServer(:final server):
          await widget.calls.copyPack(server.roomId, pack);
          _toast('${pack.name} is now in ${server.name}');
      }
      _changed = true;
    } catch (e) {
      _toast('Couldn\'t copy the pack: ${errorText(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final found = widget.found;
    final pack = found.pack;
    final mine = pack.roomId == null;
    return Dialog(
      backgroundColor: c.panel,
      shape: context.shapes.control(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 12, 8),
              child: Row(
                children: [
                  _PackIcon(pack: pack, size: 48),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          pack.name,
                          style: TextStyle(color: c.text, fontWeight: FontWeight.w800, fontSize: 18),
                        ),
                        Text(
                          '${mine ? 'Your own' : found.roomName} · ${packSummary(pack)}',
                          style: TextStyle(color: c.textMuted, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: Icon(Icons.close_rounded, color: c.textMuted),
                    onPressed: () => Navigator.pop(context, _changed),
                  ),
                ],
              ),
            ),
            Flexible(
              child: GridView.extent(
                shrinkWrap: true,
                maxCrossAxisExtent: 76,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                children: [
                  for (final image in pack.images)
                    Tooltip(
                      message: ':${image.shortcode}:',
                      waitDuration: const Duration(milliseconds: 300),
                      child: InkWell(
                        customBorder: context.shapes.control(),
                        onTap: () => showEmoteCard(
                          context,
                          calls: widget.calls,
                          image: image,
                          pack: pack,
                          where: found.roomName,
                          offerPack: false,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: HoverPlay(
                            child: MxcImage(
                              mxc: image.url,
                              size: 64,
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
            if (found.joined && !mine)
              SwitchListTile(
                value: _everywhere,
                onChanged: _setEverywhere,
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text('Use in all my rooms', style: TextStyle(color: c.text)),
                subtitle: Text(
                  'Only for you, and nothing is copied: it stays ${found.roomName}\'s.',
                  style: TextStyle(color: c.textMuted, fontSize: 12),
                ),
              ),
            if (!mine)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: _CopyButtons(calls: widget.calls, onCopy: _copy, mineLabel: 'Copy to my emoji'),
              )
            else
              const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

/// A custom emoji or sticker up close, from a message or a pack: its name,
/// its pack when known, and adding it to your own emoji or a server you run
/// (the picture re-used, not uploaded again). [pack] is the pack it's from,
/// when known, in [where] (a room or server's name); [offerPack] shows a way
/// to that pack. Whether it was added somewhere.
Future<bool> showEmoteCard(
  BuildContext context, {
  required PackCalls calls,
  required PackImage image,
  ImagePack? pack,
  String? where,
  bool offerPack = true,
}) {
  return showDialog<bool>(
    context: context,
    builder: _withMedia(
      context,
      (_) => _EmoteCard(calls: calls, image: image, pack: pack, where: where, offerPack: offerPack),
    ),
  ).then((added) => added ?? false);
}

class _EmoteCard extends StatelessWidget {
  const _EmoteCard({required this.calls, required this.image, this.pack, this.where, required this.offerPack});

  final PackCalls calls;
  final PackImage image;
  final ImagePack? pack;
  final String? where;
  final bool offerPack;

  /// The pack as the browser knows it (where it's from, whether we use it
  /// everywhere), or as we have it.
  Future<FoundPack> _found(ImagePack pack) async {
    try {
      final all = await calls.browse();
      if (all.where((f) => f.pack.id == pack.id).firstOrNull case final found?) return found;
    } catch (_) {}
    return FoundPack(
      pack: pack,
      roomName: where ?? '',
      inServer: false,
      canEdit: false,
      everywhere: false,
      joined: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final kind = image.emoticon ? 'emoji' : 'sticker';
    final pack = this.pack;
    final mine = pack != null && pack.roomId == null;
    void toast(String message) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(message)));

    Future<void> copy(PackDestination to) async {
      try {
        final (packId, place) = switch (to) {
          ToMine() => ('user', 'your emoji'),
          ToServer(:final server) => (await calls.serverPack(server.roomId), server.name),
        };
        final added = await calls.copyImages(packId, [image]);
        toast(added == 0 ? ':${image.shortcode}: is in $place already' : 'Added :${image.shortcode}: to $place');
        if (added > 0 && context.mounted) Navigator.pop(context, true);
      } catch (e) {
        toast('Couldn\'t add it: ${errorText(e)}');
      }
    }

    final from = switch ((pack, where)) {
      (null, _) => 'A custom $kind',
      (final p?, _) when p.roomId == null => 'One of your own',
      (final p?, final w?) when w.isNotEmpty && w != p.name => 'From ${p.name} in $w',
      (final p?, _) => 'From ${p.name}',
    };

    return Dialog(
      backgroundColor: c.panel,
      shape: context.shapes.control(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Playing(
                  play: true,
                  child: SizedBox.square(
                    dimension: image.sticker && !image.emoticon ? 160 : 96,
                    child: MxcImage(
                      mxc: image.url,
                      size: 160,
                      fit: BoxFit.contain,
                      placeholder: Icon(Icons.image_outlined, size: 40, color: c.textFaint),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                ':${image.shortcode}:',
                style: TextStyle(color: c.text, fontWeight: FontWeight.w800, fontSize: 17),
              ),
              const SizedBox(height: 2),
              Text(from, style: TextStyle(color: c.textMuted, fontSize: 13)),
              if (image.body case final body?
                  when body.isNotEmpty && body != image.shortcode && body != ':${image.shortcode}:') ...[
                const SizedBox(height: 6),
                Text(body, style: TextStyle(color: c.text, fontSize: 13)),
              ],
              const SizedBox(height: 16),
              if (!mine) _CopyButtons(calls: calls, onCopy: copy),
              if (pack != null && offerPack) ...[
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: () async {
                    final navigator = Navigator.of(context);
                    final found = await _found(pack);
                    navigator.pop();
                    if (navigator.mounted) await showPackPage(navigator.context, calls: calls, found: found);
                  },
                  icon: const Icon(Icons.collections_outlined, size: 18),
                  label: Text('See the whole pack (${pack.images.length})'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
