import 'dart:async';

import 'package:flutter/foundation.dart';

import '../clock.dart';
import '../upload_settings.dart';
import '../rust/api/bot_commands.dart' show BotCommandInfo;
import '../rust/api/client.dart';
import '../rust/api/scheduled.dart';
import '../rust/api/timeline.dart';
import '../rust/api/timeline_types.dart';
import '../rust/api/types.dart' show ServerRole;
import 'autocomplete.dart' show roleLink;
import 'emotes.dart';
import 'uploads.dart';
import 'media_gallery.dart' show ChannelHistory;
import '../rust/api/voice_messages.dart' show VoiceClip;
import '../errors.dart';
import '../jobs.dart' show tellApp;
import '../l10n.dart';

/// Applies a batch of timeline diffs to [entries] in place.
///
/// Mirrors eyeball-im's `VectorDiff` semantics, which is what the Rust side
/// forwards unchanged.
void applyDiffs(List<TimelineEntry> entries, List<TimelineDiff> diffs) {
  for (final diff in diffs) {
    switch (diff) {
      case TimelineDiff_Append(:final values):
        entries.addAll(values);
      case TimelineDiff_Clear():
        entries.clear();
      case TimelineDiff_PushFront(:final value):
        entries.insert(0, value);
      case TimelineDiff_PushBack(:final value):
        entries.add(value);
      case TimelineDiff_PopFront():
        entries.removeAt(0);
      case TimelineDiff_PopBack():
        entries.removeLast();
      case TimelineDiff_Insert(:final index, :final value):
        entries.insert(index, value);
      case TimelineDiff_Set(:final index, :final value):
        entries[index] = value;
      case TimelineDiff_Remove(:final index):
        entries.removeAt(index);
      case TimelineDiff_Truncate(:final length):
        entries.removeRange(length, entries.length);
      case TimelineDiff_Reset(:final values):
        entries
          ..clear()
          ..addAll(values);
    }
  }
}

/// Messages from the same sender within this window stack under one header.
const groupWindow = Duration(minutes: 7);

/// Whether [current] continues [previous]'s group, Discord-style: same
/// sender, close together, and not a reply (replies always get a header).
bool continuesGroup(TimelineEntry? previous, TimelineEntry current) {
  if (previous is! TimelineEntry_Event || current is! TimelineEntry_Event) return false;
  final a = previous.field0;
  final b = current.field0;
  if (a.sender != b.sender || b.replyTo != null) return false;
  if (a.content is EntryContent_Notice || b.content is EntryContent_Notice) return false;
  if (a.content is EntryContent_Joined || b.content is EntryContent_Joined) return false;
  final gap = (b.timestampMs - a.timestampMs).toInt();
  return gap >= 0 && gap < groupWindow.inMilliseconds;
}

/// A message sent longer ago than this doesn't play its effect: it's
/// history, not arriving.
const effectFresh = Duration(seconds: 60);

/// The same effect from the same message (its local echo, then the server's)
/// plays once in this long.
const _effectRepeat = Duration(seconds: 30);

/// The effect of the newest message that [diffs] bring in, if it's
/// [effectFresh] at [now]: what the room plays over itself.
({String effect, String key})? arrivingEffect(List<TimelineDiff> diffs, DateTime now) {
  ({String effect, String key})? found;
  void check(TimelineEntry value) {
    if (value case TimelineEntry_Event(field0: final e)) {
      if (e.content case EntryContent_Text(:final effect?, :final body)) {
        final age = now.millisecondsSinceEpoch - e.timestampMs.toInt();
        if (age < effectFresh.inMilliseconds) found = (effect: effect, key: '${e.sender}|$effect|$body');
      }
    }
  }

  for (final diff in diffs) {
    switch (diff) {
      case TimelineDiff_PushBack(:final value) || TimelineDiff_Insert(:final value):
        check(value);
      case TimelineDiff_Append(:final values):
        values.forEach(check);
      default:
    }
  }
  return found;
}

/// We stop counting as typing after this long without a keystroke.
const typingIdle = Duration(seconds: 5);

