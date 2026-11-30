import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:material_ui/material_ui.dart';

import '../links.dart';
import '../theme.dart';

/// A `matrix.to` link in a message: the text it shows and what it points
/// at (`@user:server`, `!room:server` or `#alias:server`).
typedef Mention = ({String text, String target});

final _anchor = RegExp(
  r'''<a\s+[^>]*?href=(?:"([^"]*)"|'([^']*)')[^>]*>(.*?)</a>''',
  dotAll: true,
  caseSensitive: false,
);

/// A link in a message's HTML body: what it shows and where it goes.
typedef Anchor = ({String text, String href});

/// Every link in an HTML body, with tags and entities in the text undone.
List<Anchor> htmlAnchors(String? html) {
  if (html == null || !html.contains('<a')) return const [];
  return [
    for (final m in _anchor.allMatches(html))
      (text: _unescape(m[3]!.replaceAll(RegExp(r'<[^>]*>'), '')).trim(), href: _unescape(m[1] ?? m[2]!).trim()),
  ].where((a) => a.text.isNotEmpty && a.href.isNotEmpty).toList();
}

/// Mentions in a message's HTML body, which is where clients put them; the
/// plain body only has the names. Both matrix.to and `matrix:` links count,
/// but not links to a message.
List<Mention> htmlMentions(String? html) => [
  for (final a in htmlAnchors(html))
    if (MatrixLink.parse(a.href) case final link? when link.eventId == null) (text: a.text, target: link.id),
];

final _atRoom = RegExp(r'(?<![\w@#])@room(?![\w:])');

/// `@room` as a mention, when the body has it: drawn as a pill like a
/// person's.
List<Mention> roomMentions(String body) => [if (_atRoom.hasMatch(body)) (text: '@room', target: '@room')];

/// Links in the HTML body that show other text than where they go, as
/// `[text](href)` makes, when the plain body only has the text. Links to
/// people and rooms are mentions instead, but links to messages are kept.
List<Anchor> maskedLinks(String? html, String body) => [
  for (final a in htmlAnchors(html))
    if (MatrixLink.parse(a.href)?.eventId != null || MatrixLink.parse(a.href) == null)
      if (!body.contains(a.href) && body.contains(a.text)) a,
];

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

/// Links the [anchors]' text in a plain body to where the HTML body's links
/// go, so a message whose plain body lost its links still has them.
class MaskedLinkSyntax extends md.InlineSyntax {
  MaskedLinkSyntax(List<Anchor> anchors)
    : _byText = {for (final a in anchors) a.text: a.href},
      super(_pattern(anchors));

  final Map<String, String> _byText;

  static String _pattern(List<Anchor> anchors) {
    final texts = anchors.map((a) => a.text).toSet().toList()..sort((a, b) => b.length - a.length);
    return '(?<![\\w])(${texts.map(RegExp.escape).join('|')})(?![\\w])';
  }

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final href = _byText[match[1]!];
    if (href == null) return false;
    parser.addNode(md.Element.text('a', match[1]!)..attributes['href'] = href);
    return true;
  }
}

/// Draws `mention` elements as Discord's tinted `@name` / `#channel` pills,
/// naming people and channels as we know them now; tapping one opens it.
class MentionBuilder extends MarkdownElementBuilder {
  MentionBuilder({required this.colors, this.userName, this.roomName, this.onTap});

  final MiscordColors colors;
  final String? Function(String userId)? userName;
  final String? Function(String roomId)? roomName;

  /// Gets the user ID, room ID or alias a pill is for.
  final ValueChanged<String>? onTap;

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
    final onTap = this.onTap;
    // A span, not a widget around one, so the pill stays in its line.
    return Text.rich(
      TextSpan(
        text: label(target, element.textContent),
        recognizer: onTap == null || target.isEmpty || target == '@room'
            ? null
            : (TapGestureRecognizer()..onTap = () => onTap(target)),
        style: (parentStyle ?? const TextStyle()).copyWith(
          color: Color.lerp(colors.accent, colors.text, 0.55),
          backgroundColor: colors.accent.withValues(alpha: 0.28),
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
