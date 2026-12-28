import 'dart:io';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../screen_security.dart';
import '../clock.dart';
import 'message_tile.dart' show formatStamp;

import '../emoji.dart';
import '../favourite_gifs.dart';
import '../gifs.dart';
import '../incoming.dart' show stagedShares, takeStagedShare;
import 'drafts.dart';
import '../rust/api/client.dart' show MiscordClient;
import '../rust/api/timeline_types.dart';
import '../rust/api/types.dart';
import '../spelling.dart';
import '../theme.dart';
import '../voice.dart' show VoiceScope;
import '../widgets/avatar.dart';
import '../widgets/emoji_picker.dart';
import '../widgets/gif_picker.dart';
import '../widgets/automod.dart' show showRulesToAgree;
import '../widgets/notify_menu.dart' show showContextMenu;
import 'autocomplete.dart';
import 'command_form.dart';
import '../rust/api/bot_commands.dart' show BotCommandInfo;
import 'emotes.dart';
import 'formatting.dart';
import 'message_body.dart' show editableText;
import 'checklists.dart' show showCreateChecklist;
import 'lfg.dart' show showCreateLfg;
import 'polls.dart' show showCreatePoll;
import 'share_location.dart';
import 'send_later.dart';
import 'timeline_controller.dart';
import 'typing.dart';
import 'recent_photos.dart';
import 'uploads.dart';
import 'voice_record.dart';
import '../errors.dart';
import '../l10n.dart';
import '../limits.dart';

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
    this.photoLibrary,
    this.slowMode = 0,
    this.timedOutUntil,
    this.lockedDown = false,
    this.lockedDownUntil,
    this.memberOf,
    this.joinGate,
    this.onAgree,
    this.draftKey,
  });

  final TimelineController controller;

  /// Where what's left in the box is kept when it goes, to come back to:
  /// the room's ID, or its thread's; see [composerDrafts].
  final String? draftKey;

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

  /// The phone's photos for the "+" panel; Android's when not given
  /// (tests give one), and none elsewhere, where "+" picks files.
  final PhotoLibrary? photoLibrary;

  /// We're timed out of the server until then, and the box says so.
  final DateTime? timedOutUntil;

  /// The server's locked down during a raid, and we joined too recently to
  /// post until it's lifted: at [lockedDownUntil], or when a moderator
  /// lifts it.
  final bool lockedDown;
  final DateTime? lockedDownUntil;

  /// Seconds we wait between messages, 0 for none (or when we're exempt).
  final int slowMode;

  /// Members by ID, for the names of who's typing.
  final Member? Function(String userId)? memberOf;

  /// The server's join gate, which keeps the box away until its rules are
  /// agreed to (and a newcomer's wait is over).
  final GateStatus? joinGate;

  /// Agrees to the server's rules.
  final Future<void> Function()? onAgree;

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

class _ComposerState extends State<Composer> with WidgetsBindingObserver implements ComposerHandle {
  final _text = SpellingController();
  final _focus = FocusNode();
  EventEntry? _lastEditing;

  final _popup = OverlayPortalController();
  final _anchor = LayerLink();
  double _width = 0;
  Trigger? _trigger;
  List<Suggestion> _suggestions = const [];

  /// The room's bots' commands, for `/`: asked for as `/` comes up.
  List<CommandSuggestion> _botCommands = const [];

  /// A bot's command picked from `/`, its arguments being written in a box
  /// each above the text, with what's in them and what's wrong.
  BotCommandInfo? _command;
  Map<String, String> _commandValues = const {};
  Map<String, String>? _commandErrors;
  bool _askingBots = false;

  /// The full-screen writer's field, while it's open: suggestions follow
  /// it too, told of changes by [_suggestionsShown].
  FocusNode? _fullFocus;
  final _suggestionsShown = ValueNotifier(0);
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

  @override
  void initState() {
    super.initState();
    // Before anything listens to the box.
    _restoreDraft();
    _c.addListener(_onControllerChange);
    _text.addListener(_onTextChange);
    _focus.addListener(_updateSuggestions);
    _focus.addListener(_becomeActive);
    _focus.addListener(_keyboardMayHaveGone);
    activeComposer.value = this;
    WidgetsBinding.instance.addObserver(this);
    stagedShares.addListener(_takeShare);
    _takeShare();
  }

  /// What was in the box before an edit took it over, for after.
  ComposerDraft? _beforeEdit;

  ComposerDraft _draftNow() => ComposerDraft(
    text: _text.value,
    mentions: List.of(_mentions),
    files: List.of(_c.attachments),
    replyingTo: _c.replyingTo,
  );

  /// Puts back what was left here last time, on this device or, if it's
  /// newer, on another of ours.
  void _restoreDraft() {
    final key = widget.draftKey;
    if (key == null) return;
    final here = composerDrafts[key];
    if (here != null) _putBack(here);
    final shown = _text.text;
    composerDrafts.newer(key, here).then((draft) {
      // Typed in meanwhile: that's newer still.
      if (draft == null || !mounted || _text.text != shown) return;
      _putBack(draft);
    });
  }

