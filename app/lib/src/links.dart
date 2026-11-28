import 'dart:convert';

import 'package:markdown/markdown.dart' as md;

/// Finding links in message text and working out where they go.
///
/// Not every link is a web link: `mailto:`, `tel:`, `geo:`, `magnet:`,
/// `matrix:` and the rest are found too, as is any `scheme://` address.
/// Matrix links (`matrix:` URIs and matrix.to) are understood so they can
/// open in Miscord.

/// Schemes that are links without a `//`, such as `mailto:a@b.org`. Any
/// other scheme needs `//`, so "note:" and "10:30" stay text.
const _opaqueSchemes = {
  'mailto', 'tel', 'sms', 'mms', 'callto', 'facetime', 'facetime-audio', //
  'matrix', 'xmpp', 'sip', 'sips', 'im', 'irc', 'ircs', 'nostr',
  'geo', 'maps', 'magnet', 'urn', 'news', 'tag', 'doi',
  'bitcoin', 'lightning', 'ethereum', 'monero', 'litecoin',
  'spotify', 'ms-settings', 'ms-windows-store', 'zoommtg', 'tg',
};

/// Schemes never opened from a message: they run code or reach local files.
const _blockedSchemes = {
  'javascript',
  'vbscript',
  'data',
  'file',
  'blob',
  'about',
  'chrome',
  'resource',
  'view-source',
};

/// A link found in text: where it is and where it goes.
class FoundLink {
  const FoundLink(this.start, this.end, this.href);

  final int start;
  final int end;
  final String href;

  @override
  bool operator ==(Object other) =>
      other is FoundLink && other.start == start && other.end == end && other.href == href;

  @override
  int get hashCode => Object.hash(start, end, href);

  @override
  String toString() => 'FoundLink($start, $end, $href)';
}

// Each finds where a link starts; [_urlEnd] finds where it ends.
final _schemeStart = RegExp(r'(?<![A-Za-z0-9+.\-])([A-Za-z][A-Za-z0-9+.\-]{1,31}):(//)?');
final _wwwStart = RegExp(r'(?<![\w.\-/@:])www\.(?=[\p{L}\p{N}\-]+\.)', unicode: true);
final _email = RegExp(
  r'(?<![\w.+\-@/:])[A-Za-z0-9][A-Za-z0-9._%+\-]*@[A-Za-z0-9](?:[A-Za-z0-9\-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,}(?![\w@\-]|\.\w)',
);

/// A Matrix user ID or room alias typed out, like `@mira:example.org` or
/// `#miscord:matrix.org`. The server needs a dot (or brackets for IPv6) so
/// "@here:" and "#1:" don't count.
final _matrixId = RegExp(
  r'(?<![\w@#!/:.])([@#])([A-Za-z0-9._=\-/+]+):((?:[A-Za-z0-9\-]+\.)+[A-Za-z0-9\-]+|\[[0-9A-Fa-f:.]+\])(?::(\d{1,5}))?(?![\w\-]|\.\w)',
);

bool _isSpace(int c) =>
    c <= 0x20 || c == 0x7f || c == 0xa0 || (c >= 0x2000 && c <= 0x200b) || c == 0x2028 || c == 0x2029 || c == 0x3000;

/// Characters that end a link wherever they are.
bool _stops(int c) =>
    _isSpace(c) ||
    c == 0x3c /* < */ ||
    c == 0x3e /* > */ ||
    c == 0x22 /* " */ ||
    c == 0x60 /* ` */ ||
    // CJK punctuation and brackets: text runs on without spaces after them.
    (c >= 0x3001 && c <= 0x303f) ||
    (c >= 0xff01 && c <= 0xff0f) ||
    (c >= 0xff1a && c <= 0xff20);

/// Punctuation dropped from a link's end: it belongs to the sentence.
const _trailing = '.,:;!?\'*_~…';
const _closers = {')': '(', ']': '[', '}': '{'};

