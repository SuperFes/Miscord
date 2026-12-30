import 'dart:io';
import 'dart:typed_data';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pasteboard/pasteboard.dart';

import '../limits.dart';
import '../sailfish.dart' show isSailfish, sailfishClipboard;
import '../theme.dart';
import '../picture_formats.dart';
import '../picture_edit/edit.dart';
import '../picture_edit/editor.dart';
import '../l10n.dart';

/// A file waiting in the composer to be sent: one on disk, or bytes such as
/// a pasted image.
class PendingUpload {
  PendingUpload.file(String this.path, {String? name})
    : bytes = null,
      name = name ?? path.split(Platform.pathSeparator).last;

  PendingUpload.bytes(Uint8List this.bytes, {required this.name}) : path = null;

  /// [from], edited in the picture editor: [bytes] go instead, its alt
  /// text kept, and the original kept to edit again from.
  PendingUpload.edited(PendingUpload from, EditedPicture edited)
    : bytes = edited.bytes,
      name = edited.filename,
      path = null,
      original = from.original ?? from,
      edit = edited.edit {
    altText = from.altText;
    viewOnce = from.viewOnce;
  }

  final String? path;
  final Uint8List? bytes;
  final String name;

  /// Before it was edited, and what was done to it.
  PendingUpload? original;
  PictureEdit? edit;

  Future<Uint8List> read() async => bytes ?? await File(path!).readAsBytes();

  /// A picture's description for those who can't see it, sent as its alt
  /// text.
  String? altText;

  /// Opens once for each person, then goes (pictures and videos).
  bool viewOnce = false;

  bool get isImage => isPictureName(name);

  /// A video, by its name.
  bool get isVideo => const {'mp4', 'webm', 'mov', 'mkv', 'm4v'}.contains(name.split('.').last.toLowerCase());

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
    return bytes != null ? AnyPicture.memory(bytes, maxSide: 512) : AnyPicture.file(path!, maxSide: 512);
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
    if (isSailfish) {
      final got = await sailfishClipboard();
      final local = [
        for (final f in got.files)
          if (File(f).existsSync()) PendingUpload.file(f),
      ];
      if (local.isNotEmpty) return local;
      final image = got.image;
      return image == null ? const [] : [PendingUpload.file(image, name: 'image.png')];
    }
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
    this.thread,
  });

  final String roomName;

  /// The thread (or forum post) the files go to, when it's one.
  final String? thread;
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
                            switch (widget.thread) {
                              final t? => context.l.uploadToThread(t),
                              null => context.l.uploadTo(widget.roomName),
                            },
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            context.l.addACommentBeforeSendingIf,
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
  const AttachmentTray({super.key, required this.files, required this.onRemove, this.onReplace});

  final List<PendingUpload> files;
  final ValueChanged<PendingUpload> onRemove;

  /// A picture edited: the first goes, the second takes its place.
  final void Function(PendingUpload old, PendingUpload edited)? onReplace;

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
        itemBuilder: (context, i) => _AttachmentCard(
          file: files[i],
          onRemove: () => onRemove(files[i]),
          onReplace: onReplace == null ? null : (edited) => onReplace!(files[i], edited),
        ),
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
      title: Text(context.l.describeThePicture),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l.forPeopleWhoCantSeeIt, style: TextStyle(color: c.textMuted, fontSize: 13)),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('alt-text'),
              controller: _text,
              autofocus: true,
              minLines: 2,
              maxLines: 6,
              maxLength: 1500,
              decoration: InputDecoration(hintText: context.l.whatsInIt),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
        FilledButton(
          key: const ValueKey('alt-text-save'),
          onPressed: () => Navigator.pop(context, _text.text),
          child: Text(context.l.save),
        ),
      ],
    );
  }
}

class _AttachmentCard extends StatefulWidget {
  const _AttachmentCard({required this.file, required this.onRemove, this.onReplace});

  final PendingUpload file;
  final VoidCallback onRemove;
  final ValueChanged<PendingUpload>? onReplace;

  @override
  State<_AttachmentCard> createState() => _AttachmentCardState();
}

class _AttachmentCardState extends State<_AttachmentCard> {
  PendingUpload get file => widget.file;

  /// Opens the editor on the picture as it was picked, with what was done
  /// to it before.
  Future<void> _edit() async {
    final from = file.original ?? file;
    final Uint8List bytes;
    try {
      bytes = await from.read();
    } on FileSystemException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(context.l.couldntOpenIt(e.message))));
      return;
    }
    if (!mounted) return;
    final edited = await editPicture(
      context,
      bytes,
      from.name,
      PictureFrame.message,
      tools: const {EditTool.tone, EditTool.draw, EditTool.hide},
      edit: file.edit,
    );
    if (edited == null || !mounted) return;
    widget.onReplace?.call(PendingUpload.edited(file, edited));
  }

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
                // Pictures may go smaller; anything else goes as it is.
                if (serverLimits.value?.upload case final max? when size != null && !file.isImage && size > max.toInt())
                  Text(
                    context.l.overYourServersLimit(sizeText(max.toInt())),
                    maxLines: 2,
                    style: TextStyle(color: c.warning, fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
                if (file.viewOnce)
                  Text(
                    context.l.viewOnce,
                    style: TextStyle(color: c.accent, fontSize: 11.5, fontWeight: FontWeight.w600),
                  ),
              ],
            ),
          ),
          Positioned(
            top: -8,
            right: -8,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (file.isImage && widget.onReplace != null) ...[
                  _corner(
                    context,
                    key: const ValueKey('edit-upload'),
                    tip: context.l.editCropDrawHideAPart,
                    icon: Icon(Icons.edit_rounded, size: 17, color: file.edit == null ? c.textMuted : c.accent),
                    onTap: _edit,
                  ),
                  const SizedBox(width: 4),
                ],
                if (file.isImage) ...[
                  _corner(
                    context,
                    key: const ValueKey('describe-upload'),
                    tip: alt == null ? context.l.describeItAltText : context.l.changeItsDescription,
                    icon: SizedBox(
                      height: 17,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Center(
                          widthFactor: 1,
                          child: Text(
                            context.l.alt,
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
                if (file.isImage || file.isVideo) ...[
                  _corner(
                    context,
                    key: const ValueKey('view-once-upload'),
                    tip: '${context.l.viewOnce}: ${context.l.viewOnceAbout}',
                    icon: Icon(
                      file.viewOnce ? Icons.looks_one_rounded : Icons.looks_one_outlined,
                      size: 17,
                      color: file.viewOnce ? c.accent : c.textMuted,
                    ),
                    onTap: () => setState(() => file.viewOnce = !file.viewOnce),
                  ),
                  const SizedBox(width: 4),
                ],
                _corner(
                  context,
                  tip: context.l.removeAttachment,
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
