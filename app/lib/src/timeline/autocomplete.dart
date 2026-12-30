import 'package:material_ui/material_ui.dart';

import '../channel_symbols.dart';
import '../profiles.dart';
import '../emoji.dart';
import '../rust/api/bot_commands.dart';
import '../rust/api/timeline_types.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/emoji_picker.dart';
import 'emotes.dart';
import '../widgets/roles.dart';
import '../l10n.dart';

/// What the word being typed asks for.
enum TriggerKind { user, channel, emoji, command }

/// A `@`, `#` or `:` word ending at the cursor, from [start] (the trigger
/// character) to the cursor.
class Trigger {
  const Trigger(this.kind, this.start, this.query);

  final TriggerKind kind;
  final int start;
  final String query;

  @override
  bool operator ==(Object other) =>
      other is Trigger && other.kind == kind && other.start == start && other.query == query;

  @override
  int get hashCode => Object.hash(kind, start, query);
}

final _triggerPattern = RegExp(r'(?:^|[\s(])([@#:])([^\s@#:]*)$');

/// The trigger the cursor is in, if any. `:` needs two characters first,
/// so times like 10:30 and smileys like :) don't open the emoji list.
Trigger? findTrigger(String text, int cursor) {
  if (cursor < 0 || cursor > text.length) return null;
  // A command: the message's first word, starting with "/".
  if (RegExp(r'^/(\w*)$').firstMatch(text.substring(0, cursor)) case final command?) {
    return Trigger(TriggerKind.command, 0, command.group(1)!);
  }
  final match = _triggerPattern.firstMatch(text.substring(0, cursor));
  if (match == null) return null;
  final query = match.group(2)!;
  final start = cursor - query.length - 1;
  return switch (match.group(1)) {
    '@' => Trigger(TriggerKind.user, start, query),
    '#' => Trigger(TriggerKind.channel, start, query),
    ':' when query.length >= 2 && RegExp(r'^[\w+-]+$').hasMatch(query) => Trigger(TriggerKind.emoji, start, query),
    _ => null,
  };
}

sealed class Suggestion {
  const Suggestion();
}

class UserSuggestion extends Suggestion {
  const UserSuggestion(this.member);
  final Member member;
}

class ChannelSuggestion extends Suggestion {
  const ChannelSuggestion(this.channel);
  final Channel channel;
}

class EmojiSuggestion extends Suggestion {
  const EmojiSuggestion(this.emoji);
  final Emoji emoji;
}

/// A role, whose members a mention notifies.
class RoleSuggestion extends Suggestion {
  const RoleSuggestion(this.role);
  final ServerRole role;
}

/// `@room`, which notifies everyone in the room: Discord's `@everyone`.
class RoomMentionSuggestion extends Suggestion {
  const RoomMentionSuggestion();
}

/// A command the message can start with, carried out as it's sent.
class CommandSuggestion extends Suggestion {
  const CommandSuggestion(this.name, this.usage, this.description, {this.bot});
  final String name;
  final String usage;
  final String description;

  /// A bot's command, rather than one of ours.
  final BotCommandInfo? bot;
}

/// What `/` suggests for the commands of the bots in a room (MSC4332),
/// each said to be whose: [nameOf] a bot's name. Where two bots have a
/// command of one name, each is `/name@bot`, which the core tells apart.
List<CommandSuggestion> botSuggestions(List<BotCommandInfo> found, {String Function(String userId)? nameOf}) {
  final counts = <String, int>{};
  for (final c in found) {
    counts[c.name] = (counts[c.name] ?? 0) + 1;
  }
  return [
    for (final c in found)
      () {
        final bot = nameOf?.call(c.bot) ?? c.bot;
        final shared = (counts[c.name] ?? 0) > 1;
        final local = c.bot.startsWith('@') ? c.bot.substring(1).split(':').first : c.bot;
        final name = shared ? '${c.name}@$local' : c.name;
        final usage = shared ? '/$name${c.usage.substring(1 + c.name.length)}' : c.usage;
        return CommandSuggestion(name, usage, c.description.isEmpty ? bot : '${c.description} · $bot', bot: c);
      }(),
  ];
}