/// Where the link starting at [start] ends: at a space or `<>"`, without
/// the sentence's punctuation, and without closing brackets it didn't open
/// (so "(see https://en.wikipedia.org/wiki/Rust_(language))" works).
int _urlEnd(String text, int start) {
  var end = start;
  while (end < text.length && !_stops(text.codeUnitAt(end))) {
    end++;
  }
  while (end > start) {
    final last = text[end - 1];
    if (_trailing.contains(last)) {
      end--;
      continue;
    }
    final opener = _closers[last];
    if (opener != null) {
      final part = text.substring(start, end);
      if (opener.allMatches(part).length < last.allMatches(part).length) {
        end--;
        continue;
      }
    }
    // An HTML entity like &gt; at the end isn't part of the link.
    final entity = RegExp(r'&[a-zA-Z]+;$').firstMatch(text.substring(start, end));
    if (entity != null) {
      end -= entity.group(0)!.length;
      continue;
    }
    break;
  }
  return end;
}

/// The link starting exactly at [pos], if one does.
FoundLink? linkAt(String text, int pos) {
  final scheme = _schemeStart.matchAsPrefix(text, pos);
  if (scheme != null) {
    final name = scheme.group(1)!.toLowerCase();
    final slashes = scheme.group(2) != null;
    if (slashes || _opaqueSchemes.contains(name)) {
      final end = _urlEnd(text, scheme.end);
      // Something has to follow the scheme, and more than slashes.
      final rest = text.substring(scheme.end, end);
      if (rest.isNotEmpty && rest.replaceAll('/', '').isNotEmpty) {
        return FoundLink(pos, end, text.substring(pos, end));
      }
    }
    return null;
  }
  if (_wwwStart.matchAsPrefix(text, pos) != null) {
    final end = _urlEnd(text, pos);
    return FoundLink(pos, end, 'https://${text.substring(pos, end)}');
  }
  final id = _matrixId.matchAsPrefix(text, pos);
  if (id != null) {
    return FoundLink(pos, id.end, matrixToUrl(id.group(0)!));
  }
  final email = _email.matchAsPrefix(text, pos);
  if (email != null) return FoundLink(pos, email.end, 'mailto:${email.group(0)}');
  return null;
}

/// Every link in plain [text], in order.
List<FoundLink> findLinks(String text) {
  final found = <FoundLink>[];
  var i = 0;
  while (i < text.length) {
    final link = linkAt(text, i);
    if (link != null && link.end > link.start) {
      found.add(link);
      i = link.end;
    } else {
      i++;
    }
  }
  return found;
}

/// The matrix.to address for a user ID, room ID or alias, with an optional
/// event and `via` servers.
String matrixToUrl(String id, {String? eventId, List<String> via = const []}) {
  String enc(String s) =>
      Uri.encodeComponent(s)
          .replaceAll('%40', '@')
          .replaceAll('%3A', ':')
          .replaceAll('%21', '!')
          .replaceAll('%24', r'$');
  final query = via.map((s) => 'via=${Uri.encodeQueryComponent(s)}').join('&');
  return 'https://matrix.to/#/${enc(id)}${eventId == null ? '' : '/${enc(eventId)}'}${query.isEmpty ? '' : '?$query'}';
}

/// Where a link goes.
sealed class LinkTarget {
  const LinkTarget(this.href);

  final String href;

  /// Lower-case scheme, such as `https` or `mailto`.
  String get scheme {
    final colon = href.indexOf(':');
    return colon < 0 ? '' : href.substring(0, colon).toLowerCase();
  }

  factory LinkTarget.of(String href) {
    final trimmed = href.trim();
    final matrix = MatrixLink.parse(trimmed);
    if (matrix != null) return matrix;
    final colon = trimmed.indexOf(':');
    final scheme = colon < 0 ? '' : trimmed.substring(0, colon).toLowerCase();
    if (scheme == 'http' || scheme == 'https') return WebLink(trimmed);
    if (scheme.isEmpty || !RegExp(r'^[a-z][a-z0-9+.\-]*$').hasMatch(scheme) || _blockedSchemes.contains(scheme)) {
      return BlockedLink(trimmed);
    }
    return AppLink(trimmed);
  }
}

