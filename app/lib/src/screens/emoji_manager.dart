import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../media.dart';
import '../widgets/fit_segments.dart';
import '../rust/api/client.dart';
import '../rust/api/timeline.dart' show readPackFile;
import '../rust/api/timeline_types.dart';
import '../theme.dart';
import '../errors.dart';
import '../jobs.dart';
import 'pack_browser.dart';
import '../picture_formats.dart';
import '../rust/api/pictures.dart' show pictureWebCopy;
import '../picture_edit/edit.dart';
import '../picture_edit/editor.dart';

/// Where the manager's packs come from: a server's own, or the user's.
sealed class EmojiSource {
  const EmojiSource();
}

class ServerEmoji extends EmojiSource {
  const ServerEmoji(this.spaceId, this.name);
  final String spaceId;
  final String name;
}

class PersonalEmoji extends EmojiSource {
  const PersonalEmoji();
}

/// What a picture is for.
enum EmojiUse { emoji, sticker, both }

/// A shortcode from a file name: `Party Parrot.gif` → `party_parrot`.
String shortcodeFromFilename(String filename) {
  final stem = filename.contains('.') ? filename.substring(0, filename.lastIndexOf('.')) : filename;
  return stem
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}_+\-]+', unicode: true), '_')
      .replaceAll(RegExp(r'_+'), '_')
      .replaceAll(RegExp(r'^_|_$'), '');
}

final _shortcode = RegExp(r'^[\p{L}\p{N}_+\-]{1,64}$', unicode: true);

/// A server's emoji and stickers, or your own: browse, upload and remove.
class EmojiManager extends StatefulWidget {
  const EmojiManager({
    super.key,
    required this.client,
    required this.source,
    this.pickImage,
    this.pickImages,
    this.packCalls,
    this.readPack,
    this.webCopy,
  });

  final MiscordClient client;
  final EmojiSource source;

  /// Overrides the pack browser's calls, for tests.
  final PackCalls? packCalls;

  /// Overrides the file picker, for tests: one picture, or several.
  final Future<(Uint8List, String)?> Function()? pickImage;
  final Future<List<(Uint8List, String)>> Function()? pickImages;

  /// Overrides reading a pack file (a zip or a pack's JSON), for tests.
  final Future<PackFileRead> Function(Uint8List data, String filename)? readPack;

  /// Overrides making a WebP copy of a picture, for tests.
  final Future<Uint8List?> Function(Uint8List data)? webCopy;

  @override
  State<EmojiManager> createState() => _EmojiManagerState();
}

class _EmojiManagerState extends State<EmojiManager> {
  List<ImagePack>? _packs;
  bool _canEdit = false;
  String _newPackId = 'user';

