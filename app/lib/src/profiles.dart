import 'dart:async';
import 'dart:collection';

import 'package:material_ui/material_ui.dart';

import 'appearance.dart' show chatLook;
import 'message_header.dart' show Flair;
import 'rust/api/client.dart';
import 'rust/api/types.dart';
import 'theme.dart';
import 'themes.dart' show legible;
import 'widgets/avatar.dart' show parseHexColor;
import 'widgets/server_tags.dart' show sameTag;

/// Other people's profile cards, for the flair drawn around their names and
/// avatars in lists: their decoration, theme, accent and name colour.
///
/// Widgets ask with [of] as they build; a profile not seen yet, or seen too
/// long ago, is fetched in the background, a few at a time, and listeners
/// hear once a batch has come in.
///
/// The core keeps the profiles it fetches on disk: they're read back as the
/// store starts, so people look as they did at once after a restart, and
/// each is asked for again once it's shown and out of date. When sync shows
/// someone's name or avatar changed, theirs is asked for again then.
class ProfileStore extends ChangeNotifier {
  ProfileStore(MiscordClient this.client, {this.fresh = const Duration(minutes: 15)}) {
    _changes = client!.watchProfileChanges().listen(_changed, onError: (Object e) => debugPrint('profile changes: $e'));
    unawaited(_restore());
  }

  /// Only [cards], never fetching more: for previews.
  ProfileStore.fixed(Iterable<UserCard> cards) : client = null, fresh = const Duration(days: 36500) {
    for (final card in cards) {
      _cards[card.userId] = (card: card, at: DateTime.now());
    }
  }

  final MiscordClient? client;

  /// How long a profile is kept before it's asked for again.
  final Duration fresh;

  static const _atOnce = 4;

  final _cards = <String, ({UserCard? card, DateTime at})>{};
  final _queue = Queue<String>();

  /// Who's in [_queue], to look up without going through it.
  final _queued = <String>{};
  final _asking = <String>{};
  Timer? _notifySoon;
  StreamSubscription<String>? _changes;
  bool _disposed = false;

  /// Takes the profiles kept from before, under any fetched meanwhile.
  Future<void> _restore() async {
    final List<KeptCard> kept;
    try {
      kept = await client!.keptUserCards();
    } catch (e) {
      debugPrint('kept profiles: $e');
      return;
    }
    if (_disposed || kept.isEmpty) return;
    var added = false;
    for (final k in kept) {
      if (_cards.containsKey(k.card.userId)) continue;
      _cards[k.card.userId] = (card: k.card, at: DateTime.fromMillisecondsSinceEpoch(k.fetchedMs.toInt()));
      added = true;
    }
    if (added) _notify();
  }

  /// Sync showed [userId]'s name or avatar changed: ask again now.
  void _changed(String userId) {
    final known = _cards[userId];
    if (known == null) return;
    _cards[userId] = (card: known.card, at: DateTime.fromMillisecondsSinceEpoch(0));
    _want(userId);
  }

  /// [userId]'s card if it's been fetched, fetching it if it hasn't (or is
  /// stale). Profiles that can't be fetched count as having no flair.
  UserCard? of(String userId) {
    final known = _cards[userId];
    if (known == null || DateTime.now().difference(known.at) > fresh || _activityRanOut(known.card)) _want(userId);
    return known?.card;
  }

  /// [userId]'s card if it's been fetched, without asking for it: for
  /// looking over a list too long to fetch everyone in.
  UserCard? peek(String userId) => _cards[userId]?.card;

  /// Whether what [card] says they're playing has run out since: it's
  /// renewed every minute or so while it's on, so asked again to see.
  bool _activityRanOut(UserCard? card) {
    final until = card?.playing.firstOrNull?.until;
    return until != null && until.toInt() < DateTime.now().millisecondsSinceEpoch;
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
    if (client == null) return;
    if (_asking.contains(userId) || !_queued.add(userId)) return;
    _queue.add(userId);
    // Lists build many rows in one frame; start after it.
    scheduleMicrotask(_pump);
  }

  void _pump() {
    while (!_disposed && _asking.length < _atOnce && _queue.isNotEmpty) {
      final userId = _queue.removeFirst();
      _queued.remove(userId);
      _asking.add(userId);
      client!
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
    unawaited(_changes?.cancel());
    super.dispose();
  }
}

/// Whether two cards draw the same: only the flair (and the Live mark)
/// matters to lists.
bool _sameFlair(UserCard? a, UserCard? b) =>
    isLive(a) == isLive(b) &&
    a?.avatarDecoration == b?.avatarDecoration &&
    a?.nameplate == b?.nameplate &&
    a?.serverTag?.serverId == b?.serverTag?.serverId &&
    sameTag(a?.serverTag?.tag, b?.serverTag?.tag) &&
    a?.accentColor == b?.accentColor &&
    (a?.themeColors.join() ?? '') == (b?.themeColors.join() ?? '') &&
    a?.nameColor == b?.nameColor;

/// The side of [name] meant for [background] (light names on dark themes,
/// dark on light), or the other side when only that's set, made readable
/// there; null for no colour.
Color? nameColorOn(NameColor? name, Color background) {
  if (name == null) return null;
  final dark = background.computeLuminance() <= 0.4;
  final hex = dark ? name.onDark ?? name.onLight : name.onLight ?? name.onDark;
  final color = parseHexColor(hex);
  return color == null ? null : legible(color, background);
}

/// The colour [userId] picked for their name, readable on the chat; null
/// when they haven't picked one, before their profile has come in, or
/// while name colours are turned off.
Color? personalNameColor(BuildContext context, String userId) => chatLook(context).showsFlair(Flair.nameColors)
    ? nameColorOn(ProfileScope.maybeOf(context)?.of(userId)?.nameColor, context.colors.chat)
    : null;

/// The colour [userId] picked for their name in this server ([server]),
/// else for their profile; null as for [personalNameColor].
Color? pickedNameColor(BuildContext context, NameColor? server, String userId) =>
    chatLook(context).showsFlair(Flair.nameColors)
    ? nameColorOn(server, context.colors.chat) ?? personalNameColor(context, userId)
    : null;

/// Hands a [ProfileStore] down to the widgets that draw people's flair.
class ProfileScope extends InheritedNotifier<ProfileStore> {
  const ProfileScope({super.key, required ProfileStore store, required super.child}) : super(notifier: store);

  /// The store, rebuilding the caller as profiles come in; null outside one.
  static ProfileStore? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ProfileScope>()?.notifier;

  /// The store, without rebuilding the caller.
  static ProfileStore? read(BuildContext context) => context.getInheritedWidgetOfExactType<ProfileScope>()?.notifier;
}

/// Whether [card] says they're streaming now: the Live mark.
bool isLive(UserCard? card, {DateTime? now}) {
  final at = (now ?? DateTime.now()).millisecondsSinceEpoch;
  return card?.playing.any((p) => p.live && (p.until == null || p.until!.toInt() > at)) ?? false;
}

/// [groups] with whoever's streaming now ([live]) moved out of their group
/// into one of their own at the top, called [name]. Groups left empty go.
List<MemberGroup> liveFirst(List<MemberGroup> groups, bool Function(String userId) live, String name) {
  final streaming = [for (final g in groups) ...g.members.where((m) => live(m.userId))];
  if (streaming.isEmpty) return groups;
  return [
    MemberGroup(name: name, members: streaming),
    for (final g in groups)
      if (g.members.where((m) => !live(m.userId)).toList() case final rest when rest.isNotEmpty)
        MemberGroup(name: g.name, color: g.color, members: rest),
  ];
}
