import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// A `matrix.to` link in a message: the text it shows and what it points
/// at (`@user:server`, `!room:server` or `#alias:server`).
typedef Mention = ({String text, String target});

final _anchor = RegExp(r'''<a\s+[^>]*href=["']https://matrix\.to/#/([^"'?]+)[^"']*["'][^>]*>(.*?)</a>''', dotAll: true);

/// Mentions in a message's HTML body, which is where clients put them; the
/// plain body only has the names.
List<Mention> htmlMentions(String? html) {
  if (html == null || !html.contains('matrix.to')) return const [];
  return [
    for (final m in _anchor.allMatches(html))
      (text: _unescape(m[2]!.replaceAll(RegExp(r'<[^>]*>'), '')).trim(), target: Uri.decodeComponent(m[1]!)),
  ].where((m) => m.text.isNotEmpty).toList();
}

String _unescape(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&amp;', '&');

/// Finds the [mentions]' names in a plain body, with or without a leading
/// `@`, and marks them as `mention` elements for [MentionBuilder].
class MentionSyntax extends md.InlineSyntax {
  MentionSyntax(List<Mention> mentions)
    : _byText = {for (final m in mentions) m.text.toLowerCase(): m.target},
      super(_pattern(mentions), caseSensitive: false);

  final Map<String, String> _byText;

  static String _pattern(List<Mention> mentions) {
    final texts = mentions.map((m) => m.text).toSet().toList()..sort((a, b) => b.length - a.length);
    return '(?<![\\w@#])@?(${texts.map(RegExp.escape).join('|')})(?![\\w])';
  }

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final target = _byText[match[1]!.toLowerCase()];
    if (target == null) return false;
    parser.addNode(md.Element.text('mention', match[1]!)..attributes['target'] = target);
    return true;
  }
}

/// Draws `mention` elements as Discord's tinted `@name` / `#channel` pills,
/// naming people and channels as we know them now.
class MentionBuilder extends MarkdownElementBuilder {
  MentionBuilder({required this.colors, this.userName, this.roomName});

  final MiscordColors colors;
  final String? Function(String userId)? userName;
  final String? Function(String roomId)? roomName;

  /// What a mention of [target] shows, given the link [text].
  String label(String target, String text) {
    if (target.startsWith('@')) {
      return '@${userName?.call(target) ?? (text.startsWith('@') ? text.substring(1) : text)}';
    }
    final name = roomName?.call(target);
    return '#${name ?? (text.startsWith('#') ? text.substring(1) : text)}';
  }

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final target = element.attributes['target'] ?? '';
    return Text.rich(
      TextSpan(
        text: label(target, element.textContent),
        style: (parentStyle ?? const TextStyle()).copyWith(
          color: Color.lerp(colors.accent, Colors.white, 0.55),
          backgroundColor: colors.accent.withValues(alpha: 0.28),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
