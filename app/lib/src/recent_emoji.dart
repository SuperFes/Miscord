import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'rust/api/client.dart';
import 'rust/api/types.dart';

/// The account data the list is kept in, Element's.
const recentEmojiKind = 'io.element.recent_emoji';

/// [emoji] without its variation selectors, so `👍` and `👍️` count as one.
String emojiKey(String emoji) => emoji.replaceAll('️', '');

/// The emoji we use most, as Discord's "Frequently Used": kept in our
/// account data (Element's `io.element.recent_emoji`, so Element and Cinny
/// share it), with each use counted here at once and written behind.
///
/// It's read as soon as the store is made, not when first asked for: a
/// message's menu reads it once as it opens, and asking only then showed
/// the default reactions the first time.
class RecentEmojiStore extends ChangeNotifier {
  RecentEmojiStore({required this.load, required this.save, Stream<Object?>? changes}) {
    refresh();
    _changes = changes?.listen((_) => refresh(), onError: (Object e) => debugPrint('recent emoji changes: $e'));
  }

  RecentEmojiStore.client(MiscordClient client)
    : this(
        load: client.recentEmoji,
        save: (emoji) => client.useEmoji(emoji: emoji),
        // Another device of ours using some.
        changes: client.watchAccountSettings(kind: recentEmojiKind),
      );

  /// The list as kept, the last used first.
  final Future<List<RecentEmoji>> Function() load;

  /// Counts a use, returning the list as it then stands.
  final Future<List<RecentEmoji>> Function(String emoji) save;

  List<(String, int)> _entries = const [];
  bool _loaded = false;
  bool _loading = false;
  bool _disposed = false;
  bool _again = false;
  StreamSubscription<Object?>? _changes;

  /// Whether the kept list has come in.
  bool get loaded => _loaded;

  /// Asks for the list again, as another device may have used some since.
  void refresh() {
    if (_loading) {
      // What's being read may be from before the change.
      _again = true;
      return;
    }
    _loading = true;
    Future.sync(load)
        .then((list) {
          _loading = false;
          if (_disposed) return;
          _take(list);
          if (_again) {
            _again = false;
            refresh();
          }
        })
        .catchError((Object e) {
          _loading = false;
          debugPrint('recent emoji: $e');
          if (_disposed || _loaded) return;
          _loaded = true;
          notifyListeners();
        });
  }

  void _take(List<RecentEmoji> list) {
    _entries = [for (final r in list) (r.emoji, r.uses.toInt())];
    _loaded = true;
    notifyListeners();
  }

  /// The most used, at most [limit], the more recent first among equals,
  /// as Element ranks them.
  List<String> frequent([int limit = 24]) {
    if (!_loaded && !_loading) refresh();
    final ranked = [..._entries.indexed]..sort((a, b) => a.$2.$2 != b.$2.$2 ? b.$2.$2 - a.$2.$2 : a.$1 - b.$1);
    return [for (final (_, (emoji, _)) in ranked.take(limit)) emoji];
  }

  /// Counts a use of [emoji], or a custom emoji's `mxc://` URI.
  void use(String emoji) {
    final key = emojiKey(emoji);
    final i = _entries.indexWhere((e) => emojiKey(e.$1) == key);
    final uses = i < 0 ? 1 : _entries[i].$2 + 1;
    _entries = [
      (emoji, uses),
      for (final (j, e) in _entries.indexed)
        if (j != i) e,
    ];
    notifyListeners();
    Future.sync(() => save(emoji)).then((list) {
      if (!_disposed) _take(list);
    }, onError: (Object e) => debugPrint('counting $emoji: $e'));
  }

  @override
  void dispose() {
    _disposed = true;
    _changes?.cancel();
    super.dispose();
  }
}

/// Hands a [RecentEmojiStore] down to the emoji pickers and reaction bars.
class RecentEmojiScope extends InheritedNotifier<RecentEmojiStore> {
  const RecentEmojiScope({super.key, required RecentEmojiStore store, required super.child}) : super(notifier: store);

  /// The store, rebuilding the caller as it changes; null outside one.
  static RecentEmojiStore? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RecentEmojiScope>()?.notifier;

  /// The store, without rebuilding the caller.
  static RecentEmojiStore? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<RecentEmojiScope>()?.notifier;
}

/// The [count] reactions offered on a message, as Discord's: our most used
/// Unicode emoji, then [defaults] for the rest. Outside a build (for a
/// sheet), [listen] is false.
List<String> quickReactionsFor(BuildContext context, int count, List<String> defaults, {bool listen = true}) {
  final store = listen ? RecentEmojiScope.maybeOf(context) : RecentEmojiScope.read(context);
  final used = store?.frequent(count * 2) ?? const [];
  final seen = <String>{};
  return [
    for (final e in [...used.where((e) => !e.startsWith('mxc://')), ...defaults])
      if (seen.add(emojiKey(e))) e,
  ].take(count).toList();
}
