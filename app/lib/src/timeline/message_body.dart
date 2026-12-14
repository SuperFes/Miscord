import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_math_fork/flutter_math.dart' show Math, MathStyle;
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

import '../links.dart';
import 'autocomplete.dart' show roleLink;
import '../theme.dart';

/// A message's text, ready to draw, from whichever body it has: the HTML
/// body when there is one, since that's how its sender formatted it, else
/// the plain body. Everything that reads a message's text reads it here.
class MessageDoc {
  MessageDoc._(this.blocks, {required this.onlyEmotes, required this.links});

  /// As the nodes Markdown would have made, so the Markdown renderer draws
  /// them. Links to people and rooms are `mention` elements, custom emoji
  /// `emote` elements, plain URLs in the text links; underline, colour,
  /// superscript, subscript and spoilers are `u`, `color`, `sup`, `sub` and
  /// `spoiler` elements for [FormattingBuilder].
  final List<md.Node> blocks;

  /// Nothing but custom emoji (at least one), emoji and spaces: shown big.
  final bool onlyEmotes;

  /// Where its links go, in order, not counting mentions.
  final List<String> links;

  /// [blocks] with [lead] at the start of the first paragraph (an emote's
  /// sender name).
  List<md.Node> withLead(List<md.Node> lead) {
    if (lead.isEmpty) return blocks;
    if (blocks.firstOrNull case md.Element(tag: 'p', :final children?)) {
      return [
        md.Element('p', [...lead, ...children]),
        ...blocks.skip(1),
      ];
    }
    return [md.Element('p', lead), ...blocks];
  }
}

/// The text of a message with [body], and [html] if it has one.
MessageDoc messageDoc({required String body, String? html}) {
  final source = html == null || html.trim().isEmpty ? _plainHtml(body) : html;
  final doc = _parsed.remove(source) ?? _doc(_Converter().blocks(html_parser.parseFragment(source).nodes));
  // Most recently used last.
  _parsed[source] = doc;
  if (_parsed.length > 500) _parsed.remove(_parsed.keys.first);
  return doc;
}

MessageDoc _doc(List<md.Node> blocks) {
  final links = <String>[];
  var emotes = 0;
  var other = false;
  void visit(md.Node n) {
    if (n is md.Text) {
      // Emoji have no letters, digits or punctuation.
      if (RegExp(r'[\p{L}\p{N}\p{P}]', unicode: true).hasMatch(n.text)) other = true;
    } else if (n is md.Element) {
      switch (n.tag) {
        case 'emote':
          emotes++;
        case 'a':
          links.add(n.attributes['href']!);
          other = true;
        case 'p':
          break;
        default:
          other = true;
      }
      if (n.tag != 'emote') n.children?.forEach(visit);
    }
  }

  blocks.forEach(visit);
  return MessageDoc._(blocks, onlyEmotes: emotes > 0 && !other && blocks.length == 1, links: links);
}

/// A plain body as HTML, read as Markdown (some clients and bots send it so,
/// without an HTML body) but with no HTML of its own: `<b>` is just text.
/// Its lines stay lines, and `||text||` is a spoiler, as on Discord.
String _plainHtml(String body) {
  final nodes = md.Document(
    blockSyntaxes: _plainBlocks,
    inlineSyntaxes: [md.StrikethroughSyntax(), _SpoilerSyntax()],
    withDefaultBlockSyntaxes: false,
  ).parse(body.replaceAll('\r\n', '\n'));
  return md.renderToHtml(_lineBreaks(nodes));
}

/// [nodes] with the line breaks in their text as `br` elements, and any
/// tags left in it (the parser leaves what looks like HTML) as text; not in
/// code, whose text is as it should be.
List<md.Node> _lineBreaks(List<md.Node> nodes) => [
  for (final n in nodes)
    if (n is md.Text)
      for (final (i, line) in n.text.replaceAll('<', '&lt;').replaceAll('>', '&gt;').split('\n').indexed) ...[
        if (i > 0) md.Element.empty('br'),
        md.Text(line),
      ]
    else if (n is md.Element && n.tag != 'pre' && n.tag != 'code' && n.children != null)
      md.Element(n.tag, _lineBreaks(n.children!))..attributes.addAll(n.attributes)
    else
      n,
];