/// An `http` or `https` page.
class WebLink extends LinkTarget {
  const WebLink(super.href);
}

/// Another app's link: `mailto:`, `tel:`, `geo:`, `magnet:`, `steam://`…
class AppLink extends LinkTarget {
  const AppLink(super.href);
}

/// A link Miscord won't open, such as `javascript:` or `file:`.
class BlockedLink extends LinkTarget {
  const BlockedLink(super.href);
}

enum MatrixKind { user, room, alias }

/// A Matrix user, room or event, from a `matrix:` URI or a matrix.to link.
class MatrixLink extends LinkTarget {
  const MatrixLink(super.href, {required this.kind, required this.id, this.eventId, this.via = const []});

  final MatrixKind kind;

  /// `@user:server`, `!room:server` or `#alias:server`.
  final String id;

  /// `$event`, for a link to a message.
  final String? eventId;
  final List<String> via;

  /// The same place as a matrix.to link, which any browser can open.
  String get matrixTo => matrixToUrl(id, eventId: eventId, via: via);

  static MatrixKind? _kindOf(String id) => switch (id.isEmpty ? '' : id[0]) {
    '@' => MatrixKind.user,
    '!' => MatrixKind.room,
    '#' => MatrixKind.alias,
    _ => null,
  };

  /// Users and aliases have a server; room IDs from room version 12 on
  /// don't (`!<hash>`).
  static bool _validId(String id) => id.length > 1 && (id.startsWith('!') || id.indexOf(':') > 1);

  static String _decode(String s) {
    try {
      return Uri.decodeComponent(s);
    } on ArgumentError {
      return s;
    }
  }

  static List<String> _via(String query) => [
    for (final pair in query.split('&'))
      if (pair.startsWith('via=') && pair.length > 4) _decode(pair.substring(4).replaceAll('+', ' ')),
  ];

  /// Reads `https://matrix.to/#/<id>[/<event>][?via=…]` and
  /// `matrix:u/<user>`, `matrix:r/<alias>`, `matrix:roomid/<room>[/e/<event>][?via=…]`
  /// (with the older `user/`, `room/` and `event/` spellings). Anything
  /// else is null.
  static MatrixLink? parse(String href) {
    final lower = href.toLowerCase();
    if (lower.startsWith('https://matrix.to/#/') || lower.startsWith('http://matrix.to/#/')) {
      final rest = href.substring(href.indexOf('#/') + 2);
      final q = rest.indexOf('?');
      final path = q < 0 ? rest : rest.substring(0, q);
      final query = q < 0 ? '' : rest.substring(q + 1);
      final parts = path.split('/').where((p) => p.isNotEmpty).map(_decode).toList();
      if (parts.isEmpty) return null;
      final kind = _kindOf(parts[0]);
      if (kind == null || !_validId(parts[0])) return null;
      final event = parts.length > 1 && parts[1].startsWith(r'$') ? parts[1] : null;
      return MatrixLink(href, kind: kind, id: parts[0], eventId: event, via: _via(query));
    }
    if (lower.startsWith('matrix:')) {
      var rest = href.substring(7);
      final hash = rest.indexOf('#');
      if (hash >= 0) rest = rest.substring(0, hash);
      final q = rest.indexOf('?');
      final path = q < 0 ? rest : rest.substring(0, q);
      final query = q < 0 ? '' : rest.substring(q + 1);
      final parts = path.split('/').map(_decode).toList();
      if (parts.length < 2 || parts.length.isOdd || parts[1].isEmpty) return null;
      final (kind, sigil) = switch (parts[0].toLowerCase()) {
        'u' || 'user' => (MatrixKind.user, '@'),
        'r' || 'room' => (MatrixKind.alias, '#'),
        'roomid' => (MatrixKind.room, '!'),
        _ => (null, ''),
      };
      if (kind == null || !_validId('$sigil${parts[1]}')) return null;
      String? event;
      if (parts.length == 4) {
        final type = parts[2].toLowerCase();
        if (type != 'e' && type != 'event') return null;
        event = '\$${parts[3]}';
      }
      return MatrixLink(href, kind: kind, id: '$sigil${parts[1]}', eventId: event, via: _via(query));
    }
    return null;
  }
}