  /// The server's packs we use in all our rooms, by ID.
  Set<String> _everywhere = const {};
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      switch (widget.source) {
        case ServerEmoji(:final spaceId):
          final room = await widget.client.roomPacks(roomId: spaceId);
          final everywhere = await widget.client.packsEnabledEverywhere().then<List<String>>(
            (ids) => ids,
            onError: (Object e) => <String>[],
          );
          if (!mounted) return;
          setState(() {
            _packs = room.packs;
            _canEdit = room.canEdit;
            _newPackId = room.newPackId;
            _everywhere = everywhere.toSet();
          });
        case PersonalEmoji():
          final pack = await widget.client.personalPack();
          if (!mounted) return;
          setState(() {
            _packs = [pack];
            _canEdit = true;
            _newPackId = 'user';
          });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// The pack browser; what's copied from there shows here after.
  Future<void> _browse() async {
    await Navigator.of(context)
        .push(mediaRoute<void>(context, (_) => PackBrowser(calls: widget.packCalls ?? PackCalls.of(widget.client))));
    if (mounted) _load();
  }

  /// Here, or, once the page is left with an upload still going, in the
  /// app's bar: what came of it isn't lost.
  void _toast(String message) =>
      mounted ? ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message))) : tellApp(message);

  static final _images = pictureTypes(label: 'Images');

  /// Pictures, and packs from elsewhere: a zip of pictures (a Discord
  /// download, Misskey's export, a Pleroma pack) or a pack's JSON.
  static final _picturesAndPacks = pictureTypes(
    label: 'Pictures and emoji packs',
    alsoExtensions: ['zip', 'json'],
    alsoMime: ['application/zip', 'application/json'],
    alsoUti: ['public.zip-archive', 'public.json'],
  );

  /// Pictures to upload, or packs: one or many, as Discord's upload takes.
  Future<List<(Uint8List, String)>> _pickMany() async {
    if (widget.pickImages case final pick?) return pick();
    if (widget.pickImage case final pick?) return [?await pick()];
    final files = await openFiles(acceptedTypeGroups: [_picturesAndPacks]);
    return [for (final f in files) (await f.readAsBytes(), f.name)];
  }

  Future<(Uint8List, String)?> _pickOne() async {
    if (widget.pickImage case final pick?) return pick();
    final file = await openFile(acceptedTypeGroups: [_images]);
    if (file == null) return null;
    return (await file.readAsBytes(), file.name);
  }

  /// The packs pictures can go in.
  List<ImagePack> get _uploadPacks => [
    for (final p in _packs ?? const <ImagePack>[])
      if (p.roomId != null || widget.source is PersonalEmoji) p,
  ];

  Future<void> _upload() async {
    final all = await _pickMany();
    if (all.isEmpty || !mounted) return;
    // Packs one at a time, then any pictures picked with them.
    for (final (bytes, name) in all.where(_isPackFile)) {
      await _importPack(bytes, name);
      if (!mounted) return;
    }
    final chosen = [...all.where((f) => !_isPackFile(f))];
    if (chosen.isEmpty) return;
    final picked = await _offerWebCopies(chosen);
    if (picked == null || !mounted) return;
    if (picked.length > 1) return _uploadMany(picked, offered: true);
    final packs = _uploadPacks;
    final result = await showDialog<_Upload>(
      context: context,
      builder: (_) => _UploadDialog(bytes: picked.single.$1, filename: picked.single.$2, packs: packs),
    );
    if (result == null || !mounted) return;
    try {
      await widget.client.addPackImage(
        packId: result.packId ?? (packs.firstOrNull?.id ?? _newPackId),
        shortcode: result.shortcode,
        data: result.bytes,
        filename: result.filename,
        emoticon: result.use != EmojiUse.sticker,
        sticker: result.use != EmojiUse.emoji,
      );
      _toast(':${result.shortcode}: added');
    } catch (e) {
      _toast('Couldn\'t add :${result.shortcode}:: ${errorText(e)}');
    }
    await _load();
  }

  /// [picked], with WebP copies in place of the pictures other Matrix apps
  /// may not show (JPEG XL, HEIC, TIFF…), if wanted; null when cancelled.
  Future<List<(Uint8List, String)>?> _offerWebCopies(List<(Uint8List, String)> picked) async {
    final odd = [
      for (final (i, (bytes, _)) in picked.indexed)
        if (!widelyShown(bytes)) i,
    ];
    if (odd.isEmpty) return picked;
    final kinds = {for (final i in odd) picked[i].$2.split('.').last.toUpperCase()}.join(', ');
    final one = odd.length == 1;
    final which = switch ((picked.length, odd.length)) {
      (1, _) => 'It\'s',
      (_, 1) => '${picked[odd.single].$2} is',
      _ => '${odd.length} of them are',
    };
    final choice = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(one ? 'Add a WebP copy instead?' : 'Add WebP copies instead?'),
        content: Text(
          '$which $kinds, which Miscord shows but some other Matrix apps '
          'don\'t. A WebP copy shows everywhere; one that moves keeps only its first frame.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Keep as it is')),
          TextButton(
            key: const ValueKey('webp-copies'),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(one ? 'Use a WebP copy' : 'Use WebP copies'),
          ),
        ],
      ),
    );
    if (choice == null) return null;
    if (!choice) return picked;
    final copy =
        widget.webCopy ??
        (data) async {
          final webp = await pictureWebCopy(data: data);
          return webp == null ? null : Uint8List.fromList(webp);
        };
    final out = [...picked];
    for (final i in odd) {
      final (bytes, name) = picked[i];
      final webp = await copy(bytes);
      if (webp == null) continue;
      final stem = name.contains('.') ? name.substring(0, name.lastIndexOf('.')) : name;
      out[i] = (webp, '$stem.webp');
    }
    return out;
  }

  /// A zip or a pack's JSON, by its name or its first bytes.
  static bool _isPackFile((Uint8List, String) file) {
    final (bytes, name) = file;
    final lower = name.toLowerCase();
    if (lower.endsWith('.zip') || lower.endsWith('.json')) return true;
    return bytes.length > 3 && bytes[0] == 0x50 && bytes[1] == 0x4B && bytes[2] == 0x03 && bytes[3] == 0x04;
  }

  /// A pack from elsewhere: its pictures go up as a pack of their own (in a
  /// server; into your own emoji otherwise), or one already on Matrix is
  /// copied, its pictures re-used.
  Future<void> _importPack(Uint8List bytes, String filename) async {
    final PackFileRead read;
    try {
      read = await (widget.readPack ?? (data, name) => readPackFile(data: data, filename: name))(bytes, filename);
    } catch (e) {
      _toast('Couldn\'t read $filename: ${errorText(e)}');
      return;
    }
    if (!mounted) return;
    if (read.onMatrix case final pack?) return _addMatrixPack(pack);
    await _uploadMany(
      [for (final p in read.pictures) (p.data, p.filename)],
      shortcodes: [for (final p in read.pictures) p.shortcode],
      newPack: widget.source is ServerEmoji ? read.name : null,
      skipped: read.skipped,
    );
  }

  /// A pack already on Matrix, from its JSON: copied as it is.
  Future<void> _addMatrixPack(ImagePack pack) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Add "${pack.name}"?'),
        content: Text(
          '${pack.images.length} ${pack.images.length == 1 ? 'picture' : 'pictures'} already on Matrix, '
          'added as they are, without uploading them again.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Add')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      switch (widget.source) {
        case ServerEmoji(:final spaceId):
          await widget.client.copyPackInto(roomId: spaceId, pack: pack);
          _toast('${pack.name} added');
        case PersonalEmoji():
          final added = await widget.client.copyPackImages(packId: _newPackId, images: pack.images);
          _toast(added == 0 ? 'You have all of them already' : '$added added');
      }
    } catch (e) {
      _toast('Couldn\'t add ${pack.name}: ${errorText(e)}');
    }
    await _load();
  }

  /// Several pictures at once, each named from its file (or as a pack
  /// named them), saved together; in a server, from a pack, as a new pack
  /// named [newPack] unless another's picked.
  Future<void> _uploadMany(
    List<(Uint8List, String)> picked, {
    List<String>? shortcodes,
    String? newPack,
    List<String> skipped = const [],
    bool offered = false,
  }) async {
    if (!offered) {
      final copies = await _offerWebCopies(picked);
      if (copies == null || !mounted) return;
      picked = copies;
    }
    final packs = _uploadPacks;
    final result = await showDialog<_BulkUpload>(
      context: context,
      builder: (_) => _BulkUploadDialog(files: picked, packs: packs, shortcodes: shortcodes, newPack: newPack),
    );
    if (result == null || !mounted) return;
    final images = [
      for (final (i, (bytes, filename)) in picked.indexed)
        NewPackImage(shortcode: result.shortcodes[i], data: bytes, filename: filename),
    ];
    final emoticon = result.use != EmojiUse.sticker;
    final sticker = result.use != EmojiUse.emoji;
    try {
      final failed = switch ((widget.source, result.newPack)) {
        (ServerEmoji(:final spaceId), final String name) => await widget.client.addPackImagesAsPack(
          roomId: spaceId,
          name: name,
          images: images,
          emoticon: emoticon,
          sticker: sticker,
        ),
        _ => await widget.client.addPackImages(
          packId: result.packId ?? (packs.firstOrNull?.id ?? _newPackId),
          images: images,
          emoticon: emoticon,
          sticker: sticker,
        ),
      };
      final added = picked.length - failed.length;
      _toast(
        [
          if (added > 0) '$added added',
          for (final f in failed) 'Couldn\'t add :${f.shortcode}:: ${f.error}',
          ...skipped.take(3).map((s) => 'Left out $s'),
          if (skipped.length > 3) 'and ${skipped.length - 3} more left out',
        ].join('\n'),
      );
    } catch (e) {
      _toast('Couldn\'t add them: ${errorText(e)}');
    }
    if (mounted) await _load();
  }

  Future<void> _rename(ImagePack pack, PackImage image) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _TextDialog(
        title: 'Rename :${image.shortcode}:',
        label: 'Name',
        initial: image.shortcode,
        prefix: ':',
        suffix: ':',
        check: (code) => _shortcode.hasMatch(code) ? null : 'Letters, numbers, _, - and + only',
      ),
    );
    if (name == null || name == image.shortcode || !mounted) return;
    try {
      await widget.client.renamePackImage(packId: pack.id, old: image.shortcode, new_: name);
    } catch (e) {
      _toast('Couldn\'t rename :${image.shortcode}:: ${errorText(e)}');
    }
    await _load();
  }

  Future<void> _renamePack(ImagePack pack) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _TextDialog(
        title: 'Rename the pack',
        label: 'Name',
        initial: pack.name,
        allowEmpty: true,
        check: (name) => name.length > 100 ? '100 characters at most' : null,
      ),
    );
    if (name == null || !mounted) return;
    try {
      await widget.client.setPackName(packId: pack.id, name: name.isEmpty ? null : name);
    } catch (e) {
      _toast('Couldn\'t rename the pack: ${errorText(e)}');
    }
    await _load();
  }

  Future<void> _packIcon(ImagePack pack, {required bool remove}) async {
    final chosen = remove ? null : await _pickOne();
    if ((!remove && chosen == null) || !mounted) return;
    final picked = chosen == null ? null : await fitPicture(context, chosen, PictureFrame.icon);
    if ((!remove && picked == null) || !mounted) return;
    try {
      await widget.client.setPackIcon(packId: pack.id, data: picked?.$1, filename: picked?.$2 ?? '');
    } catch (e) {
      _toast('Couldn\'t change the pack\'s icon: ${errorText(e)}');
    }
    await _load();
  }

  Future<void> _setEverywhere(ImagePack pack, bool on) async {
    setState(() => _everywhere = on ? {..._everywhere, pack.id} : _everywhere.difference({pack.id}));
    try {
      await widget.client.setPackEverywhere(packId: pack.id, enabled: on);
    } catch (e) {
      _toast('Couldn\'t change where you use it: ${errorText(e)}');
      await _load();
    }
  }

  Future<void> _remove(ImagePack pack, PackImage image) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Remove :${image.shortcode}:?'),
        content: const Text('Messages that already use it keep showing it.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(dialog, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.client.removePackImage(packId: pack.id, shortcode: image.shortcode);
    } catch (e) {
      _toast('Couldn\'t remove :${image.shortcode}:: ${errorText(e)}');
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final title = switch (widget.source) {
      ServerEmoji(:final name) => '$name emoji',
      PersonalEmoji() => 'Your emoji',
    };
    final packs = _packs;
    final images = [for (final p in packs ?? const <ImagePack>[]) ...p.images];
    final Widget body;
    if (_error != null) {
      body = Center(
        child: Text('Couldn\'t load the emoji: $_error', style: TextStyle(color: c.textMuted)),
      );
    } else if (packs == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 96),
        children: [
          Text(switch (widget.source) {
            ServerEmoji() =>
              'Everyone can use these in the server\'s channels, as emoji in messages and reactions, '
                  'or as stickers. Other Matrix apps that support image packs show them too.',
            PersonalEmoji() => 'Yours to use in every room, on all your devices.',
          }, style: TextStyle(color: c.textMuted)),
          if (!_canEdit) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: ShapeDecoration(
                color: c.sidebar,
                shape: context.shapes.control().copyWith(side: BorderSide(color: c.border)),
              ),
              child: Text(
                'Only people with permission to manage the server can change these.',
                style: TextStyle(color: c.text),
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (images.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Column(
                children: [
                  Icon(Icons.emoji_emotions_outlined, size: 48, color: c.textFaint),
                  const SizedBox(height: 12),
                  Text(
                    'No emoji yet',
                    style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                  if (_canEdit) ...[
                    const SizedBox(height: 4),
                    Text('Upload a picture to make the first one.', style: TextStyle(color: c.textMuted)),
                  ],
                ],
              ),
            ),
          for (final pack in packs)
            if (pack.images.isNotEmpty) ...[
              _PackHeader(
                pack: pack,
                onRename: _canEdit ? () => _renamePack(pack) : null,
                onIcon: _canEdit ? (remove) => _packIcon(pack, remove: remove) : null,
                // A server's pack can be used in every room of ours; our own already is.
                everywhere: pack.roomId == null ? null : _everywhere.contains(pack.id),
                onEverywhere: pack.roomId == null ? null : (on) => _setEverywhere(pack, on),
              ),
              for (final image in pack.images)
                _ImageRow(
                  image: image,
                  onRemove: _canEdit ? () => _remove(pack, image) : null,
                  onRename: _canEdit ? () => _rename(pack, image) : null,
                ),
            ],
        ],
      );
    }
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(
        backgroundColor: c.sidebar,
        foregroundColor: c.text,
        title: Text(title),
        actions: [
          TextButton.icon(
            onPressed: _browse,
            icon: const Icon(Icons.collections_outlined, size: 18),
            label: const Text('Find packs'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      floatingActionButton: _canEdit && packs != null
          ? FloatingActionButton.extended(
              onPressed: _upload,
              icon: const Icon(Icons.upload_rounded),
              label: const Text('Upload'),
            )
          : null,
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: body),
      ),
    );
  }
}