final _plainBlocks = <md.BlockSyntax>[
  ...md.ExtensionSet.gitHubFlavored.blockSyntaxes,
  const md.EmptyBlockSyntax(),
  const md.SetextHeaderSyntax(),
  const md.HeaderSyntax(),
  const md.CodeBlockSyntax(),
  const md.BlockquoteSyntax(),
  const md.HorizontalRuleSyntax(),
  const md.UnorderedListSyntax(),
  const md.OrderedListSyntax(),
  const md.ParagraphSyntax(),
];

/// `||text||`, as a `spoiler` element.
class _SpoilerSyntax extends md.DelimiterSyntax {
  _SpoilerSyntax()
    : super(r'\|+', requiresDelimiterRun: true, allowIntraWord: true, tags: [md.DelimiterTag('spoiler', 2)]);
}

/// Bodies converted lately, since messages are drawn again and again.
final _parsed = <String, MessageDoc>{};

/// Feeds [nodes] to a Markdown document in place of parsing: give the
/// document [source] as its text and this as a block syntax.
class NodesSyntax extends md.BlockSyntax {
  const NodesSyntax(this.nodes);

  final List<md.Node> nodes;

  /// One line per node, naming the node this turns it into.
  static String source(List<md.Node> nodes) => [for (var i = 0; i < nodes.length; i++) '\u{E000}$i'].join('\n');

  static final _line = RegExp('^\u{E000}(\\d+)\$');

  @override
  RegExp get pattern => _line;

  @override
  md.Node? parse(md.BlockParser parser) {
    final i = int.parse(_line.firstMatch(parser.current.content)![1]!);
    parser.advance();
    return i < nodes.length ? nodes[i] : null;
  }
}

const _skipped = {'script', 'style', 'head', 'title', 'mx-reply', 'template'};

const _blockTags = {
  'p', 'div', 'section', 'article', 'header', 'footer', 'main', 'aside', 'nav', 'figure', 'figcaption', //
  'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'blockquote', 'pre', 'ul', 'ol', 'li', 'hr', 'table', 'details',
  'summary', 'caption', 'dl', 'dt', 'dd',
};

/// What a role mention's `target` starts with, before the role's ID.
const roleTarget = 'role:';

final _space = RegExp(r'\s+');
final _atRoom = RegExp(r'(?<![\w@#])@room(?![\w:])');

class _Converter {
  /// Block-level nodes for [nodes]: runs of inline content become
  /// paragraphs.
  List<md.Node> blocks(List<dom.Node> nodes) {
    final out = <md.Node>[];
    var run = <md.Node>[];
    void flush() {
      final inline = _trimmed(run);
      if (inline.isNotEmpty) out.add(md.Element('p', inline));
      run = [];
    }

    for (final n in nodes) {
      if (n is dom.Element && _blockTags.contains(n.localName)) {
        flush();
        out.addAll(_block(n));
      } else {
        run.addAll(inline(n));
      }
    }
    flush();
    return out;
  }

