import 'emoji_data.dart';

export 'emoji_data.dart' show allEmoji;

/// Unicode's emoji groups, in picker order.
enum EmojiGroup { smileys, people, nature, food, travel, activities, objects, symbols, flags }

/// One emoji with what it's called. Generated into `emoji_data.dart` by
/// `tool/gen_emoji.py`.
class Emoji {
  const Emoji(this.emoji, this.name, this.shortcodes, this.group, this.tags, {this.skins});

  final String emoji;

  /// Unicode's name, such as "face with tears of joy".
  final String name;

  /// Names to type between colons, Discord's (Slack's) first: `joy`, `lmao`.
  final List<String> shortcodes;
  final EmojiGroup group;

  /// Space-separated search words beyond the name and shortcodes.
  final String tags;

  /// The emoji in the five skin tones, light to dark, if it takes one.
  final List<String>? skins;

  /// The emoji in skin [tone], 1 to 5; as it is for 0, or if it takes none.
  String inTone(int tone) {
    final skins = this.skins;
    return skins != null && tone >= 1 && tone <= 5 ? skins[tone - 1] : emoji;
  }

  /// Its first shortcode between colons, with Discord's `:skin-tone-n:`
  /// after it in [tone].
  String shortcodeInTone(int tone) =>
      skins != null && tone >= 1 && tone <= 5 ? ':${shortcodes.first}::skin-tone-$tone:' : ':${shortcodes.first}:';

  @override
  String toString() => ':${shortcodes.first}: $emoji';
}

final Map<String, Emoji> _byShortcode = {
  for (final e in allEmoji)
    for (final code in e.shortcodes) code: e,
};

/// The emoji typed as `:code:`, if any.
Emoji? emojiForShortcode(String code) => _byShortcode[code.toLowerCase()];

/// Emoji whose shortcode, name or tags match [query], best first: an exact
/// shortcode, then shortcodes starting with it, then a word of a shortcode
/// or name starting with it, then tags. Ties keep Unicode's order, which
/// puts common emoji first.
List<Emoji> searchEmoji(String query, {int limit = 10}) {
  final q = query.toLowerCase().replaceAll(' ', '_');
  if (q.isEmpty) return const [];
  final ranked = <(int, int, Emoji)>[];
  for (final (i, e) in allEmoji.indexed) {
    final rank = _rank(e, q);
    if (rank != null) ranked.add((rank, i, e));
  }
  ranked.sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  return [for (final (_, _, e) in ranked.take(limit)) e];
}

int? _rank(Emoji e, String q) {
  int? best;
  void consider(int rank) {
    if (best == null || rank < best!) best = rank;
  }

  for (final code in e.shortcodes) {
    if (code == q) return 0;
    if (code.startsWith(q)) consider(1);
    if (code.split('_').skip(1).any((w) => w.startsWith(q))) consider(2);
  }
  if (best != null) return best;
  final words = q.split('_');
  bool startsAll(Iterable<String> haystack) => words.every((w) => haystack.any((h) => h.startsWith(w)));
  if (startsAll(e.name.toLowerCase().split(' '))) return 3;
  if (q.length >= 3 && startsAll(e.tags.split(' '))) return 4;
  return null;
}

/// Emoji by how they're drawn, skin tones included, without the variation
/// selector that some senders add and others don't.
final Map<String, Emoji> _byGlyph = {
  for (final e in allEmoji) ...{_bare(e.emoji): e, for (final skin in e.skins ?? const <String>[]) _bare(skin): e},
};

String _bare(String glyph) => glyph.replaceAll('️', '');

/// The emoji [glyph] is, if it's one we know, whatever its skin tone.
Emoji? emojiForGlyph(String glyph) => _byGlyph[_bare(glyph)];
