import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../appearance.dart';
import '../clock.dart';
import '../profiles.dart';
import '../rust/api/timeline_types.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../timeline/message_tile.dart';
import '../user_tags.dart';
import '../l10n.dart';

const _robin = '@robin:example.org';
const _ash = '@ash:example.org';

/// A few made-up messages, laid out as the chat settings have them, or as
/// [look] would. The people in it have something for each piece of the
/// header: pronouns, a server tag, a role, a status and a tag of yours.
class ChatPreview extends StatefulWidget {
  const ChatPreview({super.key, this.look});

  /// Settings not chosen yet, to show instead of the ones in use.
  final AppearanceSettings? look;

  @override
  State<ChatPreview> createState() => _ChatPreviewState();
}

class _ChatPreviewState extends State<ChatPreview> {
  static const _moderator = MemberRole(name: 'Moderator', color: '#3ba55c', rank: 50);

  static final _actions = MessageActions(
    onReact: (_, _) {},
    onReply: (_) {},
    onEdit: (_) {},
    onDelete: (_) {},
    onNeedReply: (_) {},
    roomName: (_) => null,
    memberOf: (userId) => switch (userId) {
      _robin => const Member(userId: _robin, name: 'Robin', role: _moderator),
      _ => null,
    },
  );

  final _profiles = ProfileStore.fixed([
    UserCard(
      links: const [],
      playing: [],
      userId: _robin,
      displayName: 'Robin',
      pronouns: 'they/them',
      themeColors: [],
      serverTag: WornTag(
        serverId: '!games:example.org',
        tag: ServerTag(text: 'GG', badge: 'game', colors: ['#5865f2', '#eb459e']),
      ),
    ),
    UserCard(links: const [], playing: [], userId: _ash, displayName: 'Ash', pronouns: 'she/her', themeColors: []),
  ]);

  final _tags = UserTagStore(
    Stream.value(
      UserTagsView(
        people: [
          PersonTags(
            userId: _ash,
            tags: [UserTag(label: words.bringsSnacks, color: '#fee75c')],
          ),
        ],
        locked: false,
      ),
    ),
    (_, _) async {},
  );

  @override
  void dispose() {
    _profiles.dispose();
    _tags.dispose();
    super.dispose();
  }

  EventEntry _message(
    String id,
    String sender,
    String name,
    String body,
    int minutesAgo, {
    UserStatus? status,
    SenderTime? localTime,
    List<PlayingNow> playing = const [],
  }) => EventEntry(
    id: ItemId.event(id),
    sender: sender,
    senderName: name,
    timestampMs: BigInt.from(clock().subtract(Duration(minutes: minutesAgo)).millisecondsSinceEpoch),
    isOwn: false,
    viewOnce: false,
    editable: false,
    canReply: false,
    highlighted: false,
    content: EntryContent.text(body: body, emote: false, notice: false, edited: false, emojiOnly: false),
    reactions: const [],
    sendState: const SendState.sent(),
    readBy: const [],
    playing: playing,
    status: status,
    localTime: localTime,
  );

  /// Somewhere that isn't here, so the piece has something to show.
  static SenderTime get _elsewhere => clock().timeZoneOffset.inMinutes == 345
      ? const SenderTime(offsetMinutes: -360, zone: 'America/Chicago')
      : const SenderTime(offsetMinutes: 345, zone: 'Asia/Kathmandu');

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final messages = [
      (
        _message(
          'a',
          _robin,
          'Robin',
          context.l.isAnyoneUpForAGame,
          3,
          status: UserStatus(emoji: '🎮', text: context.l.lookingForAGroup),
          localTime: _elsewhere,
        ),
        false,
      ),
      (_message('b', _robin, 'Robin', context.l.thinkingAroundEight, 2), true),
      (
        _message(
          'c',
          _ash,
          'Ash',
          context.l.countMeInIllBringSnacks,
          1,
          playing: [PlayingNow(game: false, live: false, name: words.snackAttack, artist: context.l.theCrunch)],
        ),
        false,
      ),
    ];
    Widget preview = Container(
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.only(bottom: 12),
      decoration: ShapeDecoration(
        color: c.chat,
        shape: context.shapes.surface(8).copyWith(side: BorderSide(color: c.border)),
      ),
      child: IgnorePointer(
        child: ProfileScope(
          store: _profiles,
          child: UserTagScope(
            store: _tags,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (event, grouped) in messages)
                  MessageTile(event: event, grouped: grouped, actions: _actions, menu: false),
              ],
            ),
          ),
        ),
      ),
    );
    if (widget.look case final look?) preview = ChatLookOverride(look: look, child: preview);
    return preview;
  }
}