  List<md.Node> _block(dom.Element e) {
    final tag = e.localName!;
    if (_math(e) case final math?) {
      return [
        md.Element('p', [math]),
      ];
    }
    switch (tag) {
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        final inline = _trimmed(_inlineOf(e.nodes));
        return inline.isEmpty ? const [] : [md.Element(tag, inline)];
      case 'blockquote':
        final inner = blocks(e.nodes);
        return inner.isEmpty ? const [] : [md.Element('blockquote', inner)];
      case 'pre':
        final code = e.children.where((c) => c.localName == 'code').firstOrNull;
        final text = e.text.replaceAll(RegExp(r'\n$'), '');
        final element = md.Element('code', [md.Text(text)]);
        final language = code?.classes.where((c) => c.startsWith('language-')).firstOrNull;
        if (language != null) element.attributes['class'] = language;
        return [
          md.Element('pre', [element]),
        ];
      case 'ul' || 'ol':
        final items = [
          for (final li in e.children)
            if (li.localName == 'li') _item(li),
        ];
        if (items.isEmpty) return const [];
        final list = md.Element(tag, items);
        final start = int.tryParse(e.attributes['start'] ?? '');
        if (tag == 'ol' && start != null && start != 1) list.attributes['start'] = '$start';
        return [list];
      case 'li':
        // Outside a list; as one with a bullet.
        return [
          md.Element('ul', [_item(e)]),
        ];
      case 'hr':
        return [md.Element.empty('hr')];
      case 'table':
        return _table(e);
      case 'details':
        // Open, with its summary first, in bold.
        final summary = e.children.where((c) => c.localName == 'summary').firstOrNull;
        final title = summary == null ? const <md.Node>[] : _trimmed(_inlineOf(summary.nodes));
        return [
          if (title.isNotEmpty) md.Element('p', [md.Element('strong', title)]),
          ...blocks([
            for (final n in e.nodes)
              if (n != summary) n,
          ]),
        ];
      default:
        return blocks(e.nodes);
    }
  }

  /// A list item: its text inline, as tight Markdown lists have it, and
  /// any lists or other blocks in it after.
  md.Element _item(dom.Element li) {
    final children = <md.Node>[];
    var run = <md.Node>[];
    void flush() {
      final inline = _trimmed(run);
      // Text after a nested list starts a paragraph of its own.
      children.addAll(children.isEmpty || inline.isEmpty ? inline : [md.Element('p', inline)]);
      run = [];
    }

    for (final n in li.nodes) {
      if (n is dom.Element && _blockTags.contains(n.localName)) {
        flush();
        children.addAll(_block(n));
      } else {
        run.addAll(inline(n));
      }
    }
    flush();
    if (children.isEmpty) children.add(md.Text(''));
    return md.Element('li', children);
  }

  /// A Markdown table: a head row when the HTML has one, each row as wide
  /// as the widest (Flutter's tables need that), cells inline only.
  List<md.Node> _table(dom.Element table) {
    final rows = <(dom.Element, bool)>[];
    void collect(dom.Element e, bool head) {
      for (final c in e.children) {
        switch (c.localName) {
          case 'tr':
            rows.add((c, head || c.children.every((cell) => cell.localName == 'th')));
          case 'thead':
            collect(c, true);
          case 'tbody' || 'tfoot':
            collect(c, false);
        }
      }
    }

    collect(table, false);
    final caption = table.children.where((c) => c.localName == 'caption').firstOrNull;
    final title = caption == null ? const <md.Node>[] : _trimmed(_inlineOf(caption.nodes));
    final before = [if (title.isNotEmpty) md.Element('p', title)];
    if (rows.isEmpty) return before;
    final width = rows.map((r) => r.$1.children.where(_isCell).length).fold(0, (a, b) => a > b ? a : b);
    if (width == 0) return before;
    md.Element row(dom.Element tr, String cellTag) {
      final cells = [for (final cell in tr.children.where(_isCell)) md.Element(cellTag, _cell(cell))];
      while (cells.length < width) {
        cells.add(md.Element(cellTag, [md.Text('')]));
      }
      return md.Element('tr', cells);
    }

    final head = rows.first.$2 ? rows.first.$1 : null;
    final body = head == null ? rows : rows.skip(1);
    return [
      ...before,
      md.Element('table', [
        if (head != null) md.Element('thead', [row(head, 'th')]),
        if (body.isNotEmpty) md.Element('tbody', [for (final (tr, _) in body) row(tr, 'td')]),
      ]),
    ];
  }

  static bool _isCell(dom.Element e) => e.localName == 'td' || e.localName == 'th';

