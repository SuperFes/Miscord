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

String _unescape(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&amp;', '&');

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
