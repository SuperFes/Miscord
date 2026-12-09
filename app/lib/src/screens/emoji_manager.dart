import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../media.dart';
import '../rust/api/client.dart';
import '../rust/api/timeline_types.dart';
import '../theme.dart';
import '../errors.dart';
import 'pack_browser.dart';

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
  });

  final MiscordClient client;
  final EmojiSource source;

  /// Overrides the pack browser's calls, for tests.
  final PackCalls? packCalls;

  /// Overrides the file picker, for tests: one picture, or several.
  final Future<(Uint8List, String)?> Function()? pickImage;
  final Future<List<(Uint8List, String)>> Function()? pickImages;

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

  void _toast(String message) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  static const _images = XTypeGroup(
    label: 'Images',
    extensions: ['png', 'jpg', 'jpeg', 'gif', 'webp'],
    mimeTypes: ['image/png', 'image/jpeg', 'image/gif', 'image/webp'],
    uniformTypeIdentifiers: ['public.image'],
  );

  /// Pictures to upload: one or many, as Discord's upload takes.
  Future<List<(Uint8List, String)>> _pickMany() async {
    if (widget.pickImages case final pick?) return pick();
    if (widget.pickImage case final pick?) return [?await pick()];
    final files = await openFiles(acceptedTypeGroups: const [_images]);
    return [for (final f in files) (await f.readAsBytes(), f.name)];
  }

  Future<(Uint8List, String)?> _pickOne() async {
    if (widget.pickImage case final pick?) return pick();
    final file = await openFile(acceptedTypeGroups: const [_images]);
    if (file == null) return null;
    return (await file.readAsBytes(), file.name);
  }

  /// The packs pictures can go in.
  List<ImagePack> get _uploadPacks => [
    for (final p in _packs ?? const <ImagePack>[])
      if (p.roomId != null || widget.source is PersonalEmoji) p,
  ];

  Future<void> _upload() async {
    final picked = await _pickMany();
    if (picked.isEmpty || !mounted) return;
    if (picked.length > 1) return _uploadMany(picked);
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
        data: picked.single.$1,
        filename: picked.single.$2,
        emoticon: result.use != EmojiUse.sticker,
        sticker: result.use != EmojiUse.emoji,
      );
      _toast(':${result.shortcode}: added');
    } catch (e) {
      _toast('Couldn\'t add :${result.shortcode}:: ${errorText(e)}');
    }
    await _load();
  }

  /// Several pictures at once, each named from its file, saved together.
  Future<void> _uploadMany(List<(Uint8List, String)> picked) async {
    final packs = _uploadPacks;
    final result = await showDialog<_BulkUpload>(
      context: context,
      builder: (_) => _BulkUploadDialog(files: picked, packs: packs),
    );
    if (result == null || !mounted) return;
    try {
      final failed = await widget.client.addPackImages(
        packId: result.packId ?? (packs.firstOrNull?.id ?? _newPackId),
        images: [
          for (final (i, (bytes, filename)) in picked.indexed)
            NewPackImage(shortcode: result.shortcodes[i], data: bytes, filename: filename),
        ],
        emoticon: result.use != EmojiUse.sticker,
        sticker: result.use != EmojiUse.emoji,
      );
      final added = picked.length - failed.length;
      _toast(
        [
          if (added > 0) '$added added',
          for (final f in failed) 'Couldn\'t add :${f.shortcode}:: ${f.error}',
        ].join('\n'),
      );
    } catch (e) {
      _toast('Couldn\'t add them: ${errorText(e)}');
    }
    await _load();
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
    final picked = remove ? null : await _pickOne();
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

typedef _Upload = ({String shortcode, EmojiUse use, String? packId});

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
                child: Image.memory(widget.bytes, height: _use == EmojiUse.emoji ? 48 : 120, fit: BoxFit.contain),
              ),
            ),
            const SizedBox(height: 16),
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
            SegmentedButton<EmojiUse>(
              segments: const [
                ButtonSegment(value: EmojiUse.emoji, label: Text('Emoji')),
                ButtonSegment(value: EmojiUse.sticker, label: Text('Sticker')),
                ButtonSegment(value: EmojiUse.both, label: Text('Both')),
              ],
              selected: {_use},
              onSelectionChanged: (s) => setState(() => _use = s.single),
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
          onPressed: valid ? () => Navigator.pop(context, (shortcode: _code, use: _use, packId: _packId)) : null,
          child: const Text('Add'),
        ),
      ],
    );
  }
}

typedef _BulkUpload = ({List<String> shortcodes, EmojiUse use, String? packId});

/// Several pictures to add at once: each named from its file, which can be
/// changed, all for the same use and pack.
class _BulkUploadDialog extends StatefulWidget {
  const _BulkUploadDialog({required this.files, required this.packs});

  final List<(Uint8List, String)> files;
  final List<ImagePack> packs;

  @override
  State<_BulkUploadDialog> createState() => _BulkUploadDialogState();
}

class _BulkUploadDialogState extends State<_BulkUploadDialog> {
  late final _names = [
    for (final (_, filename) in widget.files) TextEditingController(text: shortcodeFromFilename(filename)),
  ];
  EmojiUse _use = EmojiUse.emoji;
  late String? _packId = widget.packs.firstOrNull?.id;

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
    super.dispose();
  }

  List<String> get _codes => [for (final n in _names) n.text.trim().replaceAll(':', '')];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final codes = _codes;
    final valid = codes.every(_shortcode.hasMatch) && codes.toSet().length == codes.length;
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
                            child: Image.memory(bytes, width: 32, height: 32, fit: BoxFit.contain),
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
            SegmentedButton<EmojiUse>(
              segments: const [
                ButtonSegment(value: EmojiUse.emoji, label: Text('Emoji')),
                ButtonSegment(value: EmojiUse.sticker, label: Text('Stickers')),
                ButtonSegment(value: EmojiUse.both, label: Text('Both')),
              ],
              selected: {_use},
              onSelectionChanged: (s) => setState(() => _use = s.single),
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
          onPressed: valid ? () => Navigator.pop(context, (shortcodes: codes, use: _use, packId: _packId)) : null,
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