  void _putBack(ComposerDraft draft) {
    _text.value = draft.text;
    _mentions
      ..clear()
      ..addAll(draft.mentions);
    if (draft.files.isEmpty && draft.replyingTo == null) return;
    // The timeline's listeners hear of these, so not while it's built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (draft.files.isNotEmpty && _c.attachments.isEmpty) _c.attach(draft.files);
      if (draft.replyingTo case final reply? when _c.replyingTo == null && _c.editing == null) _c.replyTo(reply);
    });
  }

  /// Keeps what's in the box, unless it's a message being edited: then
  /// what was there before.
  void _keepDraft() {
    final key = widget.draftKey;
    if (key == null) return;
    if (_c.editing != null) {
      if (_beforeEdit case final before?) composerDrafts.keep(key, before);
      return;
    }
    composerDrafts.keep(key, _draftNow());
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
    _voice?.cancel();
    _slowTimer?.cancel();
    _gateTimer?.cancel();
    _handoffTimer?.cancel();
    _measureTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _panelFocus.dispose();
    _suggestionsShown.dispose();
    _keepDraft();
    _c.removeListener(_onControllerChange);
    stagedShares.removeListener(_takeShare);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onTextChange() {
    _c.composing(_text.text.trim().isNotEmpty && _c.editing == null);
    _over = _overLimit(_text.text);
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
    final focused = _focus.hasFocus || (_fullFocus?.hasFocus ?? false);
    final trigger = focused && value.selection.isCollapsed && _c.editing == null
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
            botCommands: _botCommands,
          );
    if (trigger?.kind == TriggerKind.command && trigger != _trigger) _askBots();
    if (trigger != _trigger) _selected = 0;
    _trigger = trigger;
    _suggestions = suggestions;
    _selected = _selected.clamp(0, suggestions.isEmpty ? 0 : suggestions.length - 1);
    suggestions.isEmpty || _fullFocus != null ? _popup.hide() : _popup.show();
    _suggestionsShown.value++;
    if (mounted) setState(() {});
  }

  Future<void> _askBots() async {
    final later = _c.later;
    if (later == null || _askingBots) return;
    _askingBots = true;
    try {
      final found = await later.client.botCommands(roomId: later.roomId);
      if (!mounted) return;
      final names = {for (final m in widget.members) m.userId: m.name};
      final commands = botSuggestions(found, nameOf: (id) => names[id] ?? id);
      if (commands.length == _botCommands.length &&
          [for (var i = 0; i < commands.length; i++) commands[i].name == _botCommands[i].name].every((same) => same)) {
        return;
      }
      _botCommands = commands;
      _updateSuggestions();
    } catch (e) {
      debugPrint('bot commands: $e');
    } finally {
      _askingBots = false;
    }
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
      case CommandSuggestion(:final bot?) when bot.arguments.isNotEmpty:
        // Its arguments in boxes of their own, rather than typed after it.
        _replace(trigger.start, _text.selection.baseOffset, '');
        setState(() {
          _command = bot;
          _commandValues = const {};
          _commandErrors = null;
        });
        return;
      case CommandSuggestion(:final name):
        insert = '/$name';
    }
    _replace(trigger.start, _text.selection.baseOffset, '$insert ');
    (_fullFocus ?? _focus).requestFocus();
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
      // Entering edit mode loads the message; leaving it puts back what
      // was there before.
      if (editing != null) {
        if (_lastEditing == null) _beforeEdit = _draftNow();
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
        _mentions.clear();
        if (_beforeEdit case final before?) {
          _text.value = before.text;
          _mentions.addAll(before.mentions);
        }
        _beforeEdit = null;
      }
      _lastEditing = editing;
    }
    if (editing != null || _c.replyingTo != null) {
      _panel != null ? _keyboardTakesOver() : _focus.requestFocus();
    }
    setState(() {});
  }

  bool get _canSend =>
      (_text.text.trim().isNotEmpty || _c.editing != null || _c.attachments.isNotEmpty || _command != null) &&
      (_c.editing != null || _slowWait == 0) &&
      _over == 0;

  /// Bytes the text is over the server's limit on a message, as sent here.
  int _over = 0;

  /// Text shorter than this fits whatever it is: four bytes a character,
  /// twice over when formatted, a third more encrypted.
  static const _surelyFits = 4000;

  int _overLimit(String text) {
    if (text.length < _surelyFits) return 0;
    try {
      return _c.timeline.messageOver(text: text).toInt();
    } catch (_) {
      return 0;
    }
  }

  /// A voice message being recorded, in the box's place.
  VoiceRecording? _voice;

  /// It goes on without the mic held: cancel and send show.
  bool _voiceLocked = false;

  /// How far a held mic has slid towards cancelling, 0 to 1.
  double _voiceSlide = 0;

  /// The mic shows in Send's place while there's nothing to send.
  bool get _canRecord =>
      _c.editing == null &&
      _c.attachments.isEmpty &&
      _text.text.trim().isEmpty &&
      !_c.focused &&
      _slowWait == 0 &&
      VoiceRecorders.canRecord();

  Future<void> _startVoice({required bool locked}) async {
    if (_voice != null) return;
    final voice = VoiceScope.read(context);
    if (voice != null && !await voice.askMicrophone()) {
      widget.onError(words.needsMicForVoice);
      return;
    }
    if (!mounted) return;
    try {
      final recording = VoiceRecorders.start(voice?.prefs.inputDevice);
      unawaited(HapticFeedback.mediumImpact());
      setState(() {
        _voice = recording;
        _voiceLocked = locked;
        _voiceSlide = 0;
      });
    } catch (e) {
      widget.onError('Couldn\'t record: ${errorText(e)}');
    }
  }

  void _cancelVoice() {
    _voice?.cancel();
    setState(() => _voice = null);
  }

  Future<void> _sendVoice() async {
    final recording = _voice;
    if (recording == null) return;
    setState(() => _voice = null);
    try {
      await _c.sendVoice(await recording.finish());
    } catch (e) {
      widget.onError('Couldn\'t send the voice message: ${errorText(e)}');
    }
  }

  /// A held mic slid left far enough cancels; up, it locks.
  void _slideVoice(Offset moved) {
    if (_voice == null || _voiceLocked) return;
    if (moved.dx < -120) {
      _cancelVoice();
    } else if (moved.dy < -70) {
      setState(() => _voiceLocked = true);
    } else {
      setState(() => _voiceSlide = (-moved.dx / 120).clamp(0.0, 1.0));
    }
  }

  /// Send, or the mic while there's nothing to send: tap to record, or
  /// hold to record and let go to send.
  Widget _phoneSendButton(EventEntry? editing) {
    final c = context.colors;
    final recording = _voice;
    if (recording != null || (!_canSend && _canRecord)) {
      return GestureDetector(
        onLongPressStart: (_) => _startVoice(locked: false),
        onLongPressMoveUpdate: (d) => _slideVoice(d.offsetFromOrigin),
        onLongPressEnd: (_) {
          if (_voice != null && !_voiceLocked) _sendVoice();
        },
        child: recording != null && !_voiceLocked
            ? Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: c.mention, shape: BoxShape.circle),
                child: const Icon(Icons.mic_rounded, color: Colors.white),
              )
            : _RoundButton(
                tooltip: recording != null ? context.l.sendVoiceMessage : context.l.recordAVoiceMessage,
                icon: recording != null ? Icons.send_rounded : Icons.mic_rounded,
                filled: recording != null,
                onPressed: recording != null ? _sendVoice : () => _startVoice(locked: true),
                held: true,
              ),
      );
    }
    return GestureDetector(
      onLongPressStart: (d) => _sendMenu(d.globalPosition),
      onSecondaryTapUp: (d) => _sendMenu(d.globalPosition),
      child: _RoundButton(
        tooltip: editing != null ? context.l.save : context.l.send,
        icon: editing != null ? Icons.check_rounded : Icons.send_rounded,
        filled: _canSend,
        onPressed: _send,
        held: true,
      ),
    );
  }

  /// When we last sent a message here, for slow mode.
  DateTime? _sentAt;
  Timer? _slowTimer;

  /// Seconds left of a newcomer's wait under the join gate, if any; the
  /// box comes back when it's over.
  int? _gateWait(GateStatus gate) {
    final until = gate.waitUntil;
    if (until == null) return null;
    final left = DateTime.fromMillisecondsSinceEpoch(until.toInt()).difference(clock()).inSeconds;
    if (left <= 0) return null;
    _gateTimer ??= Timer(Duration(seconds: left + 1), () {
      _gateTimer = null;
      if (mounted) setState(() {});
    });
    return left;
  }

  Timer? _gateTimer;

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

  void _closeCommand() {
    setState(() => _command = null);
    (_fullFocus ?? _focus).requestFocus();
  }

  Future<void> _sendCommand(BotCommandInfo command, {bool silent = false}) async {
    final errors = commandArgumentErrors(context.l, command.arguments, _commandValues);
    if (errors.isNotEmpty) return setState(() => _commandErrors = errors);
    final written = _commandValues;
    setState(() => _command = null);
    try {
      await _c.submitBotCommand(command, written, silent: silent);
    } catch (e) {
      if (mounted) {
        setState(() {
          _command = command;
          _commandErrors = null;
        });
      }
      widget.onError(errorText(e));
    }
  }

  Future<void> _send({bool silent = false}) async {
    if (_command case final command? when _c.editing == null) return _sendCommand(command, silent: silent);
    final text = _text.text;
    if (!_canSend) return;
    final edit = _c.editing != null;
    _text.clear();
    _lastEditing = null;
    try {
      await _c.submit(text, mentions: {for (final m in _mentions) m.text: m.href}, silent: silent);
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
      widget.onError(errorText(e));
    }
  }

  /// Long-pressing or right-clicking Send offers more ways to send: later,
  /// and silently.
  bool get _canSendLater =>
      _c.later != null && !_c.focused && _c.editing == null && _c.attachments.isEmpty && _text.text.trim().isNotEmpty;

  void _sendMenu(Offset position) {
    if (!_canSendLater) return;
    showContextMenu(context, position, [
      MenuItemButton(
        onPressed: () => _send(silent: true),
        leadingIcon: Icon(Icons.notifications_off_outlined, size: 18, color: context.colors.textMuted),
        style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
        child: Text(context.l.sendSilently),
      ),
      MenuItemButton(
        onPressed: _sendLater,
        leadingIcon: Icon(Icons.schedule_send_rounded, size: 18, color: context.colors.textMuted),
        style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
        child: Text(context.l.sendLater),
      ),
    ]);
  }

  Future<void> _sendLater() async {
    final at = await pickSendTime(context);
    if (at == null || !mounted || !_canSendLater) return;
    final text = _text.text;
    final mentions = {for (final m in _mentions) m.text: m.href};
    _text.clear();
    try {
      final message = await _c.submitLater(text, at, mentions: mentions);
      _mentions.clear();
      if (!message.onServer && mounted) {
        widget.onError(context.l.yourHomeserverCantSendItLater(formatSendAt(context, at)));
      }
    } catch (e) {
      if (_text.text.isEmpty) _text.text = text;
      widget.onError('Couldn\'t schedule it: ${errorText(e)}');
    }
  }

  void _becomeActive() {
    if (_focus.hasFocus) activeComposer.value = this;
  }

  @override
  void type(String text) {
    if (!mounted || !widget.canPost || widget.timedOutUntil != null || widget.lockedDown) return;
    _insert(text);
  }

  @override
  void upload() {
    if (!mounted || !widget.canPost || widget.timedOutUntil != null || widget.lockedDown) return;
    _pick();
  }

  /// The + button: files, or a poll where one can be made.
  PhotoLibrary? get _photos => widget.photoLibrary ?? PhotoLibrary.here;

  void _plus(BuildContext button) {
    // On a phone, the camera and recent photos where the keyboard goes.
    if (_touch && _photos != null) {
      _panel == _Tab.photos ? _keyboardTakesOver() : _openPanel(_Tab.photos);
      return;
    }
    final later = _c.later;
    if (later == null || _c.focused) {
      _pick();
      return;
    }
    final box = button.findRenderObject() as RenderBox?;
    final at = box == null ? Offset.zero : box.localToGlobal(Offset(0, -136));
    showContextMenu(context, at, [
      MenuItemButton(
        onPressed: _pick,
        leadingIcon: Icon(Icons.upload_file_rounded, size: 18, color: context.colors.textMuted),
        style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
        child: Text(context.l.uploadAFile),
      ),
      MenuItemButton(
        onPressed: () => showCreatePoll(context, client: later.client, roomId: later.roomId, thread: later.thread),
        leadingIcon: Icon(Icons.poll_outlined, size: 18, color: context.colors.textMuted),
        style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
        child: Text(context.l.createAPoll),
      ),
      MenuItemButton(
        onPressed: () => showCreateChecklist(context, client: later.client, roomId: later.roomId, thread: later.thread),
        leadingIcon: Icon(Icons.checklist_rounded, size: 18, color: context.colors.textMuted),
        style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
        child: Text(context.l.createAChecklist),
      ),
      MenuItemButton(
        onPressed: () => showCreateLfg(context, client: later.client, roomId: later.roomId, thread: later.thread),
        leadingIcon: Icon(Icons.sports_esports_outlined, size: 18, color: context.colors.textMuted),
        style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
        child: Text(context.l.lookingForGroup),
      ),
      if (canShareLocation)
        MenuItemButton(
          onPressed: () => _shareLocation(later),
          leadingIcon: Icon(Icons.location_on_outlined, size: 18, color: context.colors.textMuted),
          style: MenuItemButton.styleFrom(minimumSize: const Size(200, 36)),
          child: Text(context.l.plusLocation),
        ),
    ]);
  }

  Future<void> _pick() async {
    try {
      final files = await pickUploads();
      if (files.isNotEmpty) _c.attach(files);
    } catch (e) {
      widget.onError('Couldn\'t open the file picker: ${errorText(e)}');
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
    // Not from the panel, which stands in for the keyboard.
    if (_panel == null) _focus.requestFocus();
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

  // Lines are a fixed 20 high (emoji included), so the buttons, which
  // sit level with the last line, line up with its text.
  static const _fontSize = 15.0;
  static const _lineHeight = 20.0;
  static const _strut = StrutStyle(fontSize: _fontSize, height: _lineHeight / _fontSize, forceStrutHeight: true);
  static const _maxLines = 8;

  TextStyle _style(MiscordColors c) => TextStyle(color: c.text, fontSize: _fontSize, height: _lineHeight / _fontSize);

  Widget _field(
    MiscordColors c,
    EventEntry? editing,
    EdgeInsets padding, {
    FocusNode? focus,
    bool expands = false,
    VoidCallback? onTap,
  }) => Focus(
    onKeyEvent: focus == null ? _onKey : null,
    // The app's compact density would take 4 off the padding top and
    // bottom, leaving the box shorter than the buttons beside it.
    child: Theme(
      data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
      child: TextField(
        controller: _text,
        focusNode: focus ?? _focus,
        autofocus: focus != null,
        minLines: expands ? null : 1,
        maxLines: expands ? null : _maxLines,
        expands: expands,
        textAlignVertical: TextAlignVertical.top,
        onTap: onTap,
        keyboardType: TextInputType.multiline,
        textCapitalization: TextCapitalization.sentences,
        // An incognito keyboard, if chosen: no learning from what's typed.
        enableIMEPersonalizedLearning: !incognitoKeyboard.value,
        enableSuggestions: !incognitoKeyboard.value,
        // Phones check with the keyboard's checker; desktop
        // underlines through the controller.
        spellCheckConfiguration: checksHere || !spellingSettings.value.spelling
            ? null
            : const SpellCheckConfiguration(),
        contextMenuBuilder: (context, state) => AdaptiveTextSelectionToolbar.buttonItems(
          anchors: state.contextMenuAnchors,
          buttonItems: [...spellingMenuItems(_text), ...state.contextMenuButtonItems, ...formatMenuItems(_text)],
        ),
        contentInsertionConfiguration: ContentInsertionConfiguration(
          onContentInserted: _onContentInserted,
          allowedMimeTypes: const ['image/*'],
        ),
        style: _style(c),
        strutStyle: _strut,
        decoration: InputDecoration(
          hintText: widget.hint ?? context.l.message4(widget.roomPrefix, widget.roomName),
          hintStyle: TextStyle(color: c.textFaint, fontSize: _fontSize, height: _lineHeight / _fontSize),
          hintMaxLines: 1,
          filled: false,
          border: InputBorder.none,
          isCollapsed: true,
          contentPadding: padding,
        ),
      ),
    ),
  );

  // ---- Phones: the panel where the keyboard goes ----

  /// What's open where the keyboard goes, or null for nothing (or the
  /// keyboard itself).
  _Tab? _panel;

  /// The tab the panel opens on: the one last used.
  static _Tab _lastTab = _Tab.emoji;

  /// The keyboard is coming up in the panel's place, which stays until it's
  /// all the way up, so the box doesn't drop and rise again.
  bool _handoff = false;
  Timer? _handoffTimer;
  Timer? _measureTimer;

  /// The keyboard's height when last fully up, which the panel takes.
  static double _keyboardHeight = 0;

  /// Has focus while the panel's own search does.
  final _panelFocus = FocusNode(canRequestFocus: false, skipTraversal: true);

  /// The keyboard's height now, above the system's navigation bar (which
  /// the screen leaves room for anyway).
  double get _keyboardNow {
    final view = View.of(context);
    return math.max(0, (view.viewInsets.bottom - view.viewPadding.bottom) / view.devicePixelRatio);
  }

  double get _panelHeight {
    final screen = MediaQuery.sizeOf(context).height;
    final remembered = _keyboardHeight > 120 ? _keyboardHeight : screen * 0.38;
    return remembered.clamp(200.0, math.max(200.0, screen * 0.5));
  }

  static const _androidWindow = MethodChannel('miscord/desktop');

  /// Android can miss telling Flutter the keyboard's gone, when it goes
  /// while Miscord isn't listening (paused, a screen changing), and the
  /// room it took stays empty under the box. Asked again once the box lets
  /// go of the keyboard, or Miscord comes back to the front.
  void _keyboardMayHaveGone() {
    if (_focus.hasFocus || !Platform.isAndroid) return;
    _refreshInsets();
  }

  void _refreshInsets() {
    // The phone itself, not the look of one (as tests have).
    if (!Platform.isAndroid) return;
    // After the keyboard's own animation.
    Future<void>.delayed(const Duration(milliseconds: 400), () async {
      try {
        await _androidWindow.invokeMethod<bool>('refreshInsets');
      } on MissingPluginException {
        // Not on a phone, as in tests.
      } catch (e) {
        debugPrint('keyboard insets: $e');
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshInsets();
    // The app may not come back: what's in the box is kept on the device.
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) _keepDraft();
  }

  @override
  void didChangeMetrics() {
    if (!mounted || !_touch) return;
    final now = _keyboardNow;
    _measureTimer?.cancel();
    if (now > 120 && !_panelFocus.hasFocus) {
      // Once it settles: on the way up and down it passes every height.
      _measureTimer = Timer(const Duration(milliseconds: 300), () {
        if (mounted && _keyboardNow > 120) _keyboardHeight = _keyboardNow;
      });
    }
    if (_handoff && now >= _panelHeight - 1) {
      _finishHandoff();
    } else if (_panel != null) {
      setState(() {});
    }
  }

  void _openPanel(_Tab tab) {
    _handoffTimer?.cancel();
    setState(() {
      _panel = tab;
      // The emoji button opens what it last showed, never the photos.
      if (tab != _Tab.photos) _lastTab = tab;
      _handoff = false;
    });
    // The box keeps focus, and its cursor, for emoji to go in at.
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
  }

  /// Back to the keyboard from the panel.
  void _keyboardTakesOver() {
    if (_panel == null) return;
    setState(() => _handoff = true);
    if (_focus.hasFocus) {
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    } else {
      _focus.requestFocus();
    }
    _handoffTimer?.cancel();
    // A keyboard shorter than the panel never reaches its height.
    _handoffTimer = Timer(const Duration(milliseconds: 600), _finishHandoff);
  }

  void _finishHandoff() {
    _handoffTimer?.cancel();
    if (mounted && _panel != null) {
      setState(() {
        _panel = null;
        _handoff = false;
      });
    }
  }

  /// Closes the panel, and the box with it: Back, or a tap elsewhere.
  void _closePanel() {
    _handoffTimer?.cancel();
    if (_panel == null) return;
    setState(() {
      _panel = null;
      _handoff = false;
    });
    _focus.unfocus();
  }

  static const _tabBarHeight = 44.0;

  void _shareLocation(({MiscordClient client, String roomId, String? thread}) later) => unawaited(
    showShareLocation(
      context,
      client: later.client,
      roomId: later.roomId,
      roomName: '${widget.roomPrefix}${widget.roomName}',
    ),
  );

  Widget _photosPanel() {
    final later = _c.later;
    // A poll and the like open their own screen: the panel goes first.
    void then(VoidCallback open) {
      _closePanel();
      open();
    }

    return RecentPhotos(
      library: _photos!,
      onAttach: (upload) => _c.attach([upload]),
      onError: widget.onError,
      actions: [
        PanelAction(icon: Icons.upload_file_rounded, label: context.l.plusFiles, onPressed: () => then(_pick)),
        if (later != null && !_c.focused) ...[
          PanelAction(
            icon: Icons.poll_outlined,
            label: context.l.plusPoll,
            onPressed: () =>
                then(() => showCreatePoll(context, client: later.client, roomId: later.roomId, thread: later.thread)),
          ),
          PanelAction(
            icon: Icons.checklist_rounded,
            label: context.l.plusChecklist,
            onPressed: () => then(
              () => showCreateChecklist(context, client: later.client, roomId: later.roomId, thread: later.thread),
            ),
          ),
          PanelAction(
            icon: Icons.sports_esports_outlined,
            label: context.l.lookingForGroup,
            onPressed: () =>
                then(() => showCreateLfg(context, client: later.client, roomId: later.roomId, thread: later.thread)),
          ),
          if (canShareLocation)
            PanelAction(
              icon: Icons.location_on_outlined,
              label: context.l.plusLocation,
              onPressed: () => then(() => _shareLocation(later)),
            ),
        ],
      ],
    );
  }

  Widget _panelArea(MiscordColors c) {
    final tab = _panel;
    if (tab == null) return const SizedBox.shrink();
    final full = _panelHeight;
    final screen = MediaQuery.sizeOf(context).height;
    // While its search has the keyboard, the panel sits on top of it;
    // otherwise it gives way to the keyboard as it comes and goes.
    final shown = _panelFocus.hasFocus
        ? math.min(full, math.max(0.0, screen - _keyboardNow - 240))
        : math.max(0.0, full - _keyboardNow);
    return SizedBox(
      height: shown,
      child: ClipRect(
        child: OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: _panelFocus.hasFocus ? shown : full,
          maxHeight: _panelFocus.hasFocus ? shown : full,
          child: Focus(
            focusNode: _panelFocus,
            onFocusChange: (_) => setState(() {}),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: c.panel,
                border: Border(top: BorderSide(color: c.border)),
              ),
              child: _panelContent(c, tab),
            ),
          ),
        ),
      ),
    );
  }

  Widget _panelContent(MiscordColors c, _Tab tab) {
    if (tab == _Tab.photos) return _photosPanel();
    final gifs = gifSearch();
    final stickers = stickersOf(_c.packs);
    final tabs = [
      (_Tab.emoji, 'Emoji'),
      if (gifs != null) (_Tab.gifs, 'GIFs'),
      if (stickers.isNotEmpty) (_Tab.stickers, 'Stickers'),
    ];
    final current = tabs.any((t) => t.$1 == tab) ? tab : _Tab.emoji;
    return LayoutBuilder(
      builder: (context, box) {
        final bar = tabs.length > 1 ? _tabBarHeight : 0.0;
        final size = Size(box.maxWidth, math.max(0, box.maxHeight - bar));
        return Column(
          children: [
            if (tabs.length > 1)
              SizedBox(
                height: _tabBarHeight,
                child: Row(
                  children: [
                    const SizedBox(width: 8),
                    for (final (t, label) in tabs)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: TextButton(
                          key: ValueKey('panel:${t.name}'),
                          onPressed: () => setState(() => _panel = _lastTab = t),
                          style: TextButton.styleFrom(
                            backgroundColor: t == current ? c.text.withValues(alpha: 0.1) : null,
                            foregroundColor: t == current ? c.text : c.textMuted,
                            visualDensity: VisualDensity.compact,
                            minimumSize: const Size(56, 34),
                            shape: context.shapes.control(6),
                          ),
                          child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      ),
                  ],
                ),
              ),
            SizedBox.fromSize(
              size: size,
              child: switch (current) {
                _Tab.emoji || _Tab.photos => EmojiGrid(
                  width: size.width,
                  height: size.height,
                  onPick: _insert,
                  packs: _c.packs,
                  onPickImage: (image) => _insert(':${image.shortcode}: '),
                ),
                _Tab.gifs => GifPicker(
                  search: gifs!,
                  favourites: FavouriteGifsScope.read(context),
                  size: size,
                  autofocus: false,
                  onPick: (found) {
                    _closePanel();
                    _c.timeline
                        .sendGif(gif: found.gif)
                        .then((_) => _c.onSent?.call())
                        .catchError((Object e) => widget.onError('Couldn\'t send the GIF: ${errorText(e)}'));
                  },
                ),
                _Tab.stickers => StickerGrid(
                  packs: stickers,
                  size: size,
                  onPick: (image) {
                    _closePanel();
                    _c.timeline
                        .sendSticker(image: image)
                        .then((_) => _c.onSent?.call())
                        .catchError((Object e) => widget.onError('Couldn\'t send the sticker: ${errorText(e)}'));
                  },
                ),
              },
            ),
          ],
        );
      },
    );
  }

  // ---- Phones: writing full screen ----

  Future<void> _openFull() async {
    if (_panel != null) {
      _handoffTimer?.cancel();
      setState(() {
        _panel = null;
        _handoff = false;
      });
    }
    final c = context.colors;
    final editing = _c.editing;
    final fullFocus = FocusNode();
    _fullFocus = fullFocus;
    fullFocus.addListener(_updateSuggestions);
    final send = await Navigator.of(context).push<bool>(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 180),
        pageBuilder: (context, _, _) => _FullEditor(
          title: editing != null
              ? context.l.editingMessage
              : widget.hint ?? context.l.message4(widget.roomPrefix, widget.roomName),
          text: _text,
          canSend: () => _canSend,
          sendLabel: editing != null ? context.l.save : context.l.send,
          field: _field(c, editing, const EdgeInsets.fromLTRB(16, 12, 16, 16), focus: fullFocus, expands: true),
          suggestions: ValueListenableBuilder(
            valueListenable: _suggestionsShown,
            builder: (context, _, _) {
              final trigger = _trigger;
              if (trigger == null || _suggestions.isEmpty) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                // Taps on the list count as inside the text field, so it keeps focus.
                child: TextFieldTapRegion(
                  child: SuggestionList(
                    trigger: trigger,
                    suggestions: _suggestions,
                    selected: _selected,
                    onPick: _pickSuggestion,
                    onHover: (i) {
                      _selected = i;
                      _suggestionsShown.value++;
                    },
                  ),
                ),
              );
            },
          ),
        ),
        transitionsBuilder: (context, animation, _, child) => SlideTransition(
          position: Tween(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
    );
    _fullFocus = null;
    fullFocus.dispose();
    if (!mounted) return;
    _updateSuggestions();
    if (send == true) {
      await _send();
    } else {
      _focus.requestFocus();
    }
  }

  // ---- The box ----

  /// Space the in-box buttons take on the right of the last line.
  static const _buttonZone = 46.0;

  /// The last line's width would run under the buttons in the box: a long
  /// message's text takes the box's whole width, and only its last line
  /// keeps clear of them, by moving them a line down when it's long.
  ({int lines, bool crowded}) _measure(double width) {
    final text = _text.text;
    if (text.isEmpty) return (lines: 1, crowded: false);
    final painter = TextPainter(
      // As the field draws it: the theme's text style under ours.
      text: TextSpan(text: text, style: Theme.of(context).textTheme.bodyLarge?.merge(_style(context.colors))),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      strutStyle: _strut,
    )..layout(maxWidth: math.max(0, width));
    final lines = painter.computeLineMetrics();
    painter.dispose();
    final last = lines.isEmpty ? 0.0 : lines.last.width;
    return (lines: lines.length, crowded: lines.length > _maxLines || last > width - _buttonZone);
  }

  Widget _phoneBox(MiscordColors c, Widget? banner, EventEntry? editing) {
    final open = _panel != null && !_handoff;
    final send = Padding(
      // Kept through recording, so a held mic's press carries on.
      key: const ValueKey('send'),
      padding: const EdgeInsets.only(left: 8),
      child: _phoneSendButton(editing),
    );
    if (_voice case final recording?) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Container(
                decoration: ShapeDecoration(
                  color: c.panel,
                  shape: context.shapes.surface(22).copyWith(side: BorderSide(color: c.border)),
                ),
                child: VoiceRecordBar(
                  recording: recording,
                  locked: _voiceLocked,
                  slide: _voiceSlide,
                  onCancel: _cancelVoice,
                  onSend: _sendVoice,
                  // On a phone, Send sits beside it.
                  showSend: false,
                ),
              ),
            ),
            send,
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (editing == null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Builder(
                builder: (button) => _RoundButton(
                  tooltip: _c.later == null ? context.l.uploadAFile : context.l.uploadAFileOrMakeA,
                  icon: Icons.add_rounded,
                  onPressed: () => _plus(button),
                ),
              ),
            ),
          Expanded(
            // Kept as the button before it comes and goes, as when an
            // edit starts: a new field would lose the keyboard.
            key: const ValueKey('field'),
            child: Container(
              decoration: ShapeDecoration(
                color: c.panel,
                shape: context.shapes.surface(22).copyWith(side: BorderSide(color: c.border)),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ?banner,
                  if (_c.attachments.isNotEmpty && editing == null)
                    AttachmentTray(files: _c.attachments, onRemove: _c.detach, onReplace: _c.replaceAttachment),
                  LayoutBuilder(
                    builder: (context, box) {
                      // 14 each side, and the cursor's 2.
                      final (:lines, :crowded) = _measure(box.maxWidth - 30);
                      final empty = _text.text.isEmpty;
                      final padding = EdgeInsets.fromLTRB(
                        14,
                        12,
                        empty ? 14 + _buttonZone : 14,
                        crowded ? 12 + 22 : 12,
                      );
                      return GestureDetector(
                        // Swiping the box up writes full screen, as on Slack.
                        onVerticalDragEnd: (d) {
                          if ((d.primaryVelocity ?? 0) < -300) _openFull();
                        },
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            _field(c, editing, padding, onTap: _panel != null ? _keyboardTakesOver : null),
                            if (lines >= 3)
                              Positioned(
                                top: 0,
                                left: 0,
                                right: 0,
                                child: Center(
                                  child: Semantics(
                                    button: true,
                                    label: context.l.writeFullScreen,
                                    child: GestureDetector(
                                      key: const ValueKey('full screen'),
                                      behavior: HitTestBehavior.opaque,
                                      onTap: _openFull,
                                      child: SizedBox(
                                        width: 56,
                                        height: 12,
                                        child: Center(
                                          child: Container(
                                            width: 28,
                                            height: 3,
                                            decoration: BoxDecoration(
                                              color: c.textFaint.withValues(alpha: 0.6),
                                              borderRadius: BorderRadius.circular(2),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            // Its touch target reaches 4 past the 40 drawn.
                            Positioned(
                              right: -2,
                              bottom: -2,
                              child: IconButton(
                                tooltip: open ? context.l.keyboard : context.l.emoji,
                                constraints: const BoxConstraints.tightFor(width: 40, height: 40),
                                padding: EdgeInsets.zero,
                                onPressed: open ? _keyboardTakesOver : () => _openPanel(_lastTab),
                                icon: Icon(
                                  open ? Icons.keyboard_rounded : Icons.emoji_emotions_outlined,
                                  color: open ? c.text : c.textMuted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          send,
        ],
      ),
    );
  }

  Widget _desktopBox(MiscordColors c, Widget? banner, EventEntry? editing) {
    // Buttons sit in a slot as high as one line of the box, level with its
    // last line.
    Widget slot(Widget button) => SizedBox(height: 48, child: Center(child: button));
    if (_voice case final recording?) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Container(
          decoration: ShapeDecoration(
            color: c.panel,
            shape: context.shapes.surface(12).copyWith(side: BorderSide(color: c.border)),
          ),
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): _cancelVoice,
              const SingleActivator(LogicalKeyboardKey.enter): _sendVoice,
            },
            child: Focus(
              autofocus: true,
              child: VoiceRecordBar(recording: recording, locked: true, onCancel: _cancelVoice, onSend: _sendVoice),
            ),
          ),
        ),
      );
    }
    return Padding(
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
              AttachmentTray(files: _c.attachments, onRemove: _c.detach, onReplace: _c.replaceAttachment),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (editing == null)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: slot(
                      Builder(
                        builder: (button) => IconButton(
                          tooltip: _c.later == null ? context.l.uploadAFile : context.l.uploadAFileOrMakeA,
                          onPressed: () => _plus(button),
                          icon: Icon(Icons.add_circle_rounded, color: c.textMuted),
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  // Kept as the buttons around it come and go, as when an
                  // edit starts: a new field would lose the keyboard.
                  key: const ValueKey('field'),
                  child: _field(c, editing, EdgeInsets.fromLTRB(editing == null ? 4 : 16, 14, 8, 14)),
                ),
                if (gifSearch() case final search? when editing == null)
                  slot(
                    GifPickerAnchor(
                      search: search,
                      favourites: FavouriteGifsScope.read(context),
                      onPick: (found) => _c.timeline
                          .sendGif(gif: found.gif)
                          .then((_) => _c.onSent?.call())
                          .catchError((Object e) => widget.onError('Couldn\'t send the GIF: ${errorText(e)}')),
                      builder: (context, toggle, open) => IconButton(
                        tooltip: context.l.gifsAndStickers,
                        onPressed: toggle,
                        icon: Icon(Icons.gif_box_outlined, color: open ? c.text : c.textMuted),
                      ),
                    ),
                  ),
                if (stickersOf(_c.packs) case final stickers when stickers.isNotEmpty)
                  slot(
                    StickerPickerAnchor(
                      packs: stickers,
                      onPick: (image) => _c.timeline
                          .sendSticker(image: image)
                          .then((_) => _c.onSent?.call())
                          .catchError((Object e) => widget.onError('Couldn\'t send the sticker: ${errorText(e)}')),
                      builder: (context, toggle, open) => IconButton(
                        tooltip: context.l.stickers,
                        onPressed: toggle,
                        icon: Icon(Icons.sticky_note_2_outlined, color: open ? c.text : c.textMuted),
                      ),
                    ),
                  ),
                slot(
                  EmojiPickerAnchor(
                    onPick: _insert,
                    packs: _c.packs,
                    onPickImage: (image) => _insert(':${image.shortcode}: '),
                    closeOnPick: false,
                    builder: (context, toggle, open) => IconButton(
                      tooltip: context.l.emoji,
                      onPressed: toggle,
                      icon: Icon(Icons.emoji_emotions_outlined, color: open ? c.text : c.textMuted),
                    ),
                  ),
                ),
                if (_canSend)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: slot(
                      GestureDetector(
                        onLongPressStart: (d) => _sendMenu(d.globalPosition),
                        onSecondaryTapUp: (d) => _sendMenu(d.globalPosition),
                        child: IconButton(
                          tooltip: editing != null ? context.l.save : context.l.sendRightClickToSendLater,
                          onPressed: _send,
                          icon: Icon(editing != null ? Icons.check_rounded : Icons.send_rounded, color: c.accent),
                        ),
                      ),
                    ),
                  )
                else if (_canRecord && editing == null)
                  Padding(
                    padding: const EdgeInsets.only(right: 4),
                    child: slot(
                      IconButton(
                        tooltip: context.l.recordAVoiceMessage,
                        onPressed: () => _startVoice(locked: true),
                        icon: Icon(Icons.mic_none_rounded, color: c.textMuted),
                      ),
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
                text: context.l.replyingTo,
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
          _touch ? context.l.editingMessage : context.l.editingMessageEscapeToCancelEnter,
          style: TextStyle(color: c.textMuted),
        ),
      );
    }

    if (_command case final command? when editing == null) {
      banner = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ?banner,
          Container(
            key: const ValueKey('bot-command'),
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 12),
            decoration: ShapeDecoration(
              color: c.elevated,
              shape: context.shapes.corners(
                banner == null ? const BorderRadius.vertical(top: Radius.circular(11)) : BorderRadius.zero,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '/${command.name}',
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        command.description.isEmpty
                            ? (widget.memberOf?.call(command.bot)?.name ?? command.bot)
                            : command.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.textMuted, fontSize: 13),
                      ),
                    ),
                    IconButton(
                      tooltip: context.l.close,
                      onPressed: _closeCommand,
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.close_rounded, size: 18, color: c.textMuted),
                    ),
                  ],
                ),
                CallbackShortcuts(
                  bindings: {const SingleActivator(LogicalKeyboardKey.escape): _closeCommand},
                  child: CommandArgumentsForm(
                    key: ObjectKey(command),
                    arguments: command.arguments,
                    inline: true,
                    errors: _commandErrors,
                    onChanged: (values) => setState(() => _commandValues = values),
                    onSubmit: _send,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final typing = TypingIndicator(controller: _c, memberOf: widget.memberOf, overlay: _touch);
    // On a phone, who's typing shows just above the box, over the
    // messages, so the box sits right on the keyboard; on a computer, in
    // a strip under it, as on Discord.
    Widget withTyping(Widget box, {Widget? below}) => _touch
        ? Stack(
            clipBehavior: Clip.none,
            children: [
              Column(mainAxisSize: MainAxisSize.min, children: [box, const SizedBox(height: 8), ?below]),
              Positioned(
                left: 0,
                right: 0,
                top: -typingStripHeight,
                child: IgnorePointer(child: typing),
              ),
            ],
          )
        : Column(mainAxisSize: MainAxisSize.min, children: [box, typing]);

    // Locked down during a raid, and we've only just come.
    if (widget.lockedDown) {
      final until = widget.lockedDownUntil;
      return withTyping(
        Padding(
          padding: EdgeInsets.symmetric(horizontal: _touch ? 10 : 16),
          child: Container(
            key: const ValueKey('locked-down'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: ShapeDecoration(
              color: c.panel,
              shape: context.shapes.surface(_touch ? 22 : 12).copyWith(side: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                Icon(Icons.lock_clock_rounded, size: 20, color: c.textFaint),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    until == null
                        ? context.l.thisServerIsLockedDownFor
                        : context.l.thisServerIsLockedDownUntil(lockdownEnd(until)),
                    style: TextStyle(color: c.textFaint, fontSize: _fontSize),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // The server's join gate: its rules to agree to, then maybe a wait.
    if (widget.joinGate case final gate? when !gate.agreed || _gateWait(gate) != null) {
      final wait = _gateWait(gate);
      return withTyping(
        Padding(
          padding: EdgeInsets.symmetric(horizontal: _touch ? 10 : 16),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
            decoration: ShapeDecoration(
              color: c.panel,
              shape: context.shapes.surface(_touch ? 22 : 12).copyWith(side: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                Icon(gate.agreed ? Icons.hourglass_top_rounded : Icons.gavel_rounded, size: 20, color: c.textFaint),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    gate.agreed
                        ? 'This server has newcomers wait a little: you can post in ${wait! ~/ 60 + 1} '
                              'minute${wait ~/ 60 == 0 ? '' : 's'}.'
                        : context.l.thisServerAsksYouToAgree,
                    style: TextStyle(color: c.textFaint, fontSize: _fontSize),
                  ),
                ),
                if (!gate.agreed && widget.onAgree != null)
                  TextButton(
                    onPressed: () => showRulesToAgree(context, rules: gate.rules, onAgree: widget.onAgree!),
                    child: Text(context.l.readTheRules),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    final timedOut = widget.timedOutUntil;
    if (!widget.canPost || timedOut != null) {
      return withTyping(
        Padding(
          padding: EdgeInsets.symmetric(horizontal: _touch ? 10 : 16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: ShapeDecoration(
              color: c.panel,
              shape: context.shapes.surface(_touch ? 22 : 12).copyWith(side: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                Icon(timedOut != null ? Icons.timer_outlined : Icons.campaign_rounded, size: 20, color: c.textFaint),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    timedOut != null
                        ? context.l.youreTimedOutUntilYouCan(
                            formatStamp(context, BigInt.from(timedOut.millisecondsSinceEpoch)),
                          )
                        : context.l.youCantPostInOnlySome(widget.roomPrefix, widget.roomName),
                    style: TextStyle(color: c.textFaint, fontSize: _fontSize),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (banner == null && _over > 0) {
      banner = Container(
        key: const ValueKey('too-long'),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        decoration: ShapeDecoration(
          color: c.elevated,
          shape: context.shapes.corners(const BorderRadius.vertical(top: Radius.circular(11))),
        ),
        child: Row(
          children: [
            Icon(Icons.short_text_rounded, size: 16, color: c.warning),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                context.l.messageTooLongForServer(
                  sizeText(_over),
                  sizeText((serverLimits.value?.message ?? BigInt.from(65536)).toInt()),
                ),
                style: TextStyle(color: c.textMuted, fontSize: 13),
              ),
            ),
          ],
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

    if (banner == null && editing == null && _c.scheduled.isNotEmpty) {
      banner = ScheduledBanner(controller: _c, onError: widget.onError);
    }

    var box = _touch ? _phoneBox(c, banner, editing) : _desktopBox(c, banner, editing);
    // Sharing where we are live here: until when, and Stop.
    if (_c.later case final later? when canShareLocation) {
      box = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: LiveLocationBar(roomId: later.roomId),
          ),
          box,
        ],
      );
    }

    final composer = LayoutBuilder(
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
            child: withTyping(box, below: _touch ? _panelArea(c) : null),
          ),
        );
      },
    );
    if (!_touch) return composer;
    return PopScope(
      // Back closes the panel first, as it would the keyboard.
      canPop: _panel == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _closePanel();
      },
      child: TapRegion(
        // A tap on the messages puts the panel away.
        onTapOutside: (_) {
          if (_panel != null && !_handoff) _closePanel();
        },
        child: composer,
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
            tooltip: context.l.close,
            onPressed: onClose,
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close_rounded, size: 18, color: c.textMuted),
          ),
        ],
      ),
    );
  }
}

/// What the panel where a phone's keyboard goes shows.
enum _Tab { emoji, gifs, stickers, photos }

/// A round button beside a phone's message box.
class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.filled = false,
    this.held = false,
  });

  final String tooltip;

  /// Held for more, as Send and the mic are: a tooltip would take the long
  /// press on a phone, so the label is only for screen readers.
  final bool held;
  final IconData icon;
  final VoidCallback onPressed;

  /// In the accent colour: Send, once there's something to send.
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return IconButton(
      tooltip: held ? null : tooltip,
      onPressed: onPressed,
      // As high as a line of the box, its border included.
      constraints: const BoxConstraints.tightFor(width: 46, height: 46),
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: filled ? c.accent : c.panel,
        shape: CircleBorder(side: filled ? BorderSide.none : BorderSide(color: c.border)),
      ),
      // Said by the button itself: a label around it would be a node apart.
      icon: Icon(icon, size: 22, color: filled ? c.onAccent : c.textMuted, semanticLabel: held ? tooltip : null),
    );
  }
}

/// The message box full screen, for writing at length on a phone: swiped
/// up to from the box. Pops true to send.
class _FullEditor extends StatelessWidget {
  const _FullEditor({
    required this.title,
    required this.text,
    required this.canSend,
    required this.sendLabel,
    required this.field,
    required this.suggestions,
  });

  final String title;
  final TextEditingController text;
  final bool Function() canSend;
  final String sendLabel;
  final Widget field;

  /// What `@`, `#` and `:` suggest, over the keyboard.
  final Widget suggestions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.chat,
      body: SafeArea(
        child: Column(
          children: [
            GestureDetector(
              // Swiping the top down goes back to the chat.
              onVerticalDragEnd: (d) {
                if ((d.primaryVelocity ?? 0) > 300) Navigator.pop(context, false);
              },
              child: Container(
                height: 56,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: c.border)),
                ),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: context.l.backToTheChat,
                      onPressed: () => Navigator.pop(context, false),
                      icon: Icon(Icons.keyboard_arrow_down_rounded, color: c.textMuted),
                    ),
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.text, fontWeight: FontWeight.w600, fontSize: 16),
                      ),
                    ),
                    ListenableBuilder(
                      listenable: text,
                      builder: (context, _) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _RoundButton(
                          tooltip: sendLabel,
                          icon: sendLabel == 'Save' ? Icons.check_rounded : Icons.send_rounded,
                          filled: canSend(),
                          onPressed: () {
                            if (canSend()) Navigator.pop(context, true);
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(child: field),
            suggestions,
          ],
        ),
      ),
    );
  }
}

/// When a lockdown ends, as the composer and server settings say it: the
/// time today, else the day and time.
String lockdownEnd(DateTime until, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final hm = '${until.hour.toString().padLeft(2, '0')}:${until.minute.toString().padLeft(2, '0')}';
  if (until.year == today.year && until.month == today.month && until.day == today.day) return hm;
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${months[until.month - 1]} ${until.day}, $hm';
}