/// A pack's icon and name over its pictures, with what can be changed
/// about it.
class _PackHeader extends StatelessWidget {
  const _PackHeader({required this.pack, this.onRename, this.onIcon, this.everywhere, this.onEverywhere});

  final ImagePack pack;
  final VoidCallback? onRename;

  /// Picks a new icon, or removes it with true.
  final ValueChanged<bool>? onIcon;
  final bool? everywhere;
  final ValueChanged<bool>? onEverywhere;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (pack.avatarUrl case final icon?) ...[
                ShapeClip(
                  shape: context.shapes.icon(28),
                  child: SizedBox.square(
                    dimension: 28,
                    child: MxcImage(mxc: icon, size: 28, placeholder: const SizedBox.shrink()),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Text(
                  pack.name.toUpperCase(),
                  style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
                ),
              ),
              if (onRename != null || onIcon != null)
                PopupMenuButton<VoidCallback>(
                  tooltip: 'Pack options',
                  icon: Icon(Icons.more_horiz_rounded, color: c.textMuted),
                  color: c.panel,
                  onSelected: (action) => action(),
                  itemBuilder: (_) => [
                    if (onRename case final rename?) PopupMenuItem(value: rename, child: const Text('Rename pack')),
                    if (onIcon case final icon?) ...[
                      PopupMenuItem(value: () => icon(false), child: const Text('Change icon')),
                      if (pack.avatarUrl != null)
                        PopupMenuItem(value: () => icon(true), child: const Text('Remove icon')),
                    ],
                  ],
                ),
            ],
          ),
          if (everywhere case final on?)
            SwitchListTile(
              value: on,
              onChanged: onEverywhere,
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('Use in all your rooms', style: TextStyle(color: c.text)),
              subtitle: Text(
                'Only for you: these show in your picker everywhere, not just in this server.',
                style: TextStyle(color: c.textMuted, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

class _ImageRow extends StatelessWidget {
  const _ImageRow({required this.image, this.onRemove, this.onRename});

  final PackImage image;
  final VoidCallback? onRemove;
  final VoidCallback? onRename;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final use = switch ((image.emoticon, image.sticker)) {
      (true, true) => 'Emoji and sticker',
      (false, true) => 'Sticker',
      _ => 'Emoji',
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: ShapeDecoration(color: c.sidebar, shape: context.shapes.control()),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 40,
            child: HoverPlay(
              child: MxcImage(mxc: image.url, size: 40, fit: BoxFit.contain, placeholder: const SizedBox.shrink()),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ':${image.shortcode}:',
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                ),
                Text(use, style: TextStyle(color: c.textMuted, fontSize: 12)),
              ],
            ),
          ),
          if (onRename != null)
            IconButton(
              tooltip: 'Rename :${image.shortcode}:',
              onPressed: onRename,
              icon: Icon(Icons.edit_outlined, color: c.textMuted),
            ),
          if (onRemove != null)
            IconButton(
              tooltip: 'Remove :${image.shortcode}:',
              onPressed: onRemove,
              icon: Icon(Icons.delete_outline_rounded, color: c.textMuted),
            ),
        ],
      ),
    );
  }
}