/// Someone shown as typing is let go after this long, unless they stop
/// and start again: a client that never says it stopped (or a "stopped"
/// that never arrives) would leave them typing for good. Servers don't
/// pass on a notice that only renews, so this is from when they started.
const typingShownFor = Duration(seconds: 20);

/// How often typing is reported while it continues. The SDK only sends a
/// renewal every 3 seconds; this just keeps calls off every keystroke.
const typingRenew = Duration(seconds: 1);

/// Some attachments couldn't be sent; they are back in
/// [TimelineController.attachments].
class UploadFailed implements Exception {
  UploadFailed(this.message, {required this.captionLost});

  final String message;

  /// The message text went with a failed file, so the composer should keep it.
  final bool captionLost;

  @override
  String toString() => message;
}

/// Bumped when the privacy settings change, so open rooms check again
/// whether to preview links.
final privacyVersion = ValueNotifier(0);

/// Owns one room's timeline handle and the entries it streams.
class TimelineController extends ChangeNotifier implements ChannelHistory {
  TimelineController(this.timeline, {this.focused = false}) : reachedEnd = !focused {
    _sub = timeline.watch().listen((diffs) {
      applyDiffs(entries, diffs);
      if (!focused) _effectFrom(diffs);
      notifyListeners();
    });
    _typingSub = timeline.watchTyping().listen(_typed);
    _checkPreviews();
    privacyVersion.addListener(_checkPreviews);
  }

  void _checkPreviews() {
    timeline.previewsAllowed().then((allowed) {
      if (_disposed || allowed == previewsAllowed) return;
      previewsAllowed = allowed;
      notifyListeners();
    });
    timeline.bundledPreviewsAllowed().then((allowed) {
      if (_disposed || allowed == bundledPreviewsAllowed) return;
      bundledPreviewsAllowed = allowed;
      notifyListeners();
    });
  }

  bool _disposed = false;

  /// The effects of messages as they come in, by name, for the room to play.
  final effects = ValueNotifier<({String effect, int n})?>(null);
  final Map<String, DateTime> _effectsPlayed = {};

  void _effectFrom(List<TimelineDiff> diffs) {
    final now = clock();
    final arriving = arrivingEffect(diffs, now);
    if (arriving == null) return;
    _effectsPlayed.removeWhere((_, at) => now.difference(at) > _effectRepeat);
    if (_effectsPlayed.containsKey(arriving.key)) return;
    _effectsPlayed[arriving.key] = now;
    effects.value = (effect: arriving.effect, n: (effects.value?.n ?? 0) + 1);
  }

  /// Whether to preview linked pages: by default not in encrypted rooms;
  /// see the privacy settings.
  bool previewsAllowed = false;

  /// Whether to show previews senders bundled in their messages: unless
  /// previews are off.
  bool bundledPreviewsAllowed = false;

  final RoomTimeline timeline;
  @override
  final List<TimelineEntry> entries = [];
  late final StreamSubscription<List<TimelineDiff>> _sub;
  late final StreamSubscription<List<String>> _typingSub;

  /// Who else is typing, as user IDs: on its own notifier, so someone
  /// starting or stopping builds the typing line again, not the messages.
  final typingNow = ValueNotifier<List<String>>(const []);

  List<String> get typing => typingNow.value;

  /// When each user the server says is typing started.
  final Map<String, DateTime> _typingSince = {};
  Timer? _typingExpiry;

  void _typed(List<String> users) {
    final now = clock();
    _typingSince.removeWhere((id, _) => !users.contains(id));
    for (final id in users) {
      _typingSince.putIfAbsent(id, () => now);
    }
    _showTyping();
  }