  /// A cell's content, inline: blocks in it (even tables) run together.
  List<md.Node> _cell(dom.Element cell) {
    final out = <md.Node>[];
    for (final n in cell.nodes) {
      if (n is dom.Element && _blockTags.contains(n.localName)) {
        if (out.isNotEmpty) out.add(md.Text(' '));
        out.addAll(_inlineOf(n.nodes));
      } else {
        out.addAll(inline(n));
      }
    }
    final trimmed = _trimmed(out);
    return trimmed.isEmpty ? [md.Text('')] : trimmed;
  }

  List<md.Node> _inlineOf(List<dom.Node> nodes) => [for (final n in nodes) ...inline(n)];

  /// Inline nodes for [n]. Blocks found inside inline content (a list in
  /// a link) are flattened to their text.
  List<md.Node> inline(dom.Node n, {bool linkify = true}) {
    if (n is dom.Text) {
      final text = n.text.replaceAll(_space, ' ');
      return linkify ? _text(text) : [md.Text(text)];
    }
    if (n is! dom.Element) return const [];
    final tag = n.localName!;
    if (_skipped.contains(tag)) return const [];
    List<md.Node> children({bool linkify = true}) => [for (final c in n.nodes) ...inline(c, linkify: linkify)];
    List<md.Node> wrap(String tag, List<md.Node> inner) => inner.isEmpty ? const [] : [md.Element(tag, inner)];
    if (_math(n) case final math?) return [math];
    switch (tag) {
      case 'br':
        return [md.Element.empty('br')];
      case 'b' || 'strong':
        return wrap('strong', children(linkify: linkify));
      case 'i' || 'em' || 'cite' || 'var' || 'dfn':
        return wrap('em', children(linkify: linkify));
      case 'del' || 's' || 'strike':
        return wrap('del', children(linkify: linkify));
      case 'u' || 'ins':
        return wrap('u', children(linkify: linkify));
      case 'sup' || 'sub':
        return wrap(tag, children(linkify: linkify));
      case 'code' || 'kbd' || 'samp' || 'tt':
        final text = n.text;
        return text.isEmpty ? const [] : [md.Element.text('code', text)];
      case 'a':
        return _anchor(n, children(linkify: false));
      case 'img':
        final src = n.attributes['src'] ?? '';
        final alt = (n.attributes['alt'] ?? n.attributes['title'] ?? '').trim();
        if (!src.startsWith('mxc://')) return alt.isEmpty ? const [] : [md.Text(alt)];
        return [
          md.Element.text('emote', alt.isEmpty ? ':image:' : alt)
            ..attributes['src'] = src
            ..attributes['alt'] = alt.isEmpty ? ':image:' : alt,
        ];
      case 'spoiler':
        final inner = children(linkify: linkify);
        return inner.isEmpty ? const [] : [md.Element('spoiler', inner)..attributes['reason'] = ''];
      case 'span' when (n.attributes['data-miscord-role'] ?? '').isNotEmpty:
        // A role mention, a pill in the role's colour.
        final role = n.attributes['data-miscord-role']!;
        final mention = md.Element.text('mention', n.text.trim())..attributes['target'] = '$roleTarget$role';
        if (_hex(n.attributes['data-mx-color']) case final color?) mention.attributes['color'] = color;
        return [mention];
      case 'span' || 'font':
        var inner = children(linkify: linkify);
        if (inner.isEmpty) return const [];
        final fg = n.attributes['data-mx-color'] ?? (tag == 'font' ? n.attributes['color'] : null);
        final bg = n.attributes['data-mx-bg-color'];
        if (_hex(fg) != null || _hex(bg) != null) {
          final color = md.Element('color', inner);
          if (_hex(fg) case final v?) color.attributes['fg'] = v;
          if (_hex(bg) case final v?) color.attributes['bg'] = v;
          inner = [color];
        }
        if (n.attributes.containsKey('data-mx-spoiler')) {
          inner = [md.Element('spoiler', inner)..attributes['reason'] = n.attributes['data-mx-spoiler'] ?? ''];
        }
        return inner;
      default:
        if (_blockTags.contains(tag)) {
          // A block where only inline content belongs: its text, set apart.
          final inner = _trimmed(children(linkify: linkify));
          return inner.isEmpty ? const [] : [md.Text(' '), ...inner, md.Text(' ')];
        }
        return children(linkify: linkify);
    }
  }