typedef _Upload = ({String shortcode, EmojiUse use, String? packId, Uint8List bytes, String filename});

class _UploadDialog extends StatefulWidget {
  const _UploadDialog({required this.bytes, required this.filename, required this.packs});

  final Uint8List bytes;
  final String filename;
  final List<ImagePack> packs;

  @override
  State<_UploadDialog> createState() => _UploadDialogState();
}

class _UploadDialogState extends State<_UploadDialog> {
  late final _name = TextEditingController(text: shortcodeFromFilename(widget.filename));
  EmojiUse _use = EmojiUse.emoji;

  /// The picture as cropped, or as picked.
  late Uint8List _bytes = widget.bytes;
  late String _filename = widget.filename;

  Future<void> _edit() async {
    final edited = await editPicture(
      context,
      widget.bytes,
      widget.filename,
      _use == EmojiUse.sticker ? PictureFrame.sticker : PictureFrame.emoji,
    );
    if (edited == null || !mounted) return;
    setState(() {
      _bytes = edited.bytes;
      _filename = edited.filename;
    });
  }

  String? _packId;

  @override
  void initState() {
    super.initState();
    _packId = widget.packs.firstOrNull?.id;
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _code => _name.text.trim().replaceAll(':', '');

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final valid = _shortcode.hasMatch(_code);
    return AlertDialog(
      title: const Text('Add emoji'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: ShapeDecoration(color: c.chat, shape: context.shapes.control()),
                child: Image(
                  image: AnyPicture.memory(_bytes, maxSide: 256),
                  height: _use == EmojiUse.emoji ? 48 : 120,
                  fit: BoxFit.contain,
                  errorBuilder: brokenPicture(_use == EmojiUse.emoji ? 48 : 120),
                ),
              ),
            ),
            Center(
              child: TextButton.icon(
                onPressed: _edit,
                icon: const Icon(Icons.crop_rounded, size: 18),
                label: const Text('Crop or turn'),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _name,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Name',
                prefixText: ':',
                suffixText: ':',
                errorText: _code.isEmpty || valid ? null : 'Letters, numbers, _, - and + only',
              ),
            ),
            const SizedBox(height: 16),
            FitSegments<EmojiUse>(
              segments: const [
                (value: EmojiUse.emoji, label: 'Emoji', icon: null),
                (value: EmojiUse.sticker, label: 'Sticker', icon: null),
                (value: EmojiUse.both, label: 'Both', icon: null),
              ],
              selected: _use,
              onChanged: (u) => setState(() => _use = u),
            ),
            if (widget.packs.length > 1) ...[
              const SizedBox(height: 16),
              DropdownButton<String>(
                value: _packId,
                isExpanded: true,
                items: [for (final p in widget.packs) DropdownMenuItem(value: p.id, child: Text(p.name))],
                onChanged: (id) => setState(() => _packId = id),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(
          onPressed: valid
              ? () => Navigator.pop(context, (
                  shortcode: _code,
                  use: _use,
                  packId: _packId,
                  bytes: _bytes,
                  filename: _filename,
                ))
              : null,
          child: const Text('Add'),
        ),
      ],
    );
  }
}

