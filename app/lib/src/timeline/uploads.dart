import 'dart:io';
import 'dart:typed_data';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pasteboard/pasteboard.dart';

import '../theme.dart';

/// A file waiting in the composer to be sent: one on disk, or bytes such as
/// a pasted image.
class PendingUpload {
  PendingUpload.file(String this.path, {String? name})
    : bytes = null,
      name = name ?? path.split(Platform.pathSeparator).last;

  PendingUpload.bytes(Uint8List this.bytes, {required this.name}) : path = null;

  final String? path;
  final Uint8List? bytes;
  final String name;

  /// A picture's description for those who can't see it, sent as its alt
  /// text.
  String? altText;

  static const _imageExtensions = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'};

  bool get isImage => _imageExtensions.contains(name.split('.').last.toLowerCase());

  /// Size in bytes, or null if the file can't be read.
  int? get size {
    final bytes = this.bytes;
    if (bytes != null) return bytes.length;
    try {
      return File(path!).lengthSync();
    } on FileSystemException {
      return null;
    }
  }

  ImageProvider? get preview {
    if (!isImage) return null;
    final bytes = this.bytes;
    return bytes != null ? MemoryImage(bytes) : FileImage(File(path!));
  }
}

/// "1.4 MB", "820 KB", "12 bytes".
String formatBytes(int bytes) {
  if (bytes < 1000) return '$bytes bytes';
  if (bytes < 1000 * 1000) return '${(bytes / 1000).round()} KB';
  if (bytes < 1000 * 1000 * 1000) return '${(bytes / 1000 / 1000).toStringAsFixed(1)} MB';
  return '${(bytes / 1000 / 1000 / 1000).toStringAsFixed(2)} GB';
}

/// Opens the platform file picker.
Future<List<PendingUpload>> pickUploads() async {
  final files = await openFiles();
  return [for (final f in files) PendingUpload.file(f.path, name: f.name)];
}

/// Files or an image on the clipboard, or an empty list when it holds
/// neither (usually text, which the caller should paste instead).
Future<List<PendingUpload>> clipboardUploads() async {
  try {
    final files = await Pasteboard.files();
    final local = [
      for (final f in files)
        if (File(f).existsSync()) PendingUpload.file(f),
    ];
    if (local.isNotEmpty) return local;
    final image = await Pasteboard.image;
    if (image != null && image.isNotEmpty) return [PendingUpload.bytes(image, name: 'image.png')];
  } catch (e) {
    debugPrint('clipboard: $e');
  }
  return const [];
}

/// Lets files be dragged onto [child], showing a Discord-style overlay
/// while they hover.
class UploadDropTarget extends StatefulWidget {
  const UploadDropTarget({
    super.key,
    required this.roomName,
    required this.onFiles,
    required this.child,
    this.enabled = true,
  });

  final String roomName;
  final ValueChanged<List<PendingUpload>> onFiles;
  final Widget child;
  final bool enabled;

  @override
  State<UploadDropTarget> createState() => _UploadDropTargetState();
}