  /// A formula, as Element sends them: a `span` (in a line) or `div` (on
  /// its own) with its TeX in `data-mx-maths`.
  static md.Element? _math(dom.Element e) {
    final tex = e.attributes['data-mx-maths']?.trim();
    if (tex == null || tex.isEmpty || (e.localName != 'span' && e.localName != 'div')) return null;
    return md.Element.text('math', tex)
      ..attributes['tex'] = tex
      ..attributes['display'] = e.localName == 'div' ? 'true' : 'false';
  }

  List<md.Node> _anchor(dom.Element a, List<md.Node> inner) {
    final href = (a.attributes['href'] ?? '').trim();
    if (inner.isEmpty) inner = href.isEmpty ? const [] : [md.Text(href)];
    if (href.isEmpty) return inner;
    if (MatrixLink.parse(href) case final link? when link.eventId == null) {
      final text = a.text.trim();
      return [md.Element.text('mention', text.isEmpty ? link.id : text)..attributes['target'] = link.id];
    }
    return [md.Element('a', inner)..attributes['href'] = href];
  }

  /// Plain text, with its URLs as links and `@room` as a mention.
  List<md.Node> _text(String text) {
    if (text.isEmpty) return const [];
    final out = <md.Node>[];
    var at = 0;
    void plain(String s) {
      var from = 0;
      for (final m in _atRoom.allMatches(s)) {
        if (m.start > from) out.add(md.Text(s.substring(from, m.start)));
        out.add(md.Element.text('mention', '@room')..attributes['target'] = '@room');
        from = m.end;
      }
      if (from < s.length) out.add(md.Text(s.substring(from)));
    }

    for (final link in findLinks(text)) {
      if (link.start > at) plain(text.substring(at, link.start));
      final shown = text.substring(link.start, link.end);
      if (MatrixLink.parse(link.href) case final m? when m.eventId == null && !shown.contains('/')) {
        // A bare @user:server or #alias:server.
        out.add(md.Element.text('mention', shown)..attributes['target'] = m.id);
      } else {
        out.add(md.Element('a', [md.Text(shown)])..attributes['href'] = link.href);
      }
      at = link.end;
    }
    if (at < text.length) plain(text.substring(at));
    return out;
  }

  /// [nodes] without the spaces HTML layout leaves at their ends and
  /// around line breaks.
  static List<md.Node> _trimmed(List<md.Node> nodes) {
    final out = [...nodes];
    bool blank(md.Node n) => n is md.Text && n.text.trim().isEmpty;
    while (out.isNotEmpty && blank(out.first)) {
      out.removeAt(0);
    }
    while (out.isNotEmpty && blank(out.last)) {
      out.removeLast();
    }
    for (var i = 0; i < out.length; i++) {
      final n = out[i];
      if (n is! md.Text) continue;
      var text = n.text;
      final afterBreak = i == 0 || (out[i - 1] is md.Element && (out[i - 1] as md.Element).tag == 'br');
      final beforeBreak = i == out.length - 1 || (out[i + 1] is md.Element && (out[i + 1] as md.Element).tag == 'br');
      if (afterBreak) text = text.trimLeft();
      if (beforeBreak) text = text.trimRight();
      if (text != n.text) out[i] = md.Text(text);
    }
    return out;
  }
}

/// `#rgb` or `#rrggbb`, normalised to `rrggbb`; null otherwise.
String? _hex(String? value) {
  final v = value?.trim().toLowerCase();
  if (v == null) return null;
  if (RegExp(r'^#[0-9a-f]{6}$').hasMatch(v)) return v.substring(1);
  if (RegExp(r'^#[0-9a-f]{3}$').hasMatch(v)) return [for (final c in v.substring(1).split('')) '$c$c'].join();
  return null;
}

