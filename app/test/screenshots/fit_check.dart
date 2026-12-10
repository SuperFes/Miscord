import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matcher/src/expect/async_matcher.dart'; // ignore: implementation_imports, depend_on_referenced_packages

/// Matches the golden at [path], after making sure nothing in the picture is
/// squeezed: no label or title wrapped in the middle of a word ("Somewh /
/// ere"), which an overflow check doesn't catch. Overflows themselves fail
/// the test on their own, as Flutter reports them.
AsyncMatcher fitsAndMatchesGolden(String path) => _Fits(matchesGoldenFile(path));

class _Fits extends AsyncMatcher {
  _Fits(this.golden);

  final AsyncMatcher golden;

  @override
  Future<String?> matchAsync(dynamic item) async {
    final broken = item is Finder ? brokenWords(item) : const <String>[];
    if (broken.isNotEmpty) return 'has words broken across lines: ${broken.join(', ')}';
    return await golden.matchAsync(item) as String?;
  }

  @override
  Description describe(Description description) => golden.describe(description.add('fits, and '));
}

/// Words wrapped mid-word in the paragraphs under [finder], like
/// `Somewh|ere`. Long runs (links, ids, hashes) may break anywhere and are
/// left alone: only a word that would fit a sane layout counts.
List<String> brokenWords(Finder finder) {
  final found = <String>[];
  void visit(RenderObject object) {
    if (object is RenderParagraph) found.addAll(_broken(object));
    object.visitChildren(visit);
  }

  for (final element in finder.evaluate()) {
    final object = element.renderObject;
    if (object != null) visit(object);
  }
  return found;
}

final _wordChar = RegExp(r'[\p{L}\p{N}]', unicode: true);

Iterable<String> _broken(RenderParagraph p) sync* {
  if (!p.hasSize || p.maxLines == 1) return;
  final text = p.text.toPlainText(includeSemanticsLabels: false);
  bool word(int i) => i >= 0 && i < text.length && _wordChar.hasMatch(text[i]);
  double top(int i) => p.getOffsetForCaret(TextPosition(offset: i), Rect.zero).dy;
  for (var end = 1; end < text.length; end++) {
    if (!word(end - 1) || !word(end) || top(end) <= top(end - 1) + 1 || top(end) >= p.size.height) continue;
    var start = end - 1, stop = end;
    while (word(start - 1)) {
      start--;
    }
    while (word(stop)) {
      stop++;
    }
    if (stop - start <= 20) yield '"${text.substring(start, end)}|${text.substring(end, stop)}"';
  }
}