class _UploadDropTargetState extends State<UploadDropTarget> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DropTarget(
      enable: widget.enabled,
      onDragEntered: (_) => setState(() => _hovering = true),
      onDragExited: (_) => setState(() => _hovering = false),
      onDragDone: (details) {
        setState(() => _hovering = false);
        final files = [
          for (final f in details.files)
            if (f.path.isNotEmpty && !FileSystemEntity.isDirectorySync(f.path))
              PendingUpload.file(f.path, name: f.name),
        ];
        if (files.isNotEmpty) widget.onFiles(files);
      },
      child: Stack(
        children: [
          widget.child,
          if (_hovering)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  color: Colors.black.withValues(alpha: 0.6),
                  alignment: Alignment.center,
                  child: Container(
                    width: 300,
                    padding: const EdgeInsets.all(8),
                    decoration: ShapeDecoration(color: c.accent, shape: context.shapes.surface(16)),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                      decoration: ShapeDecoration(
                        shape: context.shapes.surface(10).copyWith(side: BorderSide(color: Colors.white54, width: 2)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.upload_file_rounded, color: Colors.white, size: 48),
                          const SizedBox(height: 12),
                          Text(
                            'Upload to #${widget.roomName}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Add a comment before sending, if you like.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The files about to be sent, as cards above the message box.
class AttachmentTray extends StatelessWidget {
  const AttachmentTray({super.key, required this.files, required this.onRemove});

  final List<PendingUpload> files;
  final ValueChanged<PendingUpload> onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      height: 196,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 14, 12, 12),
        itemCount: files.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) => _AttachmentCard(file: files[i], onRemove: () => onRemove(files[i])),
      ),
    );
  }
}

/// Asks for [file]'s alt text; true once it's changed.
Future<bool> describeUpload(BuildContext context, PendingUpload file) async {
  final text = await showDialog<String>(
    context: context,
    builder: (context) => _AltTextDialog(initial: file.altText ?? ''),
  );
  if (text == null) return false;
  final trimmed = text.trim();
  file.altText = trimmed.isEmpty ? null : trimmed;
  return true;
}

class _AltTextDialog extends StatefulWidget {
  const _AltTextDialog({required this.initial});

  final String initial;

  @override
  State<_AltTextDialog> createState() => _AltTextDialogState();
}

class _AltTextDialogState extends State<_AltTextDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      title: const Text('Describe the picture'),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'For people who can\'t see it: screen readers read it out, and it shows when the picture\'s '
              'hovered or held.',
              style: TextStyle(color: c.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('alt-text'),
              controller: _text,
              autofocus: true,
              minLines: 2,
              maxLines: 6,
              maxLength: 1500,
              decoration: const InputDecoration(hintText: 'What\'s in it'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          key: const ValueKey('alt-text-save'),
          onPressed: () => Navigator.pop(context, _text.text),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _AttachmentCard extends StatefulWidget {
  const _AttachmentCard({required this.file, required this.onRemove});

  final PendingUpload file;
  final VoidCallback onRemove;

  @override
  State<_AttachmentCard> createState() => _AttachmentCardState();
}

class _AttachmentCardState extends State<_AttachmentCard> {
  PendingUpload get file => widget.file;

  Widget _corner(
    BuildContext context, {
    required String tip,
    required Widget icon,
    required VoidCallback onTap,
    Key? key,
  }) {
    final c = context.colors;
    return Material(
      color: c.panel,
      shape: CircleBorder(side: BorderSide(color: c.border)),
      child: InkWell(
        key: key,
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Tooltip(
          message: tip,
          child: Padding(padding: const EdgeInsets.all(5), child: icon),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final preview = file.preview;
    final alt = file.altText;
    final size = file.size;
    return SizedBox(
      width: 168,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: ShapeDecoration(
              color: c.elevated,
              shape: context.shapes.control().copyWith(side: BorderSide(color: c.border)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: ShapeClip(
                    shape: context.shapes.surface(4),
                    child: Container(
                      color: c.panel,
                      alignment: Alignment.center,
                      child: preview != null
                          ? Image(
                              image: preview,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              height: double.infinity,
                              errorBuilder: (_, _, _) => Icon(Icons.broken_image_outlined, color: c.textFaint),
                            )
                          : Icon(fileIcon(file.name), color: c.accent, size: 44),
                    ),
                  ),
                ),
                if (alt != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      alt,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.textMuted, fontSize: 11.5, fontStyle: FontStyle.italic),
                    ),
                  ),
                const SizedBox(height: 8),
                Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.text, fontSize: 13, fontWeight: FontWeight.w500),
                ),
                if (size != null) Text(formatBytes(size), style: TextStyle(color: c.textFaint, fontSize: 11.5)),
              ],
            ),
          ),
          Positioned(
            top: -8,
            right: -8,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (file.isImage) ...[
                  _corner(
                    context,
                    key: const ValueKey('describe-upload'),
                    tip: alt == null ? 'Describe it (alt text)' : 'Change its description',
                    icon: SizedBox(
                      height: 17,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Center(
                          widthFactor: 1,
                          child: Text(
                            'ALT',
                            maxLines: 1,
                            softWrap: false,
                            style: TextStyle(
                              color: alt == null ? c.textMuted : c.accent,
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                    onTap: () async {
                      if (await describeUpload(context, file) && mounted) setState(() {});
                    },
                  ),
                  const SizedBox(width: 4),
                ],
                _corner(
                  context,
                  tip: 'Remove attachment',
                  icon: Icon(Icons.delete_outline_rounded, size: 17, color: c.mention),
                  onTap: widget.onRemove,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Icon for a file, from its name.
IconData fileIcon(String name) => switch (name.split('.').last.toLowerCase()) {
  'mp4' || 'mkv' || 'webm' || 'mov' || 'avi' => Icons.movie_rounded,
  'mp3' || 'ogg' || 'opus' || 'flac' || 'wav' || 'm4a' => Icons.audiotrack_rounded,
  'zip' || 'tar' || 'gz' || 'xz' || '7z' || 'rar' => Icons.folder_zip_rounded,
  'pdf' => Icons.picture_as_pdf_rounded,
  _ => Icons.insert_drive_file_rounded,
};