/// Draws the formatting Markdown has no syntax for: `u`, `color`, `sup`,
/// `sub` and `spoiler`. Each draws its whole subtree as spans, since the
/// renderer replaces an element a builder draws, children and all;
/// [builders] draw what's inside that has one of its own (mentions,
/// custom emoji).
class FormattingBuilder extends MarkdownElementBuilder {
  FormattingBuilder({
    required this.colors,
    required this.code,
    required this.builders,
    required this.onTapLink,
    this.revealed = const {},
    this.onReveal,
  });

  final MiscordColors colors;

  /// Inline code's style.
  final TextStyle code;

  final Map<String, MarkdownElementBuilder> builders;
  final void Function(String text, String href) onTapLink;

  /// The spoilers shown, by their place among the message's spoilers.
  final Set<int> revealed;
  final ValueChanged<int>? onReveal;

  /// Numbers each spoiler, in the order they're drawn.
  final _spoilers = <md.Element, int>{};

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) => Text.rich(_span(context, element, parentStyle ?? const TextStyle(), null));

  InlineSpan _span(BuildContext context, md.Node node, TextStyle style, TapGestureRecognizer? link) {
    if (node is md.Text) return TextSpan(text: node.text, style: style, recognizer: link);
    if (node is! md.Element) return const TextSpan();
    List<InlineSpan> children(TextStyle s, [TapGestureRecognizer? l]) => [
      for (final c in node.children ?? const <md.Node>[]) _span(context, c, s, l ?? link),
    ];
    switch (node.tag) {
      case 'strong':
        return TextSpan(children: children(style.copyWith(fontWeight: FontWeight.w700)));
      case 'em':
        return TextSpan(children: children(style.copyWith(fontStyle: FontStyle.italic)));
      case 'del' || 'u':
        final line = node.tag == 'u' ? TextDecoration.underline : TextDecoration.lineThrough;
        final decoration = TextDecoration.combine([?style.decoration, line]);
        return TextSpan(children: children(style.copyWith(decoration: decoration)));
      case 'sup' || 'sub':
        // Smaller, and raised or lowered, inline.
        final small = style.copyWith(fontSize: (style.fontSize ?? 15) * 0.75);
        return WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Transform.translate(
            offset: Offset(0, (style.fontSize ?? 15) * (node.tag == 'sup' ? -0.35 : 0.3)),
            child: Text.rich(TextSpan(children: children(small))),
          ),
        );
      case 'code':
        return TextSpan(text: node.textContent, style: style.merge(code), recognizer: link);
      case 'br':
        return const TextSpan(text: '\n');
      case 'color':
        final fg = _color(node.attributes['fg']);
        final bg = _color(node.attributes['bg']);
        return TextSpan(
          children: children(style.copyWith(color: fg, backgroundColor: bg)),
        );
      case 'spoiler':
        final index = _spoilers.putIfAbsent(node, () => _spoilers.length);
        if (revealed.contains(index)) {
          return TextSpan(children: children(style.copyWith(backgroundColor: colors.text.withValues(alpha: 0.1))));
        }
        final hidden = TapGestureRecognizer()..onTap = () => onReveal?.call(index);
        // The text drawn in the colour of its background: a bar until tapped.
        return TextSpan(
          children: children(style.copyWith(color: colors.textFaint, backgroundColor: colors.textFaint), hidden),
        );
      case 'a':
        final href = node.attributes['href'] ?? '';
        final text = node.textContent;
        final tap = TapGestureRecognizer()..onTap = () => onTapLink(text, href);
        return TextSpan(children: children(style.copyWith(color: colors.link), tap));
      default:
        final builder = builders[node.tag];
        if (builder != null) {
          final drawn = builder.visitElementAfterWithContext(context, node, null, style);
          if (drawn is Text && drawn.textSpan != null) return drawn.textSpan!;
          if (drawn != null) return WidgetSpan(alignment: PlaceholderAlignment.middle, child: drawn);
        }
        return TextSpan(children: children(style));
    }
  }

  static Color? _color(String? hex) => hex == null ? null : Color(0xFF000000 | int.parse(hex, radix: 16));
}

