import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../clock.dart';
import 'message_tile.dart' show formatStamp;

import '../emoji.dart';
import '../gifs.dart';
import '../incoming.dart' show stagedShares, takeStagedShare;
import '../rust/api/timeline_types.dart';
import '../rust/api/types.dart';
import '../spelling.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/emoji_picker.dart';
import '../widgets/gif_picker.dart';
import 'autocomplete.dart';
import 'emotes.dart';
import 'formatting.dart';
import 'message_body.dart' show editableText;
import 'timeline_controller.dart';
import 'uploads.dart';

/// Message box. Enter sends and Shift+Enter adds a line on desktop; on
/// touch devices Enter adds a line and the send button sends. Up arrow in an
/// empty box edits your last message, Escape cancels a reply or edit.
/// Files come from the "+" button, pasting or dropping them on the room,
/// and wait above the box until the message is sent. Typing `@`, `#` or
/// `:` and two letters suggests people, channels and emoji; `:name:` turns
/// into its emoji as soon as it's closed.
class Composer extends StatefulWidget {
  const Composer({
    super.key,
    required this.controller,
    this.roomId,
    required this.roomName,
    this.roomPrefix = '#',
    this.hint,
    required this.onError,
    this.members = const [],
    this.channels = const [],
    this.canMentionRoom = false,
    this.roles = const [],
    this.canPost = true,
    this.slowMode = 0,
    this.timedOutUntil,
  });

  final TimelineController controller;

  /// For taking what was shared to the room from another app.
  final String? roomId;
  final String roomName;

  /// Before the name in the placeholder: `#` for channels, `@` for DMs.
  final String roomPrefix;

  /// Placeholder text instead of "Message #room".
  final String? hint;
  final ValueChanged<String> onError;

  /// Who `@` suggests.
  final List<Member> members;

  /// What `#` suggests: the server's channels.
  final List<Channel> channels;

  /// Whether `@` also suggests `@room`, which we may notify.
  final bool canMentionRoom;

  /// The roles `@` suggests, which we may mention.
  final List<ServerRole> roles;

  /// We may post here; otherwise the box says why not.
  final bool canPost;

  /// We're timed out of the server until then, and the box says so.
  final DateTime? timedOutUntil;

  /// Seconds we wait between messages, 0 for none (or when we're exempt).
  final int slowMode;

  @override
  State<Composer> createState() => _ComposerState();
}

/// What shortcuts from outside the box do to it.
abstract interface class ComposerHandle {
  /// Focuses the box and types [text] where the cursor is.
  void type(String text);

  /// Opens the file picker to attach files.
  void upload();
}

/// The box last focused, or the newest shown, for typing into from anywhere
/// and Ctrl+Shift+U; null with none.
final activeComposer = ValueNotifier<ComposerHandle?>(null);

class _ComposerState extends State<Composer> implements ComposerHandle {
  final _text = SpellingController();
  final _focus = FocusNode();
  EventEntry? _lastEditing;

  final _popup = OverlayPortalController();
  final _anchor = LayerLink();
  double _width = 0;
  Trigger? _trigger;
  List<Suggestion> _suggestions = const [];
  int _selected = 0;

  /// Where Escape closed the list, so it stays closed for that word.
  int? _dismissedAt;

  /// People and channels picked from the list, linked when sent.
  final List<PickedMention> _mentions = [];

  TimelineController get _c => widget.controller;

  bool get _touch => switch (Theme.of(context).platform) {
    TargetPlatform.android || TargetPlatform.iOS => true,
    _ => false,
  };

  /// On a phone, while there's a message being written, the buttons for
  /// files, GIFs and stickers fold into one, as on Discord, so the message
  /// gets the width; that one brings them back until the message changes.
  bool _toolsShown = false;
  String _textBefore = '';
  bool get _folded => _touch && _c.editing == null && _text.text.isNotEmpty && !_toolsShown;