/// The commands the core carries out, as on Discord and IRC.
List<CommandSuggestion> get commands => [
  CommandSuggestion('me', '/me action', words.sayWhatYoureDoingSamWaves),
  CommandSuggestion('shrug', '/shrug message', words.addsText('¯\\_(ツ)_/¯')),
  CommandSuggestion('tableflip', '/tableflip message', words.addsText('(╯°□°)╯︵ ┻━┻')),
  CommandSuggestion('unflip', '/unflip message', words.addsText('┬─┬ノ( º _ ºノ)')),
  CommandSuggestion('spoiler', '/spoiler message', words.hidesTheWholeMessageUntilIts),
  CommandSuggestion('tts', '/tts message', words.readsItAloudToThose),
  CommandSuggestion('confetti', '/confetti message', words.sendsItWithConfetti),
  CommandSuggestion('fireworks', '/fireworks message', words.sendsItWithFireworks),
  CommandSuggestion('hearts', '/hearts message', words.sendsItWithLove),
  CommandSuggestion('snowfall', '/snowfall message', words.sendsItWithSnowFalling),
  CommandSuggestion('rainfall', '/rainfall message', words.sendsItWithRainFalling),
  CommandSuggestion('spaceinvaders', '/spaceinvaders message', words.sendsItWithSpaceInvaders),
];

/// What a picked role mention links to, before the role's ID; the core
/// makes it a mention of the role's members.
const roleLink = 'miscord-role:';

/// The words that bring up [RoomMentionSuggestion]: Matrix's and Discord's.
const _roomMentionWords = ['room', 'everyone', 'here'];

/// A custom emoji from one of the room's packs.
class CustomEmojiSuggestion extends Suggestion {
  const CustomEmojiSuggestion(this.image);
  final PackImage image;
}

const maxSuggestions = 8;

/// How well [name] matches [q] (lower case): 0 starts with it, 1 has a word
/// starting with it, 2 contains it, null no match.
int? _matchRank(String name, String q) {
  final n = name.toLowerCase();
  if (n.startsWith(q)) return 0;
  if (n.split(RegExp(r'[\s_.\-]+')).any((w) => w.startsWith(q))) return 1;
  if (n.contains(q)) return 2;
  return null;
}

List<Suggestion> suggestionsFor(
  Trigger trigger, {
  List<Member> members = const [],
  List<Channel> channels = const [],
  List<PackImage> emoticons = const [],
  List<ServerRole> roles = const [],
  bool canMentionRoom = false,
  List<CommandSuggestion> botCommands = const [],
}) {
  final q = trigger.query.toLowerCase();
  switch (trigger.kind) {
    case TriggerKind.command:
      // Ours first, then the bots'.
      return [
        for (final c in [...commands, ...botCommands])
          if (c.name.toLowerCase().startsWith(q)) c,
      ];
    case TriggerKind.emoji:
      // The room's own emoji first, as Discord lists server emoji.
      final ranked = <(int, PackImage)>[];
      for (final i in emoticons) {
        final rank = _matchRank(i.shortcode, q);
        if (rank != null) ranked.add((rank, i));
      }
      final custom = [for (final i in _best(ranked)) CustomEmojiSuggestion(i)];
      return [...custom, for (final e in searchEmoji(q, limit: maxSuggestions - custom.length)) EmojiSuggestion(e)];
    case TriggerKind.user:
      final ranked = <(int, Member)>[];
      for (final m in members) {
        final localpart = displayName(m.userId, null);
        final rank = [
          _matchRank(m.name, q),
          _matchRank(localpart, q),
        ].nonNulls.fold<int?>(null, (a, b) => a == null || b < a ? b : a);
        if (rank != null) ranked.add((rank, m));
      }
      final room = canMentionRoom && _roomMentionWords.any((w) => w.startsWith(q));
      final rankedRoles = <(int, ServerRole)>[
        for (final r in roles)
          if (_matchRank(r.name, q) case final rank?) (rank, r),
      ];
      final matchedRoles = [for (final r in _best(rankedRoles).take(3)) RoleSuggestion(r)];
      final left = maxSuggestions - matchedRoles.length - (room ? 1 : 0);
      return [
        if (room) const RoomMentionSuggestion(),
        ...matchedRoles,
        for (final m in _best(ranked).take(left)) UserSuggestion(m),
      ];
    case TriggerKind.channel:
      final ranked = <(int, Channel)>[];
      for (final ch in channels) {
        final rank = _matchRank(ch.name ?? '', q);
        if (rank != null) ranked.add((rank, ch));
      }
      return [for (final ch in _best(ranked)) ChannelSuggestion(ch)];
  }
}

/// The best-ranked items, keeping the given order (members by role,
/// channels as listed) within a rank.
List<T> _best<T>(List<(int, T)> ranked) {
  final indexed = [for (final (i, (rank, item)) in ranked.indexed) (rank, i, item)];
  indexed.sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  return [for (final (_, _, item) in indexed.take(maxSuggestions)) item];
}

/// A person or channel picked from the list, which goes out as a link when
/// [text] is still in the message.
class PickedMention {
  const PickedMention(this.text, this.href);

