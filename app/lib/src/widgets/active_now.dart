/// Active now, as Discord's Friends page has it: what friends are playing
/// or listening to, from their profiles' rich presence (MSC4544), and the
/// voice channels they're in.
library;

import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../presence.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../voice.dart';
import 'friends_view.dart' show FriendRow;
import 'playing_now.dart';
import '../l10n.dart';

/// One friend who's up to something.
typedef ActiveFriend = ({FriendRow friend, List<PlayingNow> playing, String? voiceRoom});

/// Who of [friends] is up to something: playing, listening, or in a call
/// ([calls], each room's people).
List<ActiveFriend> activeFriends(
  List<FriendRow> friends,
  Map<String, UserCard> cards,
  Map<String, List<String>> calls,
) => [
  for (final f in friends)
    if ((
          friend: f,
          playing: cards[f.userId]?.playing ?? const <PlayingNow>[],
          voiceRoom: calls.entries.where((c) => c.value.contains(f.userId)).firstOrNull?.key,
        )
        case final a when a.playing.isNotEmpty || a.voiceRoom != null)
      a,
];

class ActiveNow extends StatefulWidget {
  const ActiveNow({
    super.key,
    required this.friends,
    required this.card,
    required this.roomName,
    this.onOpenRoom,
    this.onJoin,
    this.inline = false,
    this.every = const Duration(minutes: 1),
  });

  /// Friends, not requests.
  final List<FriendRow> friends;

  /// Someone's profile now.
  final Future<UserCard> Function(String userId) card;

  /// A voice channel's name.
  final String? Function(String roomId) roomName;
  final ValueChanged<String>? onOpenRoom;

  /// Asks a friend to join their game (a Discord application).
  final void Function(String userId, String app)? onJoin;

  /// Among other things on a narrow screen: a few cards, nothing when
  /// nobody's up to anything. Otherwise a panel of its own.
  final bool inline;

  /// How often profiles are asked again while it shows.
  final Duration every;

  @override
  State<ActiveNow> createState() => _ActiveNowState();
}

class _ActiveNowState extends State<ActiveNow> {
  static const _atOnce = 4;
  final _cards = <String, UserCard>{};
  Timer? _timer;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    unawaited(_ask());
    _timer = Timer.periodic(widget.every, (_) => _ask());
  }

  @override
  void didUpdateWidget(ActiveNow old) {
    super.didUpdateWidget(old);
    if (widget.friends.any((f) => !_cards.containsKey(f.userId))) unawaited(_ask());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _ask() async {
    if (_asking) return;
    _asking = true;
    final queue = Queue.of(widget.friends.map((f) => f.userId));
    Future<void> worker() async {
      while (queue.isNotEmpty && mounted) {
        final userId = queue.removeFirst();
        try {
          final card = await widget.card(userId);
          // Most minutes nothing's changed: nothing's built again.
          if (mounted && !_sameCard(_cards[userId], card)) setState(() => _cards[userId] = card);
        } catch (e) {
          debugPrint('active now, $userId: $e');
        }
      }
    }

    await Future.wait([for (var i = 0; i < _atOnce; i++) worker()]);
    _asking = false;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final calls = VoiceScope.maybeOf(context)?.calls ?? const <String, List<String>>{};
    final active = activeFriends(widget.friends, _cards, calls);
    final cards = [
      for (final a in active)
        _Card(
          key: ValueKey('active-${a.friend.userId}'),
          active: a,
          roomName: widget.roomName,
          onOpenRoom: widget.onOpenRoom,
          onJoin: switch (widget.onJoin) {
            final join? => (app) => join(a.friend.userId, app),
            null => null,
          },
        ),
    ];
    if (widget.inline) {
      if (cards.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title(c),
          for (final card in cards) Padding(padding: const EdgeInsets.only(bottom: 8), child: card),
          const SizedBox(height: 8),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        _title(c),
        if (cards.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(
              children: [
                Text(
                  context.l.itsQuietForNow,
                  style: TextStyle(color: c.text, fontSize: 15, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  context.l.whenAFriendPlaysAGame,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.textMuted, fontSize: 13),
                ),
              ],
            ),
          ),
        for (final card in cards) Padding(padding: const EdgeInsets.only(bottom: 10), child: card),
      ],
    );
  }

  Widget _title(MiscordColors c) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
    child: Text(
      context.l.activeNow,
      style: TextStyle(color: c.text, fontSize: 18, fontWeight: FontWeight.w800),
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({super.key, required this.active, required this.roomName, this.onOpenRoom, this.onJoin});

  final ActiveFriend active;
  final String? Function(String roomId) roomName;
  final ValueChanged<String>? onOpenRoom;
  final void Function(String app)? onJoin;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final f = active.friend;
    final first = active.playing.firstOrNull;
    final room = active.voiceRoom;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: ShapeDecoration(color: c.panel, shape: context.shapes.surface(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PresenceAvatar(userId: f.userId, name: f.name, mxc: f.avatar, size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      f.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.text, fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      first != null ? playingLine(first) : 'In ${roomName(room!) ?? 'a voice channel'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.textMuted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          for (final p in active.playing) ...[
            const SizedBox(height: 10),
            PlayingNowView(key: ValueKey('${f.userId}-${p.name}'), playing: p),
            PlayingActions(
              playing: p,
              onJoin: switch ((onJoin, p.join)) {
                (final join?, final app?) => () => join(app),
                _ => null,
              },
            ),
          ],
          if (room != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.volume_up_rounded, size: 18, color: c.online),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    roomName(room) ?? context.l.aVoiceChannel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.text, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ),
                if (onOpenRoom case final open?)
                  TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(0, 32)),
                    onPressed: () => open(room),
                    child: Text(context.l.open),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// [UserCard]'s own `==` with its lists compared by what's in them, not by
/// being the same list: a card fetched again never is.
bool _sameCard(UserCard? a, UserCard b) =>
    a != null &&
    a.userId == b.userId &&
    a.displayName == b.displayName &&
    a.avatarUrl == b.avatarUrl &&
    a.pronouns == b.pronouns &&
    a.bio == b.bio &&
    a.label == b.label &&
    a.bannerUrl == b.bannerUrl &&
    a.accentColor == b.accentColor &&
    listEquals(a.themeColors, b.themeColors) &&
    a.avatarDecoration == b.avatarDecoration &&
    a.nameplate == b.nameplate &&
    a.profileEffect == b.profileEffect &&
    a.serverTag == b.serverTag &&
    a.nameColor == b.nameColor &&
    a.status == b.status &&
    a.timeZone == b.timeZone &&
    a.utcOffsetMinutes == b.utcOffsetMinutes &&
    listEquals(a.playing, b.playing) &&
    listEquals(a.links, b.links);
