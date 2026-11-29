import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../media.dart';
import '../rust/api/client.dart';
import '../rust/api/timeline_types.dart';
import '../theme.dart';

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
  const EmojiManager({super.key, required this.client, required this.source, this.pickImage});

  final MiscordClient client;
  final EmojiSource source;

  /// Overrides the file picker, for tests.
  final Future<(Uint8List, String)?> Function()? pickImage;

  @override
  State<EmojiManager> createState() => _EmojiManagerState();
}

class _EmojiManagerState extends State<EmojiManager> {
  List<ImagePack>? _packs;
  bool _canEdit = false;
  String _newPackId = 'user';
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
          if (!mounted) return;
          setState(() {
            _packs = room.packs;
            _canEdit = room.canEdit;
            _newPackId = room.newPackId;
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

  void _toast(String message) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  Future<(Uint8List, String)?> _pick() async {
    final pick = widget.pickImage;
    if (pick != null) return pick();
    const images = XTypeGroup(
      label: 'Images',
      extensions: ['png', 'jpg', 'jpeg', 'gif', 'webp'],
      mimeTypes: ['image/png', 'image/jpeg', 'image/gif', 'image/webp'],
      uniformTypeIdentifiers: ['public.image'],
    );
    final file = await openFile(acceptedTypeGroups: const [images]);
    if (file == null) return null;
    return (await file.readAsBytes(), file.name);
  }

  Future<void> _upload() async {
    final picked = await _pick();
    if (picked == null || !mounted) return;
    final packs = [
      for (final p in _packs ?? const <ImagePack>[])
        if (p.roomId != null || widget.source is PersonalEmoji) p,
    ];
    final result = await showDialog<_Upload>(
      context: context,
      builder: (_) => _UploadDialog(bytes: picked.$1, filename: picked.$2, packs: packs),
    );
    if (result == null || !mounted) return;
    try {
      await widget.client.addPackImage(
        packId: result.packId ?? (packs.firstOrNull?.id ?? _newPackId),
        shortcode: result.shortcode,
        data: picked.$1,
        filename: picked.$2,
        emoticon: result.use != EmojiUse.sticker,
        sticker: result.use != EmojiUse.emoji,
      );
      _toast(':${result.shortcode}: added');
    } catch (e) {
      _toast('Couldn\'t add :${result.shortcode}:: $e');
    }
    await _load();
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
      _toast('Couldn\'t remove :${image.shortcode}:: $e');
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
              if (packs.where((p) => p.images.isNotEmpty).length > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 8),
                  child: Text(
                    pack.name.toUpperCase(),
                    style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
                  ),
                ),
              for (final image in pack.images)
                _ImageRow(image: image, onRemove: _canEdit ? () => _remove(pack, image) : null),
            ],
        ],
      );
    }
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(backgroundColor: c.sidebar, foregroundColor: c.text, title: Text(title)),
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

class _ImageRow extends StatelessWidget {
  const _ImageRow({required this.image, this.onRemove});

  final PackImage image;
  final VoidCallback? onRemove;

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
