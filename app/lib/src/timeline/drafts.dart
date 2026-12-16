import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../rust/api/client.dart';
import '../rust/api/timeline_types.dart' show EventEntry;
import '../rust/api/types.dart' show DraftMention, SyncedDraft;
import 'autocomplete.dart' show PickedMention;
import 'uploads.dart' show PendingUpload;

/// What was left in a message box: kept when its room or thread is left,
/// and put back on coming back. The text (with its picked mentions) is
/// kept on the device too, so it's still there after a restart, and for our
/// other devices, so it's there on the next one too (sealed in our account
/// data, as the core keeps it); files and the message replied to only here,
/// while Miscord runs.
class ComposerDraft {
  const ComposerDraft({
    required this.text,
    this.mentions = const [],
    this.files = const [],
    this.replyingTo,
    this.ts = 0,
  });

  final TextEditingValue text;
  final List<PickedMention> mentions;
  final List<PendingUpload> files;
  final EventEntry? replyingTo;

  /// When its text was written (ms); 0 when it isn't known.
  final int ts;

  bool get isEmpty => text.text.trim().isEmpty && files.isEmpty && replyingTo == null;
}

/// Where drafts go for our other devices: the core's, or a test's.
abstract interface class DraftSync {
  Future<SyncedDraft?> get(String key);
  Future<void> put(String key, SyncedDraft draft);
}

class RustDraftSync implements DraftSync {
  RustDraftSync(this.client);

  final MiscordClient client;

  @override
  Future<SyncedDraft?> get(String key) => client.syncedDraft(key: key);

  @override
  Future<void> put(String key, SyncedDraft draft) => client.syncDraft(key: key, draft: draft);
}

/// Every box's draft, by room ID, or `room/thread/root` for a thread's.
class ComposerDrafts {
  final _drafts = <String, ComposerDraft>{};

  /// Our other devices' drafts; none until signed in.
  DraftSync? sync;

  /// What each box had when it was opened (its text and when it was
  /// written), so leaving one as it was writes nothing over a newer draft
  /// from elsewhere.
  final _opened = <String, (String, int)>{};

  static const _prefix = 'drafts.';

  /// [key]'s draft, if one was left while Miscord ran.
  ComposerDraft? operator [](String key) => _drafts[key];

  /// [key]'s draft from an earlier run: its text, if any was left.
  Future<ComposerDraft?> stored(String key) async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString('$_prefix$key');
      if (raw == null) return null;
      final json = jsonDecode(raw) as Map<String, Object?>;
      final text = json['text'] as String? ?? '';
      return ComposerDraft(
        ts: json['ts'] as int? ?? 0,
        text: TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        ),
        mentions: [
          for (final m in (json['mentions'] as List<Object?>? ?? const []).cast<Map<String, Object?>>())
            PickedMention(m['text']! as String, m['href']! as String),
        ],
      );
    } catch (_) {
      return null;
    }
  }

  /// A draft for [key] newer than [here] (what's in the box as it opens,
  /// if anything): from an earlier run of this device, or from another
  /// device; an empty one when the newest says it was sent or cleared.
  /// None when [here]'s the newest.
  Future<ComposerDraft?> newer(String key, ComposerDraft? here) async {
    final local = here ?? await stored(key);
    _opened[key] = (local?.text.text ?? '', local?.ts ?? 0);
    SyncedDraft? synced;
    try {
      synced = await sync?.get(key);
    } catch (e) {
      debugPrint('synced draft: $e');
    }
    if (synced != null && synced.tsMs > (local?.ts ?? 0)) {
      final text = synced.text;
      _opened[key] = (text, synced.tsMs);
      final draft = ComposerDraft(
        text: TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        ),
        mentions: [for (final m in synced.mentions) PickedMention(m.text, m.href)],
        ts: synced.tsMs,
      );
      // This device's copy is behind now.
      _drafts.remove(key);
      unawaited(_store(key, draft));
      return draft;
    }
    return here == null ? local : null;
  }

  /// Keeps [draft] as [key]'s; an empty one forgets it. Its text goes to
  /// our other devices too when it's changed since the box was opened.
  void keep(String key, ComposerDraft draft) {
    final text = draft.text.text.trim().isEmpty ? '' : draft.text.text;
    final (openedText, openedTs) = _opened[key] ?? ('', 0);
    final changed = text != openedText;
    final ts = changed ? DateTime.now().millisecondsSinceEpoch : openedTs;
    final kept = ComposerDraft(
      text: draft.text,
      mentions: draft.mentions,
      files: draft.files,
      replyingTo: draft.replyingTo,
      ts: ts,
    );
    if (kept.isEmpty) {
      _drafts.remove(key);
    } else {
      _drafts[key] = kept;
    }
    _opened[key] = (text, ts);
    unawaited(_store(key, kept));
    if (changed) unawaited(_put(key, kept, text));
  }

  Future<void> _put(String key, ComposerDraft draft, String text) async {
    try {
      await sync?.put(
        key,
        SyncedDraft(
          text: text,
          mentions: text.isEmpty
              ? const []
              : [for (final m in draft.mentions) DraftMention(text: m.text, href: m.href)],
          tsMs: draft.ts,
        ),
      );
    } catch (e) {
      debugPrint('syncing a draft: $e');
    }
  }

  Future<void> _store(String key, ComposerDraft draft) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final text = draft.text.text;
      if (text.trim().isEmpty) {
        await prefs.remove('$_prefix$key');
        return;
      }
      await prefs.setString(
        '$_prefix$key',
        jsonEncode({
          'text': text,
          'ts': draft.ts,
          'mentions': [
            for (final m in draft.mentions) {'text': m.text, 'href': m.href},
          ],
        }),
      );
    } catch (_) {}
  }

  @visibleForTesting
  void clear() {
    _drafts.clear();
    _opened.clear();
    sync = null;
  }
}

final composerDrafts = ComposerDrafts();