  /// As shown in the box: `@Mira` or `#general`.
  final String text;
  final String href;

  factory PickedMention.user(Member m) => PickedMention('@${m.name}', 'https://matrix.to/#/${m.userId}');

  factory PickedMention.role(ServerRole r) => PickedMention('@${r.name}', '$roleLink${r.id}');

  factory PickedMention.channel(Channel ch) {
    final via = ch.via.take(3).map((s) => 'via=${Uri.encodeQueryComponent(s)}').join('&');
    return PickedMention('#${ch.name ?? ch.roomId}', 'https://matrix.to/#/${ch.roomId}${via.isEmpty ? '' : '?$via'}');
  }
}

/// The popup list over the message box.
class SuggestionList extends StatelessWidget {
  const SuggestionList({
    super.key,
    required this.trigger,
    required this.suggestions,
    required this.selected,
    required this.onPick,
    required this.onHover,
  });

  final Trigger trigger;
  final List<Suggestion> suggestions;
  final int selected;
  final ValueChanged<Suggestion> onPick;
  final ValueChanged<int> onHover;

  String get _title => switch (trigger.kind) {
    TriggerKind.user => words.members,
    TriggerKind.channel => words.channels,
    TriggerKind.emoji => words.emojiMatching(trigger.query),
    TriggerKind.command => words.commands,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.panel,
      elevation: 3,
      shadowColor: Colors.black38,
      shape: context.shapes.control(),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: ShapeDecoration(
          shape: context.shapes.control().copyWith(side: BorderSide(color: c.border)),
        ),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
              child: Text(
                _title.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.textMuted, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.3),
              ),
            ),
            for (final (i, s) in suggestions.indexed)
              MouseRegion(
                onEnter: (_) => onHover(i),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onPick(s),
                  child: Container(
                    height: 36,
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: ShapeDecoration(
                      color: i == selected ? c.selected : null,
                      shape: context.shapes.control(4),
                    ),
                    child: _SuggestionRow(suggestion: s),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({required this.suggestion});

  final Suggestion suggestion;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final main = TextStyle(color: c.text, fontSize: 15, fontWeight: FontWeight.w500);
    final faint = TextStyle(color: c.textFaint, fontSize: 13);
    final (leading, title, detail) = switch (suggestion) {
      UserSuggestion(:final member) => (
        Avatar(userId: member.userId, name: member.name, mxc: member.avatarUrl, size: 24),
        Text(
          member.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: main.copyWith(
            color: member.role == null
                ? pickedNameColor(context, member.nameColor, member.userId)
                : roleColor(context, member.role!),
          ),
        ),
        member.userId,
      ),
      ChannelSuggestion(:final channel) => (
        Icon(channelGlyph(channel.kind, null), size: 20, color: c.textFaint),
        Text(channel.name ?? channel.roomId, maxLines: 1, overflow: TextOverflow.ellipsis, style: main),
        channel.topic?.replaceAll('\n', ' ') ?? '',
      ),
      EmojiSuggestion(:final emoji) => (
        SizedBox(width: 24, child: Center(child: EmojiGlyph(emoji.inTone(emojiSkinTone.value), size: 20))),
        Text(':${emoji.shortcodes.first}:', maxLines: 1, overflow: TextOverflow.ellipsis, style: main),
        emoji.name,
      ),
      RoleSuggestion(:final role) => (
        Icon(Icons.shield_rounded, size: 20, color: parseHexColor(role.color) ?? c.textFaint),
        Text(
          '@${role.name}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: main.copyWith(color: parseHexColor(role.color)),
        ),
        role.members.length == 1
            ? context.l.notifyThe1PersonWithThis
            : context.l.notifyThePeopleWithThisRole(role.members.length),
      ),
      RoomMentionSuggestion() => (
        Icon(Icons.campaign_rounded, size: 20, color: c.textFaint),
        Text('@room', style: main),
        context.l.notifyEveryoneInThisRoom,
      ),
      CommandSuggestion(:final usage, :final description) => (
        Icon(Icons.terminal_rounded, size: 20, color: c.textFaint),
        Text(usage, style: main),
        description,
      ),
      CustomEmojiSuggestion(:final image) => (
        EmoteImage(url: image.url, alt: ':${image.shortcode}:', size: 22),
        Text(':${image.shortcode}:', maxLines: 1, overflow: TextOverflow.ellipsis, style: main),
        image.body ?? '',
      ),
    };
    return Row(
      children: [
        SizedBox(width: 24, child: Center(child: leading)),
        const SizedBox(width: 10),
        Flexible(flex: 0, child: title),
        const SizedBox(width: 10),
        Expanded(
          child: Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: faint),
        ),
      ],
    );
  }
}
