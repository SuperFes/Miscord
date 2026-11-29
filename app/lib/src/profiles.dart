import 'dart:async';
import 'dart:collection';

import 'package:material_ui/material_ui.dart';

import 'rust/api/client.dart';
import 'rust/api/types.dart';

/// Other people's profile cards, for the flair drawn around their names and
/// avatars in lists: their decoration, theme and accent.
///
/// Widgets ask with [of] as they build; a profile not seen yet, or seen too
/// long ago, is fetched in the background, a few at a time, and listeners
/// hear once a batch has come in.
class ProfileStore extends ChangeNotifier {
  ProfileStore(this.client, {this.fresh = const Duration(minutes: 15)});

  final MiscordClient client;

  /// How long a profile is kept before it's asked for again.
  final Duration fresh;

  static const _atOnce = 4;

  final _cards = <String, ({UserCard? card, DateTime at})>{};
  final _queue = Queue<String>();
  final _asking = <String>{};
  Timer? _notifySoon;
  bool _disposed = false;

  /// [userId]'s card if it's been fetched, fetching it if it hasn't (or is
  /// stale). Profiles that can't be fetched count as having no flair.
  UserCard? of(String userId) {
    final known = _cards[userId];
    if (known == null || DateTime.now().difference(known.at) > fresh) _want(userId);
    return known?.card;
  }

  /// Takes a card we already have, such as our own after editing it.
  void put(UserCard card) {
    _cards[card.userId] = (card: card, at: DateTime.now());
    _notify();
  }

  /// Forgets [userId]'s card, so the next [of] fetches it again.
  void forget(String userId) {
    if (_cards.remove(userId) != null) _notify();
  }

  void _want(String userId) {
    if (_asking.contains(userId) || _queue.contains(userId)) return;
    _queue.add(userId);
    // Lists build many rows in one frame; start after it.
    scheduleMicrotask(_pump);
  }

  void _pump() {
    while (!_disposed && _asking.length < _atOnce && _queue.isNotEmpty) {
      final userId = _queue.removeFirst();
      _asking.add(userId);
      client
          .userCard(userId: userId)
          .then<UserCard?>((card) => card)
          .catchError((Object e) {
            debugPrint('profile of $userId: $e');
            return null;
          })
          .then((card) {
            _asking.remove(userId);
            if (_disposed) return;
            final before = _cards[userId]?.card;
            _cards[userId] = (card: card, at: DateTime.now());
            if (!_sameFlair(before, card)) _notify();
            _pump();
          });
    }
  }

  void _notify() {
    _notifySoon ??= Timer(const Duration(milliseconds: 150), () {
      _notifySoon = null;
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _notifySoon?.cancel();
    super.dispose();
  }
}

/// Whether two cards draw the same: only the flair matters to lists.
bool _sameFlair(UserCard? a, UserCard? b) =>
    a?.avatarDecoration == b?.avatarDecoration &&
    a?.accentColor == b?.accentColor &&
    (a?.themeColors.join() ?? '') == (b?.themeColors.join() ?? '');

/// Hands a [ProfileStore] down to the widgets that draw people's flair.
class ProfileScope extends InheritedNotifier<ProfileStore> {
  const ProfileScope({super.key, required ProfileStore store, required super.child}) : super(notifier: store);

  /// The store, rebuilding the caller as profiles come in; null outside one.
  static ProfileStore? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ProfileScope>()?.notifier;

  /// The store, without rebuilding the caller.
  static ProfileStore? read(BuildContext context) => context.getInheritedWidgetOfExactType<ProfileScope>()?.notifier;
}