/// Draws `math` elements: TeX laid out as formulas, inline or on a line of
/// their own; TeX that can't be read shows as code.
class MathBuilder extends MarkdownElementBuilder {
  MathBuilder({required this.code});

  /// Inline code's style, for what can't be drawn.
  final TextStyle code;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final tex = element.attributes['tex'] ?? element.textContent;
    final display = element.attributes['display'] == 'true';
    final style = parentStyle ?? preferredStyle ?? DefaultTextStyle.of(context).style;
    final math = Math.tex(
      tex,
      key: ValueKey('math:$tex'),
      mathStyle: display ? MathStyle.display : MathStyle.text,
      textStyle: style.copyWith(fontSize: (style.fontSize ?? 15) * (display ? 1.15 : 1.05)),
      onErrorFallback: (_) => Text(tex, style: style.merge(code)),
    );
    final drawn = Semantics(label: tex, excludeSemantics: true, child: math);
    if (!display) return Text.rich(WidgetSpan(alignment: PlaceholderAlignment.middle, child: drawn));
    // A long one scrolls rather than overflowing the message.
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: drawn),
    );
  }
}

/// The tags [FormattingBuilder] draws.
const formattingTags = ['u', 'color', 'sup', 'sub', 'spoiler'];

/// A message as it would have been typed, for editing: its text back as
/// Markdown, from the same nodes it's drawn from, and the mentions in it
/// (what's typed for each → its `matrix.to` link), so they go out as links
/// again. What Markdown can't say (colours, superscript) is left as text.
({String text, Map<String, String> mentions}) editableText({required String body, String? html}) {
  final writer = _MarkdownWriter();
  final text = writer.blocks(messageDoc(body: body, html: html).blocks);
  return (text: text, mentions: writer.mentions);
}

class _MarkdownWriter {
  final mentions = <String, String>{};

  String blocks(List<md.Node> nodes, {bool tight = false}) =>
      [for (final n in nodes) block(n)].where((b) => b.isNotEmpty).join(tight ? '\n' : '\n\n');

  String block(md.Node n) {
    if (n is! md.Element) return inline([n]);
    final children = n.children ?? const <md.Node>[];
    switch (n.tag) {
      case 'p':
        return inline(children);
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        return '${'#' * int.parse(n.tag.substring(1))} ${inline(children)}';
      case 'blockquote':
        return blocks(children).split('\n').map((l) => l.isEmpty ? '>' : '> $l').join('\n');
      case 'pre':
        final code = children.whereType<md.Element>().firstOrNull;
        final language = (code?.attributes['class'] ?? '').replaceFirst('language-', '');
        final text = n.textContent;
        final fence = '`' * _longestRun(text, '`').clamp(2, 100) + '`';
        return '$fence$language\n$text\n$fence';
      case 'ul' || 'ol':
        var number = int.tryParse(n.attributes['start'] ?? '') ?? 1;
        return [
          for (final item in children.whereType<md.Element>()) _item(item, n.tag == 'ol' ? '${number++}. ' : '- '),
        ].join('\n');
      case 'hr':
        return '---';
      case 'table':
        final rows = [
          for (final part in children.whereType<md.Element>())
            for (final tr in (part.children ?? const <md.Node>[]).whereType<md.Element>())
              [
                for (final cell in (tr.children ?? const <md.Node>[]))
                  inline((cell as md.Element).children ?? const []),
              ],
        ];
        if (rows.isEmpty) return '';
        String row(List<String> cells) => '| ${cells.map((c) => c.replaceAll('|', r'\|')).join(' | ')} |';
        return [
          row(rows.first),
          row([for (final _ in rows.first) '---']),
          ...rows.skip(1).map(row),
        ].join('\n');
      default:
        return inline(children);
    }
  }