  /// Shows who's typing, leaving out those started too long ago, and
  /// looks again when the next of them is due to go.
  void _showTyping() {
    if (_disposed) return;
    final now = clock();
    final shown = [
      for (final MapEntry(key: id, value: since) in _typingSince.entries)
        if (now.difference(since) < typingShownFor) id,
    ];
    _typingExpiry?.cancel();
    final due = [for (final id in shown) _typingSince[id]!.add(typingShownFor).difference(now)];
    if (due.isNotEmpty) _typingExpiry = Timer(due.reduce((a, b) => a < b ? a : b), _showTyping);
    if (listEquals(shown, typing)) return;
    typingNow.value = shown;
  }

  bool _composing = false;
  Timer? _composingIdle;

  /// Running until typing may be reported again.
  Timer? _composingRenew;

  bool _paginating = false;
  @override
  bool reachedStart = false;

  /// Opened around an older message instead of live: new messages don't
  /// arrive, and newer history loads with [loadNewer].
  final bool focused;

  /// The newest message is loaded; always so for a live timeline.
  bool reachedEnd;
  bool _paginatingForward = false;

  /// Called after sending: from a [focused] timeline, which won't show
  /// what was sent, the live one should take over.
  VoidCallback? onSent;

  /// Called once what's on screen has been marked read.
  VoidCallback? onRead;

  /// Sends the read receipt for what's on screen.
  Future<void> markRead() async {
    await timeline.markRead();
    onRead?.call();
  }

  /// Set when loading history failed; automatic loading stops until the
  /// user scrolls up again.
  bool paginationFailed = false;

  /// Message being replied to, shown above the composer.
  EventEntry? replyingTo;

  /// Message being edited in the composer.
  EventEntry? editing;

  /// Custom emoji and sticker packs usable here, loaded by whoever opened
  /// the timeline.
  List<ImagePack> get packs => _packs;
  List<ImagePack> _packs = const [];
  set packs(List<ImagePack> packs) {
    if (identical(packs, _packs)) return;
    _packs = packs;
    if (!_disposed) notifyListeners();
  }

  /// Files waiting in the composer, sent with the next message.
  final List<PendingUpload> attachments = [];

  void attach(Iterable<PendingUpload> files) {
    attachments.addAll(files);
    notifyListeners();
  }

  void detach(PendingUpload file) {
    attachments.remove(file);
    notifyListeners();
  }

  /// [old] edited into [edited], in its place.
  void replaceAttachment(PendingUpload old, PendingUpload edited) {
    final at = attachments.indexOf(old);
    if (at < 0) return;
    attachments[at] = edited;
    notifyListeners();
  }

  /// Call as the message box changes: typing notices go out while there's
  /// text and stop on sending, clearing the box, or a few idle seconds.
  void composing(bool active) {
    _composingIdle?.cancel();
    if (active) _composingIdle = Timer(typingIdle, () => composing(false));
    // The server forgets a notice after its timeout, so keep renewing it.
    if (active == _composing && (!active || (_composingRenew?.isActive ?? false))) return;
    _composing = active;
    _composingRenew?.cancel();
    if (active) _composingRenew = Timer(typingRenew, () {});
    timeline.setTyping(typing: active).catchError((Object e) => debugPrint('typing notice: $e'));
  }

  @override
  Future<void> loadOlder() async {
    if (_paginating || reachedStart) return;
    _paginating = true;
    paginationFailed = false;
    try {
      reachedStart = await timeline.paginateBack(count: 40);
    } catch (_) {
      paginationFailed = true;
      rethrow;
    } finally {
      _paginating = false;
      notifyListeners();
    }
  }

  Future<void> loadNewer() async {
    if (_paginatingForward || reachedEnd) return;
    _paginatingForward = true;
    try {
      reachedEnd = await timeline.paginateForward(count: 40);
    } finally {
      _paginatingForward = false;
      notifyListeners();
    }
  }

  void replyTo(EventEntry? event) {
    replyingTo = event;
    editing = null;
    notifyListeners();
  }

  void edit(EventEntry? event) {
    editing = event;
    replyingTo = null;
    notifyListeners();
  }

  /// The newest message we can edit, for the composer's up-arrow shortcut.
  EventEntry? get lastEditable {
    for (final e in entries.reversed) {
      if (e is TimelineEntry_Event && e.field0.isOwn && e.field0.editable) return e.field0;
    }
    return null;
  }

