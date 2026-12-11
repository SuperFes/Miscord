import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../appearance.dart' show chatLook;
import '../message_header.dart' show Flair;
import '../profiles.dart';
import '../rust/api/types.dart';
import '../screens/profile_editor.dart' show ThemeColorsPicker;
import '../theme.dart';
import '../themes.dart' show contrast;
import 'avatar.dart';

/// One of the built-in badges a server's tag may carry.
class TagBadge {
  const TagBadge(this.id, this.name, this.icon);

  /// What's saved in the tag's `badge`.
  final String id;
  final String name;
  final IconData icon;
}

const tagBadges = [
  TagBadge('star', 'Star', Icons.star_rounded),
  TagBadge('heart', 'Heart', Icons.favorite_rounded),
  TagBadge('flame', 'Flame', Icons.local_fire_department_rounded),
  TagBadge('bolt', 'Bolt', Icons.bolt_rounded),
  TagBadge('leaf', 'Leaf', Icons.eco_rounded),
  TagBadge('moon', 'Moon', Icons.dark_mode_rounded),
  TagBadge('gem', 'Gem', Icons.diamond_rounded),
  TagBadge('paw', 'Paw', Icons.pets_rounded),
  TagBadge('music', 'Music', Icons.music_note_rounded),
  TagBadge('game', 'Controller', Icons.sports_esports_rounded),
  TagBadge('code', 'Code', Icons.code_rounded),
  TagBadge('rocket', 'Rocket', Icons.rocket_launch_rounded),
];

TagBadge? tagBadgeById(String? id) => tagBadges.where((b) => b.id == id).firstOrNull;

/// The longest tag, as the core allows.
const tagMax = 4;

/// Whether two tags draw the same.
bool sameTag(ServerTag? a, ServerTag? b) =>
    a?.text == b?.text && a?.badge == b?.badge && (a?.colors.join() ?? '') == (b?.colors.join() ?? '');

/// A server's tag as a small pill: its badge and letters on its colours,
/// or the app's accent when it has none.
class ServerTagChip extends StatelessWidget {
  const ServerTagChip({super.key, required this.tag, this.size = 11, this.tooltip});

  final ServerTag tag;

  /// The letters' size; the pill grows with it.
  final double size;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final colors = [...tag.colors.map(parseHexColor).nonNulls];
    final shown = colors.length == 2 ? colors : [c.accent, c.accent];
    final middle = Color.lerp(shown.first, shown.last, 0.5)!;
    final ink = contrast(Colors.white, middle) >= contrast(Colors.black, middle) ? Colors.white : Colors.black;
    final badge = tagBadgeById(tag.badge);
    final chip = Container(
      padding: EdgeInsets.symmetric(horizontal: size * 0.4, vertical: size * 0.12),
      decoration: ShapeDecoration(
        gradient: LinearGradient(colors: shown),
        shape: context.shapes.control(size * 0.35),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (badge != null) ...[Icon(badge.icon, size: size * 1.1, color: ink), SizedBox(width: size * 0.2)],
          Text(
            tag.text,
            maxLines: 1,
            style: TextStyle(color: ink, fontSize: size, height: 1.25, fontWeight: FontWeight.w800, letterSpacing: 0.3),
          ),
        ],
      ),
    );
    final message = tooltip;
    return message == null ? chip : Tooltip(message: message, child: chip);
  }
}

/// Whether [userId] is someone on Discord, speaking here through the
/// Discord bridge (its people are `@discord_<their Discord ID>`).
bool isDiscordGhost(String userId) => _discordGhost.hasMatch(userId);

final _discordGhost = RegExp(r'^@discord_\d+:');

/// Beside the name of someone speaking from Discord, so they aren't taken
/// for someone here with the same name.
class DiscordTag extends StatelessWidget {
  const DiscordTag({super.key, this.size = 11});

  /// The letters' size; the pill grows with it.
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: 'On Discord, speaking here through the bridge',
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: size * 0.4, vertical: size * 0.12),
        decoration: ShapeDecoration(
          color: c.textMuted.withValues(alpha: 0.18),
          shape: context.shapes.control(size * 0.35),
        ),
        child: Text(
          'DISCORD',
          maxLines: 1,
          style: TextStyle(
            color: c.textMuted,
            fontSize: size * 0.9,
            height: 1.25 / 0.9,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.4,
          ),
        ),
      ),
    );
  }
}

/// The server tag [userId] wears, once their profile has come in; nothing
/// when they wear none. Someone on Discord gets [DiscordTag] instead.
class FlairTag extends StatelessWidget {
  const FlairTag({
    super.key,
    required this.userId,
    this.size = 11,
    this.leading = 6,
    this.ghost = true,
    this.worn = true,
  });

  final String userId;
  final double size;

  /// Space before the chip, when there is one.
  final double leading;

  /// Shows the mark of someone brought over from Discord.
  final bool ghost;

  /// Shows the server tag they wear, unless that flair is turned off.
  final bool worn;