/// With [newPack], a new pack of that name rather than [packId].
typedef _BulkUpload = ({List<String> shortcodes, EmojiUse use, String? packId, String? newPack});

/// Several pictures to add at once: each named from its file, which can be
/// changed, all for the same use and pack.
class _BulkUploadDialog extends StatefulWidget {
  const _BulkUploadDialog({required this.files, required this.packs, this.shortcodes, this.newPack});

  final List<(Uint8List, String)> files;
  final List<ImagePack> packs;

  /// The names they came with, rather than their files'.
  final List<String>? shortcodes;

  /// A pack's name, offered as a new pack (first, and picked).
  final String? newPack;

  @override
  State<_BulkUploadDialog> createState() => _BulkUploadDialogState();
}

class _BulkUploadDialogState extends State<_BulkUploadDialog> {
  late final _names = [
    for (final (i, (_, filename)) in widget.files.indexed)
      TextEditingController(text: widget.shortcodes?[i] ?? shortcodeFromFilename(filename)),
  ];
  EmojiUse _use = EmojiUse.emoji;
  late String? _packId = widget.newPack != null ? _newPackChoice : widget.packs.firstOrNull?.id;
  late final _packName = TextEditingController(text: widget.newPack);

  /// The dropdown's "new pack" entry.
  static const _newPackChoice = '\u0000new';