  /// Sends [text], the Markdown as typed, with the [mentions] picked in it
  /// (what was typed for each → its `matrix.to` link).
  /// The server's roles, for the role mentions a message picks.
  List<ServerRole> roles = const [];

  /// With [silent], it notifies nobody, as `@silent` first does.
  Future<void> submit(String text, {Map<String, String> mentions = const {}, bool silent = false}) async {
    final edit = editing != null;
    await _submit(text.trim(), mentions, silent: silent);
    if (!edit) onSent?.call();
  }

  /// Sends a bot's [command] with what was [written] in each of its
  /// arguments' boxes, by name, replying where we were.
  Future<void> submitBotCommand(BotCommandInfo command, Map<String, String> written, {bool silent = false}) async {
    composing(false);
    final replyingTo = this.replyingTo;
    this.replyingTo = null;
    notifyListeners();
    await timeline.sendBotCommand(
      bot: command.bot,
      name: command.name,
      written: [for (final e in written.entries) PromptFieldValue(id: e.key, value: e.value)],
      silent: silent,
      replyTo: switch (replyingTo?.id) {
        ItemId_Event(:final field0) => field0,
        _ => null,
      },
    );
    onSent?.call();
  }

  /// [text] as a draft to send, with the custom emoji and roles it may use.
  Draft draftOf(String text, Map<String, String> mentions, {bool silent = false}) => Draft(
    text: text,
    silent: silent,
    mentions: mentions,
    emotes: text.contains(':') ? emoticonUrls(packs) : const {},
    roles: {
      for (final r in roles)
        if (mentions.containsValue('$roleLink${r.id}')) r.id: RoleMention(color: r.color, members: r.members),
    },
  );

  // ---- Sending later ----

  /// Where messages sent later go: set by whoever opened the timeline.
  /// Without it, there's no sending later here.
  ({MiscordClient client, String roomId, String? thread})? get later => _later;
  ({MiscordClient client, String roomId, String? thread})? _later;
  set later(({MiscordClient client, String roomId, String? thread})? later) {
    _later = later;
    refreshScheduled();
  }

  /// Messages waiting to be sent here (in this thread, or outside threads
  /// in a channel), soonest first.
  List<ScheduledMessage> scheduled = const [];
  Timer? _scheduledDue;

  /// Looks again at what's waiting to be sent here.
  Future<void> refreshScheduled() async {
    final later = this.later;
    if (later == null || focused) return;
    final List<ScheduledMessage> all;
    try {
      all = await later.client.scheduledMessages(roomId: later.roomId);
    } catch (e) {
      debugPrint('scheduled messages: $e');
      return;
    }
    if (_disposed) return;
    scheduled = [
      for (final m in all)
        if (m.thread == later.thread) m,
    ];
    _scheduledDue?.cancel();
    // Gone from the list once sent: look again just after the next is due.
    if (scheduled.isNotEmpty) {
      final due = DateTime.fromMillisecondsSinceEpoch(scheduled.first.sendAtMs.toInt()).difference(clock());
      _scheduledDue = Timer(
        due.isNegative ? const Duration(seconds: 5) : due + const Duration(seconds: 3),
        refreshScheduled,
      );
    }
    notifyListeners();
  }