  /// A list item, its lines after the first indented under its [marker].
  String _item(md.Element li, String marker) {
    final children = li.children ?? const <md.Node>[];
    final parts = <String>[];
    var run = <md.Node>[];
    void flush() {
      if (run.isNotEmpty) parts.add(inline(run));
      run = [];
    }

    for (final c in children) {
      if (c is md.Element && const {'ul', 'ol', 'p', 'pre', 'blockquote', 'table', 'hr'}.contains(c.tag)) {
        flush();
        parts.add(block(c));
      } else {
        run.add(c);
      }
    }
    flush();
    final indent = ' ' * marker.length;
    return marker + parts.join('\n').split('\n').join('\n$indent');
  }

  String inline(List<md.Node> nodes) => [for (final n in nodes) _inline(n)].join();

  String _inline(md.Node n) {
    if (n is md.Text) return _escape(n.text);
    if (n is! md.Element) return '';
    final children = n.children ?? const <md.Node>[];
    String around(String marker) => '$marker${inline(children)}$marker';
    switch (n.tag) {
      case 'br':
        return '\n';
      case 'strong':
        return around('**');
      case 'em':
        return around('*');
      case 'del':
        return around('~~');
      case 'u':
        return around('__');
      case 'spoiler':
        return around('||');
      case 'code':
        final text = n.textContent;
        final ticks = '`' * (_longestRun(text, '`') + 1);
        return text.startsWith('`') || text.endsWith('`') ? '$ticks $text $ticks' : '$ticks$text$ticks';
      case 'a':
        final href = n.attributes['href'] ?? '';
        final text = inline(children);
        return n.textContent == href ? href : '[$text]($href)';
      case 'mention':
        final target = n.attributes['target']!;
        if (target == '@room') return '@room';
        if (target.startsWith(roleTarget)) {
          final text = n.textContent;
          mentions[text] = '$roleLink${target.substring(roleTarget.length)}';
          return text;
        }
        final sigil = target.startsWith('@') ? '@' : '#';
        final text = n.textContent;
        final typed = text.startsWith(sigil) ? text : '$sigil$text';
        mentions[typed] = matrixToUrl(target);
        return typed;
      case 'emote':
        return n.attributes['alt'] ?? n.textContent;
      case 'math':
        final tex = n.attributes['tex'] ?? n.textContent;
        return n.attributes['display'] == 'true' ? '\$\$$tex\$\$' : '\$$tex\$';
      default:
        return inline(children);
    }
  }

  /// [text] with the Markdown in it escaped where it would format: pairs
  /// of `*`, `~`, `` ` ``, `||`, and of `_` at the edges of words (not in
  /// snake_case).
  static String _escape(String text) {
    // A backslash only escapes punctuation.
    var out = text.replaceAllMapped(RegExp(r'\\(?=[!-/:-@\[-`{-~])'), (_) => r'\\');
    for (final c in ['*', '~', '`']) {
      if (c.allMatches(out).length >= 2) out = out.replaceAll(c, '\\$c');
    }
    if ('||'.allMatches(out).length >= 2) out = out.replaceAll('|', r'\|');
    // Two dollar signs could make a formula of what's between them.
    if (_formula.hasMatch(out)) out = out.replaceAll(r'$', r'\$');
    final edges = RegExp(r'(?<![\p{L}\p{N}])_|_(?![\p{L}\p{N}])', unicode: true);
    if (edges.allMatches(out).length >= 2) out = out.replaceAllMapped(edges, (m) => r'\_');
    return out;
  }

  /// What would be sent as a formula: `$`, then something not starting or
  /// ending with a space, then `$` not followed by a digit.
  static final _formula = RegExp(r'\$(?=[^\s$])[^$]*(?<=[^\s$])\$(?!\d)|\$[^\s$]\$(?!\d)');

  static int _longestRun(String text, String c) {
    var longest = 0;
    for (final m in RegExp('${RegExp.escape(c)}+').allMatches(text)) {
      if (m[0]!.length > longest) longest = m[0]!.length;
    }
    return longest;
  }
}