  @override
  void initState() {
    super.initState();
    for (final n in _names) {
      n.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final n in _names) {
      n.dispose();
    }
    _packName.dispose();
    super.dispose();
  }

  List<String> get _codes => [for (final n in _names) n.text.trim().replaceAll(':', '')];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final codes = _codes;
    final newPack = _packId == _newPackChoice;
    final valid =
        codes.every(_shortcode.hasMatch) &&
        codes.toSet().length == codes.length &&
        (!newPack || _packName.text.trim().isNotEmpty);
    return AlertDialog(
      title: Text('Add ${widget.files.length} emoji'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final (i, (bytes, _)) in widget.files.indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: ShapeDecoration(color: c.chat, shape: context.shapes.control()),
                            child: Image(
                              image: AnyPicture.memory(bytes, maxSide: 96),
                              width: 32,
                              height: 32,
                              fit: BoxFit.contain,
                              errorBuilder: brokenPicture(32),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: TextField(
                              controller: _names[i],
                              decoration: InputDecoration(
                                isDense: true,
                                prefixText: ':',
                                suffixText: ':',
                                errorText: codes[i].isEmpty || _shortcode.hasMatch(codes[i])
                                    ? (codes.indexOf(codes[i]) != i ? 'Already used above' : null)
                                    : 'Letters, numbers, _, - and + only',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            FitSegments<EmojiUse>(
              segments: const [
                (value: EmojiUse.emoji, label: 'Emoji', icon: null),
                (value: EmojiUse.sticker, label: 'Stickers', icon: null),
                (value: EmojiUse.both, label: 'Both', icon: null),
              ],
              selected: _use,
              onChanged: (u) => setState(() => _use = u),
            ),
            if (widget.packs.length > 1 || widget.newPack != null) ...[
              const SizedBox(height: 16),
              DropdownButton<String>(
                value: _packId,
                isExpanded: true,
                items: [
                  if (widget.newPack != null) const DropdownMenuItem(value: _newPackChoice, child: Text('A new pack')),
                  for (final p in widget.packs) DropdownMenuItem(value: p.id, child: Text(p.name)),
                ],
                onChanged: (id) => setState(() => _packId = id),
              ),
            ],
            if (newPack) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _packName,
                decoration: const InputDecoration(isDense: true, labelText: 'Pack name'),
                onChanged: (_) => setState(() {}),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(
          onPressed: valid
              ? () => Navigator.pop(context, (
                  shortcodes: codes,
                  use: _use,
                  packId: newPack ? null : _packId,
                  newPack: newPack ? _packName.text.trim() : null,
                ))
              : null,
          child: Text('Add ${widget.files.length}'),
        ),
      ],
    );
  }
}

/// Asks for a line of text: a new shortcode or pack name.
class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.label,
    required this.initial,
    this.prefix,
    this.suffix,
    this.check,
    this.allowEmpty = false,
  });

  final String title;
  final String label;
  final String initial;
  final String? prefix;
  final String? suffix;

  /// What's wrong with the text, or null when it'll do.
  final String? Function(String text)? check;
  final bool allowEmpty;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _text = TextEditingController(text: widget.initial)..addListener(() => setState(() {}));

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String get _value => widget.prefix == ':' ? _text.text.trim().replaceAll(':', '') : _text.text.trim();

  @override
  Widget build(BuildContext context) {
    final value = _value;
    final error = value.isEmpty ? null : widget.check?.call(value);
    final ok = error == null && (widget.allowEmpty || value.isNotEmpty);
    void done() => Navigator.pop(context, _value);
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 360,
        child: TextField(
          controller: _text,
          autofocus: true,
          onSubmitted: ok ? (_) => done() : null,
          decoration: InputDecoration(
            labelText: widget.label,
            prefixText: widget.prefix,
            suffixText: widget.suffix,
            errorText: error,
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: ok ? done : null, child: const Text('Save')),
      ],
    );
  }
}
