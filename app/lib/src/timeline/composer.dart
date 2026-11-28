import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../rust/api/timeline_types.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/emoji_picker.dart';
import 'timeline_controller.dart';
import 'uploads.dart';

/// Message box. Enter sends and Shift+Enter adds a line on desktop; on
/// touch devices Enter adds a line and the send button sends. Up arrow in an
/// empty box edits your last message, Escape cancels a reply or edit.
/// Files come from the "+" button, pasting or dropping them on the room,
/// and wait above the box until the message is sent.
class Composer extends StatefulWidget {
  const Composer({super.key, required this.controller, required this.roomName, required this.onError});

  final TimelineController controller;
  final String roomName;
  final ValueChanged<String> onError;

  @override
  State<Composer> createState() => _ComposerState();
}

class _ComposerState extends State<Composer> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  EventEntry? _lastEditing;

  TimelineController get _c => widget.controller;

  bool get _touch => switch (Theme.of(context).platform) {
    TargetPlatform.android || TargetPlatform.iOS => true,
    _ => false,
  };

  @override
  void initState() {
    super.initState();
    _c.addListener(_onControllerChange);
    _text.addListener(_onTextChange);
  }

  @override
  void didUpdateWidget(Composer old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onControllerChange);
      widget.controller.addListener(_onControllerChange);
      _text.clear();
    }
  }

  @override
  void dispose() {
    _c.removeListener(_onControllerChange);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onTextChange() {
    _c.composing(_text.text.trim().isNotEmpty && _c.editing == null);
    setState(() {});
  }

  void _onControllerChange() {
    final editing = _c.editing;
    if (editing != _lastEditing) {
      // Entering edit mode loads the message; leaving it clears the box.
      if (editing != null) {
        final body = switch (editing.content) {
          EntryContent_Text(:final body) => body,
          _ => '',
        };
        _text.value = TextEditingValue(
          text: body,
          selection: TextSelection.collapsed(offset: body.length),
        );
      } else if (_lastEditing != null) {
        _text.clear();
      }
      _lastEditing = editing;
    }
    if (editing != null || _c.replyingTo != null) _focus.requestFocus();
    setState(() {});
  }

  bool get _canSend => _text.text.trim().isNotEmpty || _c.editing != null || _c.attachments.isNotEmpty;

  Future<void> _send() async {
    final text = _text.text;
    if (!_canSend) return;
    _text.clear();
    _lastEditing = null;
    try {
      await _c.submit(text);
    } on UploadFailed catch (e) {
      if (e.captionLost && _text.text.isEmpty) _text.text = text;
      widget.onError(e.message);
    } catch (e) {
      _text.text = text;
      widget.onError('$e');
    }
  }

  Future<void> _pick() async {
    try {
      final files = await pickUploads();
      if (files.isNotEmpty) _c.attach(files);
    } catch (e) {
      widget.onError('Couldn\'t open the file picker: $e');
    }
    _focus.requestFocus();
  }

  /// Ctrl+V: attach copied files or an image, otherwise paste text.
  Future<void> _paste() async {
    final files = await clipboardUploads();
    if (files.isNotEmpty) {
      _c.attach(files);
      return;
    }
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (text != null && text.isNotEmpty) _insert(text);
  }

  /// Images from Android keyboards (GIFs, stickers, screenshots).
  void _onContentInserted(KeyboardInsertedContent content) {
    final data = content.data;
    if (data == null || data.isEmpty) return;
    final ext = content.mimeType.split('/').last;
    final name = Uri.tryParse(content.uri)?.pathSegments.lastOrNull ?? 'image';
    _c.attach([PendingUpload.bytes(data, name: name.contains('.') ? name : '$name.$ext')]);
  }

  void _insert(String text) {
    final value = _text.value;
    final selection = value.selection.isValid ? value.selection : TextSelection.collapsed(offset: value.text.length);
    final updated = value.text.replaceRange(selection.start, selection.end, text);
    _text.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: selection.start + text.length),
    );
    _focus.requestFocus();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    if (key == LogicalKeyboardKey.enter && !shift && !_touch) {
      _send();
      return KeyEventResult.handled;
    }
    final primary = HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed;
    if (key == LogicalKeyboardKey.keyV && primary && !shift && _c.editing == null) {
      _paste();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape && (_c.editing != null || _c.replyingTo != null)) {
      _c.editing != null ? _c.edit(null) : _c.replyTo(null);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp && _text.text.isEmpty) {
      final last = _c.lastEditable;
      if (last != null) {
        _c.edit(last);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final reply = _c.replyingTo;
    final editing = _c.editing;

    Widget? banner;
    if (reply != null) {
      final name = displayName(reply.sender, reply.senderName);
      banner = _Banner(
        onClose: () => _c.replyTo(null),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'Replying to ',
                style: TextStyle(color: c.textMuted),
              ),
              TextSpan(
                text: name,
                style: TextStyle(color: userColor(reply.sender), fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      );
    } else if (editing != null) {
      banner = _Banner(
        onClose: () => _c.edit(null),
        child: Text(
          _touch ? 'Editing message' : 'Editing message · Escape to cancel · Enter to save',
          style: TextStyle(color: c.textMuted),
        ),
      );
    }

    return Padding(
      // The typing indicator below fills the space under the box.
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: BoxDecoration(
          color: c.panel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: c.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ?banner,
            if (_c.attachments.isNotEmpty && editing == null)
              AttachmentTray(files: _c.attachments, onRemove: _c.detach),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (editing == null)
                  Padding(
                    padding: const EdgeInsets.only(left: 6, bottom: 6),
                    child: IconButton(
                      tooltip: 'Upload a file',
                      onPressed: _pick,
                      icon: Icon(Icons.add_circle_rounded, color: c.textMuted),
                    ),
                  ),
                Expanded(
                  child: Focus(
                    onKeyEvent: _onKey,
                    child: TextField(
                      controller: _text,
                      focusNode: _focus,
                      minLines: 1,
                      maxLines: 8,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      contentInsertionConfiguration: ContentInsertionConfiguration(
                        onContentInserted: _onContentInserted,
                        allowedMimeTypes: const ['image/png', 'image/jpeg', 'image/gif', 'image/webp'],
                      ),
                      style: TextStyle(color: c.text, fontSize: 15),
                      decoration: InputDecoration(
                        hintText: 'Message #${widget.roomName}',
                        hintStyle: TextStyle(color: c.textFaint),
                        filled: false,
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.fromLTRB(editing == null ? 4 : 16, 15, 8, 15),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: EmojiPickerAnchor(
                    onPick: _insert,
                    closeOnPick: false,
                    builder: (context, toggle, open) => IconButton(
                      tooltip: 'Emoji',
                      onPressed: toggle,
                      icon: Icon(Icons.emoji_emotions_outlined, color: open ? c.text : c.textMuted),
                    ),
                  ),
                ),
                if (_touch || _canSend)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6, right: 4),
                    child: IconButton(
                      tooltip: editing != null ? 'Save' : 'Send',
                      onPressed: _send,
                      icon: Icon(editing != null ? Icons.check_rounded : Icons.send_rounded, color: c.accent),
                    ),
                  )
                else
                  const SizedBox(width: 6),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.child, required this.onClose});

  final Widget child;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.only(left: 16),
      decoration: BoxDecoration(
        color: c.elevated,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
      ),
      child: Row(
        children: [
          Expanded(
            child: DefaultTextStyle.merge(style: const TextStyle(fontSize: 13), child: child),
          ),
          IconButton(
            onPressed: onClose,
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close_rounded, size: 18, color: c.textMuted),
          ),
        ],
      ),
    );
  }
}