  /// Sends [text] at [at] instead of now, as a reply to what's being
  /// replied to. Files can't wait yet.
  Future<ScheduledMessage> submitLater(
    String text,
    DateTime at, {
    Map<String, String> mentions = const {},
    bool silent = false,
  }) async {
    final later = this.later;
    if (later == null) throw StateError('no sending later here');
    composing(false);
    final replyingTo = this.replyingTo;
    final replyId = switch (replyingTo?.id) {
      ItemId_Event(:final field0) => field0,
      _ => null,
    };
    this.replyingTo = null;
    notifyListeners();
    try {
      final message = await later.client.scheduleMessage(
        roomId: later.roomId,
        draft: draftOf(text.trim(), mentions, silent: silent),
        replyTo: replyId,
        thread: later.thread,
        sendAtMs: BigInt.from(at.millisecondsSinceEpoch),
      );
      unawaited(refreshScheduled());
      return message;
    } catch (_) {
      this.replyingTo = replyingTo;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> _submit(String text, Map<String, String> mentions, {bool silent = false}) async {
    composing(false);
    final editing = this.editing;
    final replyingTo = this.replyingTo;
    this.editing = null;
    this.replyingTo = null;
    notifyListeners();
    final draft = draftOf(text, mentions, silent: silent);
    if (editing != null) {
      if (text.isEmpty) {
        await timeline.redact(item: editing.id);
      } else {
        await timeline.edit(item: editing.id, draft: draft);
      }
      return;
    }
    var replyId = switch (replyingTo?.id) {
      ItemId_Event(:final field0) => field0,
      _ => null,
    };
    final files = List.of(attachments);
    if (files.isEmpty) {
      if (text.isNotEmpty) await timeline.send(draft: draft, replyTo: replyId);
      return;
    }
    attachments.clear();
    notifyListeners();

    // One file carries the text as its caption, which every client shows
    // with the file. With several, the text goes first as its own message.
    final caption = files.length == 1 && text.isNotEmpty ? draft : null;
    if (files.length > 1 && text.isNotEmpty) {
      try {
        await timeline.send(draft: draft, replyTo: replyId);
      } catch (_) {
        attach(files);
        rethrow;
      }
      replyId = null;
    }
    final failed = <PendingUpload>[];
    final errors = <String>[];
    // Sending carries on if the room's left meanwhile: its timeline stays
    // open till the last file's gone.
    _sending++;
    try {
      await _sendFiles(files, caption, replyId, failed, errors);
    } finally {
      _sending--;
      if (_disposed && _sending == 0) timeline.dispose();
    }
    if (failed.isEmpty) return;
    if (_disposed) {
      tellApp(errors.join('\n'));
      return;
    }
    attach(failed);
    throw UploadFailed(errors.join('\n'), captionLost: caption != null);
  }

  /// Files being sent, which keep the timeline open.
  int _sending = 0;

  Future<void> _sendFiles(
    List<PendingUpload> files,
    Draft? caption,
    String? replyId,
    List<PendingUpload> failed,
    List<String> errors,
  ) async {
    final compress = await compressPictures();
    for (final file in files) {
      final options = UploadOptions(compress: compress, altText: file.altText, viewOnce: file.viewOnce);
      try {
        final path = file.path;
        if (path != null) {
          await timeline.sendFile(path: path, caption: caption, replyTo: replyId, options: options);
        } else {
          await timeline.sendBytes(
            data: file.bytes!,
            filename: file.name,
            caption: caption,
            replyTo: replyId,
            options: options,
          );
        }
        replyId = null;
      } catch (e) {
        failed.add(file);
        errors.add(words.couldntSend(file.name, errorText(e)));
      }
    }
  }

  /// Sends a recorded voice message, as a reply where one was started.
  Future<void> sendVoice(VoiceClip clip) async {
    final replyingTo = this.replyingTo;
    this.replyingTo = null;
    notifyListeners();
    final replyId = switch (replyingTo?.id) {
      ItemId_Event(:final field0) => field0,
      _ => null,
    };
    try {
      await timeline.sendVoice(clip: clip, replyTo: replyId);
    } catch (_) {
      if (!_disposed) {
        this.replyingTo = replyingTo;
        notifyListeners();
      }
      rethrow;
    }
    onSent?.call();
  }

  @override
  void dispose() {
    _disposed = true;
    privacyVersion.removeListener(_checkPreviews);
    composing(false);
    _composingIdle?.cancel();
    _composingRenew?.cancel();
    _typingExpiry?.cancel();
    _scheduledDue?.cancel();
    _sub.cancel();
    _typingSub.cancel();
    typingNow.dispose();
    effects.dispose();
    if (_sending == 0) timeline.dispose();
    super.dispose();
  }
}