/// Whether a link's text says where it goes, so tapping it needs no
/// warning: "example.org/a" for https://example.org/a does, "click here"
/// doesn't.
bool linkTextMatches(String text, String href) {
  String norm(String s) {
    var t = s.trim().toLowerCase();
    t = t.replaceFirst(RegExp(r'^(https?://)?(www\.)?'), '');
    while (t.endsWith('/')) {
      t = t.substring(0, t.length - 1);
    }
    try {
      t = Uri.decodeFull(t);
    } on ArgumentError {
      // Keep it as typed.
    }
    return t;
  }

  if (href.toLowerCase().startsWith('mailto:') && norm(text) == norm(href.substring(7))) return true;
  if (MatrixLink.parse(href) case final m? when text.trim() == m.id) return true;
  return norm(text) == norm(href);
}

/// Turns links in Markdown text into `a` elements: any scheme, `www.`
/// addresses, emails and Matrix IDs. Replaces the GitHub autolinker, which
/// only knows `http`, `https`, `ftp` and `www.`.
class LinkifySyntax extends md.InlineSyntax {
  // Only tried where a link could start; [linkAt] does the real work.
  LinkifySyntax() : super(r'[A-Za-z0-9@#]');

  @override
  bool tryMatch(md.InlineParser parser, [int? startMatchPos]) {
    final pos = startMatchPos ?? parser.pos;
    final link = linkAt(parser.source, pos);
    if (link == null || link.start != pos) return false;
    final text = parser.source.substring(link.start, link.end);
    final shown = parser.encodeHtml ? const HtmlEscape(HtmlEscapeMode.element).convert(text) : text;
    final anchor = md.Element.text('a', shown)..attributes['href'] = link.href;
    parser.writeText();
    parser.addNode(anchor);
    parser.consume(text.length);
    return true;
  }

  @override
  bool onMatch(md.InlineParser parser, Match match) => false;
}

/// GitHub-flavoured Markdown with [LinkifySyntax] instead of GitHub's
/// autolinker.
final md.ExtensionSet messageMarkdown = md.ExtensionSet(md.ExtensionSet.gitHubFlavored.blockSyntaxes, [
  for (final s in md.ExtensionSet.gitHubFlavored.inlineSyntaxes)
    if (s is! md.AutolinkExtensionSyntax) s,
  LinkifySyntax(),
]);

/// The web pages a message links to, for previews: at most [max], in
/// order, without repeats. Links in code, links written `<like this>`
/// (which asks for no preview, as on Discord), and Matrix links are left
/// out. [extra] are links from the formatted body.
List<String> previewUrls(String body, {Iterable<String> extra = const [], int max = 3}) {
  final text = body
      .replaceAll(RegExp(r'```.*?```', dotAll: true), ' ')
      .replaceAllMapped(RegExp(r'(`+).*?\1', dotAll: true), (m) => ' ' * m.group(0)!.length);
  final suppressed = <String>{};
  final urls = <String>[];
  for (final link in findLinks(text)) {
    final wrapped = link.start > 0 && text[link.start - 1] == '<' && link.end < text.length && text[link.end] == '>';
    if (wrapped) {
      suppressed.add(link.href);
    } else {
      urls.add(link.href);
    }
  }
  final out = <String>[];
  for (final url in [...urls, ...extra]) {
    if (out.length >= max) break;
    if (suppressed.contains(url) || out.contains(url)) continue;
    if (LinkTarget.of(url) is WebLink) out.add(url);
  }
  return out;
}
