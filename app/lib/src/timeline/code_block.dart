import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:highlight/highlight.dart' show Node, highlight;
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

/// Draws code blocks (`pre`) with their code coloured by its language, the
/// one named after the opening fence (```` ```rust ````). Without one, or
/// with one it doesn't know, the code is plain, as on Discord.
class CodeBlockBuilder extends MarkdownElementBuilder {
  CodeBlockBuilder({required this.style, required this.padding, required this.selectable});

  /// The code's own style: its font, size and background.
  final TextStyle style;
  final EdgeInsets padding;

  /// Whether the code can be selected, as the rest of the message can.
  final bool selectable;

  @override
  bool isBlockElement() => true;

  @override
  Widget? visitText(md.Text text, TextStyle? preferredStyle) => null;

  @override
  Widget visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final code = element.children?.whereType<md.Element>().firstOrNull;
    final language = code?.attributes['class']?.replaceFirst('language-', '');
    final text = element.textContent.replaceFirst(RegExp(r'\n$'), '');
    final palette = codePalette(context);
    final span = TextSpan(style: style, children: highlightCode(text, language, palette));
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      child: selectable ? SelectableText.rich(span) : Text.rich(span),
    );
  }
}

/// The colours code is drawn in, for the theme's brightness.
Map<String, Color> codePalette(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? _dark : _light;

/// [code] as spans coloured by [language] from [palette], or as it is when
/// there's no language or it isn't known.
List<TextSpan> highlightCode(String code, String? language, Map<String, Color> palette) {
  // An unknown language comes back as plain text.
  if (language == null || language.isEmpty) {
    return [TextSpan(text: code)];
  }
  try {
    final nodes = highlight.parse(code, language: _alias(language)).nodes ?? const [];
    return [for (final n in nodes) _span(n, palette)];
  } catch (_) {
    return [TextSpan(text: code)];
  }
}

/// Names people write after the fence that the grammars go by otherwise.
String _alias(String language) => switch (language.toLowerCase()) {
  'rs' => 'rust',
  'py' => 'python',
  'js' || 'jsx' => 'javascript',
  'ts' || 'tsx' => 'typescript',
  'sh' || 'shell' || 'zsh' => 'bash',
  'kt' => 'kotlin',
  'yml' => 'yaml',
  'c++' || 'cc' || 'hpp' => 'cpp',
  'cs' || 'c#' => 'cs',
  'md' => 'markdown',
  'html' || 'svg' => 'xml',
  final other => other,
};

TextSpan _span(Node node, Map<String, Color> palette) {
  final color = node.className == null ? null : palette[node.className!.split(' ').first];
  final style = switch (node.className) {
    'comment' || 'quote' => TextStyle(color: color, fontStyle: FontStyle.italic),
    _ when color != null => TextStyle(color: color),
    _ => null,
  };
  if (node.value != null) return TextSpan(text: node.value, style: style);
  return TextSpan(style: style, children: [for (final c in node.children ?? const <Node>[]) _span(c, palette)]);
}

// One Dark and One Light's colours, by highlight.js class.
const _dark = <String, Color>{
  'keyword': Color(0xFFC678DD),
  'built_in': Color(0xFFE6C07B),
  'type': Color(0xFFE6C07B),
  'class': Color(0xFFE6C07B),
  'literal': Color(0xFF56B6C2),
  'number': Color(0xFFD19A66),
  'string': Color(0xFF98C379),
  'regexp': Color(0xFF98C379),
  'symbol': Color(0xFF61AEEE),
  'title': Color(0xFF61AEEE),
  'function': Color(0xFF61AEEE),
  'params': Color(0xFFABB2BF),
  'comment': Color(0xFF7F848E),
  'quote': Color(0xFF7F848E),
  'meta': Color(0xFF61AEEE),
  'attr': Color(0xFFD19A66),
  'attribute': Color(0xFF98C379),
  'variable': Color(0xFFE06C75),
  'template-variable': Color(0xFFE06C75),
  'tag': Color(0xFFE06C75),
  'name': Color(0xFFE06C75),
  'selector-tag': Color(0xFFE06C75),
  'selector-class': Color(0xFFD19A66),
  'selector-id': Color(0xFF61AEEE),
  'addition': Color(0xFF98C379),
  'deletion': Color(0xFFE06C75),
  'section': Color(0xFFE06C75),
  'bullet': Color(0xFF61AEEE),
  'link': Color(0xFF61AEEE),
};

const _light = <String, Color>{
  'keyword': Color(0xFFA626A4),
  'built_in': Color(0xFFC18401),
  'type': Color(0xFFC18401),
  'class': Color(0xFFC18401),
  'literal': Color(0xFF0184BB),
  'number': Color(0xFF986801),
  'string': Color(0xFF50A14F),
  'regexp': Color(0xFF50A14F),
  'symbol': Color(0xFF4078F2),
  'title': Color(0xFF4078F2),
  'function': Color(0xFF4078F2),
  'comment': Color(0xFFA0A1A7),
  'quote': Color(0xFFA0A1A7),
  'meta': Color(0xFF4078F2),
  'attr': Color(0xFF986801),
  'attribute': Color(0xFF50A14F),
  'variable': Color(0xFFE45649),
  'template-variable': Color(0xFFE45649),
  'tag': Color(0xFFE45649),
  'name': Color(0xFFE45649),
  'selector-tag': Color(0xFFE45649),
  'selector-class': Color(0xFF986801),
  'selector-id': Color(0xFF4078F2),
  'addition': Color(0xFF50A14F),
  'deletion': Color(0xFFE45649),
  'section': Color(0xFFE45649),
  'bullet': Color(0xFF4078F2),
  'link': Color(0xFF4078F2),
};