  /// The server tag [userId] wears, as shown here: none while server tags
  /// are turned off.
  static WornTag? wornBy(BuildContext context, String userId) =>
      chatLook(context).showsFlair(Flair.serverTags) ? ProfileScope.maybeOf(context)?.of(userId)?.serverTag : null;

  @override
  Widget build(BuildContext context) {
    if (isDiscordGhost(userId)) {
      if (!ghost) return const SizedBox.shrink();
      return Padding(
        padding: EdgeInsets.only(left: leading),
        child: DiscordTag(size: size),
      );
    }
    final worn = this.worn ? wornBy(context, userId) : null;
    if (worn == null) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(left: leading),
      child: ServerTagChip(tag: worn.tag, size: size, tooltip: 'Server tag'),
    );
  }
}

/// Letters and digits only, as tags allow.
final _tagLetters = FilteringTextInputFormatter.allow(RegExp(r'[\p{L}\p{N}]', unicode: true));

/// A server's tag being made or changed: its letters, a badge and two
/// colours, with how it looks beside a name.
class ServerTagEditor extends StatelessWidget {
  const ServerTagEditor({
    super.key,
    required this.enabled,
    required this.text,
    required this.badge,
    required this.colors,
    required this.onBadge,
    required this.onColors,
    required this.sampleName,
    this.onTextChanged,
  });

  final bool enabled;
  final TextEditingController text;
  final String? badge;
  final List<String> colors;
  final ValueChanged<String?> onBadge;
  final ValueChanged<List<String>> onColors;
  final ValueChanged<String>? onTextChanged;

  /// Whose name the preview shows the tag beside.
  final String sampleName;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget badgeTile(TagBadge? b) {
      final selected = badge == b?.id;
      return Tooltip(
        message: b?.name ?? 'No badge',
        child: InkWell(
          onTap: enabled ? () => onBadge(b?.id) : null,
          customBorder: context.shapes.control(8),
          child: Container(
            width: 36,
            height: 36,
            decoration: ShapeDecoration(
              color: selected ? c.selected : c.sidebar,
              shape: context.shapes
                  .control(8)
                  .copyWith(
                    side: BorderSide(color: selected ? c.accent : c.border, width: selected ? 2 : 1),
                  ),
            ),
            child: Icon(b?.icon ?? Icons.block_rounded, size: 18, color: b == null ? c.textFaint : c.text),
          ),
        ),
      );
    }

    final letters = text.text.trim();
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 140,
                child: TextField(
                  controller: text,
                  enabled: enabled,
                  maxLength: tagMax,
                  inputFormatters: [_tagLetters],
                  textCapitalization: TextCapitalization.characters,
                  onChanged: onTextChanged,
                  decoration: InputDecoration(
                    hintText: 'TAG',
                    counterText: '',
                    isDense: true,
                    filled: true,
                    fillColor: c.sidebar,
                    border: ShapeInputBorder(context.shapes.field()),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              // How it looks beside a name in chat.
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: ShapeDecoration(color: c.chat, shape: context.shapes.control()),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          sampleName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.text, fontWeight: FontWeight.w600, fontSize: 15),
                        ),
                      ),
                      const SizedBox(width: 6),
                      if (letters.isEmpty)
                        Text('no tag', style: TextStyle(color: c.textFaint, fontSize: 12))
                      else
                        ServerTagChip(
                          tag: ServerTag(text: letters, badge: badge, colors: colors),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [badgeTile(null), for (final b in tagBadges) badgeTile(b)]),
          const SizedBox(height: 12),
          ThemeColorsPicker(
            enabled: enabled,
            value: colors,
            onChanged: onColors,
            across: true,
            noneLabel: 'App accent',
          ),
        ],
      ),
    );
  }
}

/// Which server's tag to wear, or none, from the servers that have one.
class WornTagPicker extends StatelessWidget {
  const WornTagPicker({
    super.key,
    required this.tags,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final List<WearableTag> tags;

  /// The server whose tag is picked; null for none.
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (tags.isEmpty) {
      return Text(
        'None of your servers has a tag yet. A server\'s admins can make one in its settings.',
        style: TextStyle(color: c.textMuted, fontSize: 13),
      );
    }
    Widget tile(WearableTag? t) {
      final selected = value == t?.serverId;
      return InkWell(
        onTap: enabled ? () => onChanged(t?.serverId) : null,
        customBorder: context.shapes.control(8),
        child: Container(
          width: 112,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: ShapeDecoration(
            color: selected ? c.selected : c.sidebar,
            shape: context.shapes
                .control(8)
                .copyWith(
                  side: BorderSide(color: selected ? c.accent : c.border, width: selected ? 2 : 1),
                ),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 22,
                child: Center(
                  child: t == null
                      ? Icon(Icons.block_rounded, size: 18, color: c.textFaint)
                      : ServerTagChip(tag: t.tag, size: 12),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                t == null ? 'None' : t.serverName ?? 'A server',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: selected ? c.text : c.textMuted, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Wrap(spacing: 8, runSpacing: 8, children: [tile(null), for (final t in tags) tile(t)]),
    );
  }
}
