import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../rust/api/timeline_types.dart' show EventEntry;
import 'autocomplete.dart' show PickedMention;
import 'uploads.dart' show PendingUpload;

/// What was left in a message box: kept when its room or thread is left,
/// and put back on coming back. The text (with its picked mentions) is
/// kept on the device too, so it's still there after a restart; files and
/// the message replied to only while Miscord runs.
class ComposerDraft {
  const ComposerDraft({required this.text, this.mentions = const [], this.files = const [], this.replyingTo});

  final TextEditingValue text;
  final List<PickedMention> mentions;
  final List<PendingUpload> files;
  final EventEntry? replyingTo;

  bool get isEmpty => text.text.trim().isEmpty && files.isEmpty && replyingTo == null;
}

/// Every box's draft, by room ID, or `room/thread/root` for a thread's.
class ComposerDrafts {
  final _drafts = <String, ComposerDraft>{};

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

  /// Keeps [draft] as [key]'s; an empty one forgets it.
  void keep(String key, ComposerDraft draft) {
    if (draft.isEmpty) {
      _drafts.remove(key);
    } else {
      _drafts[key] = draft;
    }
    unawaited(_store(key, draft));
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
          'mentions': [
            for (final m in draft.mentions) {'text': m.text, 'href': m.href},
          ],
        }),
      );
    } catch (_) {}
  }

  @visibleForTesting
  void clear() => _drafts.clear();
}

final composerDrafts = ComposerDrafts();