  @override
  void initState() {
    super.initState();
    _c.addListener(_onControllerChange);
    _text.addListener(_onTextChange);
    _focus.addListener(_updateSuggestions);
    _focus.addListener(_becomeActive);
    activeComposer.value = this;
    stagedShares.addListener(_takeShare);
    _takeShare();
  }

  /// Puts what was shared to this room from another app in the box, to
  /// add to and send.
  void _takeShare() {
    final roomId = widget.roomId;
    if (roomId == null || !stagedShares.value.containsKey(roomId)) return;
    // Not while the list notifies its listeners.
    scheduleMicrotask(() {
      if (!mounted) return;
      final share = takeStagedShare(roomId);
      if (share == null) return;
      if (share.files.isNotEmpty) _c.attach(share.files);
      final text = share.text;
      if (text != null && text.trim().isNotEmpty) {
        _text.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
      }
      _focus.requestFocus();
    });
  }

  @override
  void didUpdateWidget(Composer old) {
    super.didUpdateWidget(old);
    // Same room (the composer is keyed by it), so the draft stays: the
    // timeline under it swaps between live and around an older message.
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onControllerChange);
      widget.controller.addListener(_onControllerChange);
    }
  }

  @override
  void dispose() {
    if (identical(activeComposer.value, this)) activeComposer.value = null;
    _slowTimer?.cancel();
    _c.removeListener(_onControllerChange);
    stagedShares.removeListener(_takeShare);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onTextChange() {
    // The text itself, not just the cursor, changed: fold the tools again.
    if (_text.text != _textBefore) {
      _textBefore = _text.text;
      _toolsShown = false;
    }
    _c.composing(_text.text.trim().isNotEmpty && _c.editing == null);
    if (_expandShortcode()) return;
    _updateSuggestions();
    setState(() {});
  }

  static final _closedShortcode = RegExp(r'(?:^|[\s(]):([\w+-]+):$');

  /// Replaces a just-closed `:name:` with its emoji. True if it did, which
  /// re-runs the listener with the new text.
  bool _expandShortcode() {
    final value = _text.value;
    final cursor = value.selection.baseOffset;
    if (!value.selection.isCollapsed || cursor <= 0) return false;
    final match = _closedShortcode.firstMatch(value.text.substring(0, cursor));
    // The room's custom emoji win over standard ones of the same name.
    final custom = match != null && emoticonsOf(_c.packs).any((i) => i.shortcode == match[1]);
    final emoji = match == null || custom ? null : emojiForShortcode(match[1]!);
    if (emoji == null) return false;
    final start = cursor - match![1]!.length - 2;
    _replace(start, cursor, emoji.inTone(emojiSkinTone.value));
    return true;
  }

  void _updateSuggestions() {
    final value = _text.value;
    final trigger = _focus.hasFocus && value.selection.isCollapsed && _c.editing == null
        ? findTrigger(value.text, value.selection.baseOffset)
        : null;
    if (trigger?.start != _dismissedAt) _dismissedAt = null;
    final suggestions = trigger == null || trigger.start == _dismissedAt
        ? const <Suggestion>[]
        : suggestionsFor(
            trigger,
            members: widget.members,
            channels: widget.channels,
            emoticons: emoticonsOf(_c.packs),
            canMentionRoom: widget.canMentionRoom,
            roles: widget.roles,
          );
    if (trigger != _trigger) _selected = 0;
    _trigger = trigger;
    _suggestions = suggestions;
    _selected = _selected.clamp(0, suggestions.isEmpty ? 0 : suggestions.length - 1);
    suggestions.isEmpty ? _popup.hide() : _popup.show();
    if (mounted) setState(() {});
  }

  void _pickSuggestion(Suggestion s) {
    final trigger = _trigger;
    if (trigger == null) return;
    final String insert;
    switch (s) {
      case UserSuggestion(:final member):
        final mention = PickedMention.user(member);
        _mentions.add(mention);
        insert = mention.text;
      case ChannelSuggestion(:final channel):
        final mention = PickedMention.channel(channel);
        _mentions.add(mention);
        insert = mention.text;
      case RoleSuggestion(:final role):
        final mention = PickedMention.role(role);
        _mentions.add(mention);
        insert = mention.text;
      case RoomMentionSuggestion():
        // Plain text: the core sees it and sets `m.mentions.room`.
        insert = '@room';
      case EmojiSuggestion(:final emoji):
        insert = emoji.inTone(emojiSkinTone.value);
      case CustomEmojiSuggestion(:final image):
        insert = ':${image.shortcode}:';
      case CommandSuggestion(:final name):
        insert = '/$name';
    }
    _replace(trigger.start, _text.selection.baseOffset, '$insert ');
    _focus.requestFocus();
  }

  /// Replaces [start]..[end] of the text and puts the cursor after it.
  void _replace(int start, int end, String with_) {
    final text = _text.text.replaceRange(start, end, with_);
    _text.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: start + with_.length),
    );
  }

  void _onControllerChange() {
    final editing = _c.editing;
    if (editing != _lastEditing) {
      // Entering edit mode loads the message; leaving it clears the box.
      if (editing != null) {
        final (text: text, :mentions) = switch (editing.content) {
          EntryContent_Text(:final body, :final html) => editableText(body: body, html: html),
          _ => (text: '', mentions: const <String, String>{}),
        };
        // An emote stays one, and a message that only starts with "/"
        // isn't taken for a command.
        final body = switch (editing.content) {
          EntryContent_Text(emote: true) => '/me $text',
          _ when text.startsWith('/') => '/$text',
          _ => text,
        };
        // Picked again, so they stay links when the edit is sent.
        _mentions.addAll([for (final m in mentions.entries) PickedMention(m.key, m.value)]);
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

  bool get _canSend =>
      (_text.text.trim().isNotEmpty || _c.editing != null || _c.attachments.isNotEmpty) &&
      (_c.editing != null || _slowWait == 0);

  /// When we last sent a message here, for slow mode.
  DateTime? _sentAt;
  Timer? _slowTimer;

  /// Seconds left before slow mode lets us send again.
  int get _slowWait {
    if (widget.slowMode <= 0) return 0;
    var last = _sentAt;
    for (final e in _c.entries.reversed) {
      if (e is TimelineEntry_Event && e.field0.isOwn) {
        final at = DateTime.fromMillisecondsSinceEpoch(e.field0.timestampMs.toInt());
        if (last == null || at.isAfter(last)) last = at;
        break;
      }
    }
    if (last == null) return 0;
    final left = widget.slowMode - clock().difference(last).inSeconds;
    return left.clamp(0, widget.slowMode);
  }

  /// Ticks once a second while slow mode holds us back.
  void _watchSlowMode() {
    _slowTimer?.cancel();
    if (_slowWait == 0) return;
    _slowTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() {});
      if (_slowWait == 0) t.cancel();
    });
  }

  Future<void> _send() async {
    final text = _text.text;
    if (!_canSend) return;
    final edit = _c.editing != null;
    _text.clear();
    _lastEditing = null;
    try {
      await _c.submit(text, mentions: {for (final m in _mentions) m.text: m.href});
      _mentions.clear();
      if (!edit && widget.slowMode > 0 && mounted) {
        _sentAt = clock();
        _watchSlowMode();
      }
    } on UploadFailed catch (e) {
      if (e.captionLost && _text.text.isEmpty) _text.text = text;
      widget.onError(e.message);
    } catch (e) {
      _text.text = text;
      widget.onError('$e');
    }
  }

  void _becomeActive() {
    if (_focus.hasFocus) activeComposer.value = this;
  }

  @override
  void type(String text) {
    if (!mounted || !widget.canPost || widget.timedOutUntil != null) return;
    _insert(text);
  }

  @override
  void upload() {
    if (!mounted || !widget.canPost || widget.timedOutUntil != null) return;
    _pick();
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
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    if (_suggestions.isNotEmpty) {
      final count = _suggestions.length;
      if (key == LogicalKeyboardKey.arrowDown || key == LogicalKeyboardKey.arrowUp) {
        setState(() => _selected = (_selected + (key == LogicalKeyboardKey.arrowDown ? 1 : -1)) % count);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.tab || (key == LogicalKeyboardKey.enter && !shift)) {
        _pickSuggestion(_suggestions[_selected]);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.escape) {
        _dismissedAt = _trigger?.start;
        _updateSuggestions();
        return KeyEventResult.handled;
      }
    }
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.enter && !shift && !_touch) {
      _send();
      return KeyEventResult.handled;
    }
    final primary = HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed;
    if (key == LogicalKeyboardKey.keyV && primary && !shift && _c.editing == null) {
      _paste();
      return KeyEventResult.handled;
    }
    if (Format.of(event) case final format?) {
      _text.value = toggleFormat(_text.value, format);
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
    _text
      ..spellingColor = c.mention
      ..grammarColor = c.link;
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

    final timedOut = widget.timedOutUntil;
    if (!widget.canPost || timedOut != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          decoration: ShapeDecoration(
            color: c.panel,
            shape: context.shapes.surface(12).copyWith(side: BorderSide(color: c.border)),
          ),
          child: Row(
            children: [
              Icon(timedOut != null ? Icons.timer_outlined : Icons.campaign_rounded, size: 20, color: c.textFaint),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  timedOut != null
                      ? 'You\'re timed out until ${formatStamp(context, BigInt.from(timedOut.millisecondsSinceEpoch))}. '
                            'You can still read.'
                      : 'You can\'t post in ${widget.roomPrefix}${widget.roomName}. Only some roles can.',
                  style: TextStyle(color: c.textFaint, fontSize: 15),
                ),
              ),
            ],
          ),
        ),
      );
    }
    final wait = editing == null ? _slowWait : 0;
    if (banner == null && wait > 0) {
      banner = Container(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        decoration: ShapeDecoration(
          color: c.elevated,
          shape: context.shapes.corners(const BorderRadius.vertical(top: Radius.circular(11))),
        ),
        child: Row(
          children: [
            Icon(Icons.timer_outlined, size: 16, color: c.textMuted),
            const SizedBox(width: 8),
            Text(
              'Slow mode is on: you can send again in ${wait ~/ 60}:${(wait % 60).toString().padLeft(2, '0')}',
              style: TextStyle(color: c.textMuted, fontSize: 13),
            ),
          ],
        ),
      );
      if (_slowTimer?.isActive != true) _watchSlowMode();
    }

    final folded = _folded;
    final box = Padding(
      // The typing indicator below fills the space under the box.
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: ShapeDecoration(
          color: c.panel,
          shape: context.shapes.surface(12).copyWith(side: BorderSide(color: c.border)),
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
                if (folded)
                  Padding(
                    padding: const EdgeInsets.only(left: 6, bottom: 6),
                    child: IconButton(
                      tooltip: 'Files, GIFs and stickers',
                      onPressed: () => setState(() => _toolsShown = true),
                      icon: Icon(Icons.chevron_right_rounded, color: c.textMuted),
                    ),
                  )
                else if (editing == null)
                  Padding(
                    padding: const EdgeInsets.only(left: 6, bottom: 6),
                    child: IconButton(
                      tooltip: 'Upload a file',
                      onPressed: _pick,
                      icon: Icon(Icons.add_circle_rounded, color: c.textMuted),
                    ),
                  ),
                Expanded(
                  // Kept as the buttons around it come and go, as when an
                  // edit starts: a new field would lose the keyboard.
                  key: const ValueKey('field'),
                  child: Focus(
                    onKeyEvent: _onKey,
                    child: TextField(
                      controller: _text,
                      focusNode: _focus,
                      minLines: 1,
                      maxLines: 8,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      // Phones check with the keyboard's checker; desktop
                      // underlines through the controller.
                      spellCheckConfiguration: checksHere || !spellingSettings.value.spelling
                          ? null
                          : const SpellCheckConfiguration(),
                      contextMenuBuilder: (context, state) => AdaptiveTextSelectionToolbar.buttonItems(
                        anchors: state.contextMenuAnchors,
                        buttonItems: [
                          ...spellingMenuItems(_text),
                          ...state.contextMenuButtonItems,
                          ...formatMenuItems(_text),
                        ],
                      ),
                      contentInsertionConfiguration: ContentInsertionConfiguration(
                        onContentInserted: _onContentInserted,
                        allowedMimeTypes: const ['image/png', 'image/jpeg', 'image/gif', 'image/webp'],
                      ),
                      style: TextStyle(color: c.text, fontSize: 15),
                      decoration: InputDecoration(
                        hintText: widget.hint ?? 'Message ${widget.roomPrefix}${widget.roomName}',
                        hintStyle: TextStyle(color: c.textFaint),
                        filled: false,
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.fromLTRB(editing == null ? 4 : 16, 15, 8, 15),
                      ),
                    ),
                  ),
                ),
                if (gifSearch() case final search? when editing == null && !folded)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: GifPickerAnchor(
                      search: search,
                      onPick: (found) => _c.timeline
                          .sendGif(gif: found.gif)
                          .then((_) => _c.onSent?.call())
                          .catchError((Object e) => widget.onError('Couldn\'t send the GIF: $e')),
                      builder: (context, toggle, open) => IconButton(
                        tooltip: 'GIFs and stickers',
                        onPressed: toggle,
                        icon: Icon(Icons.gif_box_outlined, color: open ? c.text : c.textMuted),
                      ),
                    ),
                  ),
                if (stickersOf(_c.packs) case final stickers when stickers.isNotEmpty && !folded)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: StickerPickerAnchor(
                      packs: stickers,
                      onPick: (image) => _c.timeline
                          .sendSticker(image: image)
                          .then((_) => _c.onSent?.call())
                          .catchError((Object e) => widget.onError('Couldn\'t send the sticker: $e')),
                      builder: (context, toggle, open) => IconButton(
                        tooltip: 'Stickers',
                        onPressed: toggle,
                        icon: Icon(Icons.sticky_note_2_outlined, color: open ? c.text : c.textMuted),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: EmojiPickerAnchor(
                    onPick: _insert,
                    packs: _c.packs,
                    onPickImage: (image) => _insert(':${image.shortcode}: '),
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

    return LayoutBuilder(
      builder: (context, constraints) {
        _width = constraints.maxWidth - 32;
        return CompositedTransformTarget(
          link: _anchor,
          child: OverlayPortal(
            controller: _popup,
            overlayChildBuilder: (context) {
              final trigger = _trigger;
              if (trigger == null || _suggestions.isEmpty) return const SizedBox.shrink();
              return Positioned(
                width: _width,
                child: CompositedTransformFollower(
                  link: _anchor,
                  targetAnchor: Alignment.topLeft,
                  followerAnchor: Alignment.bottomLeft,
                  offset: const Offset(16, -8),
                  // Taps on the list count as inside the text field, so it keeps focus.
                  child: TextFieldTapRegion(
                    child: SuggestionList(
                      trigger: trigger,
                      suggestions: _suggestions,
                      selected: _selected,
                      onPick: _pickSuggestion,
                      onHover: (i) => setState(() => _selected = i),
                    ),
                  ),
                ),
              );
            },
            child: box,
          ),
        );
      },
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
      decoration: ShapeDecoration(
        color: c.elevated,
        shape: context.shapes.corners(const BorderRadius.vertical(top: Radius.circular(11))),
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
