import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/timeline/code_block.dart';

const _palette = {'keyword': Color(0xFF0000FF), 'string': Color(0xFF00FF00)};

/// The colour of [text] in [spans], if any.
Color? _colorOf(List<TextSpan> spans, String text) {
  Color? found;
  void visit(TextSpan span, Color? inherited) {
    final color = span.style?.color ?? inherited;
    if (span.text == text) found = color;
    for (final c in span.children ?? const <InlineSpan>[]) {
      visit(c as TextSpan, color);
    }
  }

  for (final s in spans) {
    visit(s, null);
  }
  return found;
}

void main() {
  test('code is coloured by its language, by the names people write', () {
    final rust = highlightCode('let s = "hi";', 'rs', _palette);
    expect(_colorOf(rust, 'let'), const Color(0xFF0000FF));
    expect(_colorOf(rust, '"hi"'), const Color(0xFF00FF00));
    expect(rust.map((s) => s.toPlainText()).join(), 'let s = "hi";', reason: 'nothing lost');
  });

  test('without a language, or one that isn\'t known, code is plain', () {
    expect(highlightCode('let s = 1;', null, _palette), [const TextSpan(text: 'let s = 1;')]);
    final unknown = highlightCode('let s = 1;', 'no-such-language', _palette);
    expect(_colorOf(unknown, 'let'), isNull);
    expect(unknown.map((s) => s.toPlainText()).join(), 'let s = 1;');
  });
}
