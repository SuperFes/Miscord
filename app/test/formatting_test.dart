import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/timeline/formatting.dart';

/// [text] with `[` and `]` marking the selection (or a lone `|` the cursor),
/// formatted, and written back the same way.
String _toggle(String text, Format format) {
  TextEditingValue value;
  if (text.contains('[')) {
    final start = text.indexOf('[');
    final end = text.indexOf(']') - 1;
    value = TextEditingValue(
      text: text.replaceFirst('[', '').replaceFirst(']', ''),
      selection: TextSelection(baseOffset: start, extentOffset: end),
    );
  } else {
    final at = text.indexOf('|');
    value = TextEditingValue(
      text: text.replaceFirst('|', ''),
      selection: TextSelection.collapsed(offset: at),
    );
  }
  final out = toggleFormat(value, format);
  final sel = out.selection;
  if (sel.isCollapsed) return out.text.replaceRange(sel.start, sel.start, '|');
  return '${sel.textBefore(out.text)}[${sel.textInside(out.text)}]${sel.textAfter(out.text)}';
}

void main() {
  test('formats go around the selection, which stays on the text', () {
    expect(_toggle('a [word] here', Format.bold), 'a **[word]** here');
    expect(_toggle('a [word] here', Format.underline), 'a __[word]__ here');
    expect(_toggle('a [word] here', Format.spoiler), 'a ||[word]|| here');
    expect(_toggle('a [word] here', Format.strikethrough), 'a ~~[word]~~ here');
  });

  test('a format that\'s already there comes off, outside the selection or in it', () {
    expect(_toggle('a **[word]** here', Format.bold), 'a [word] here');
    expect(_toggle('a [**word**] here', Format.bold), 'a [word] here');
    expect(_toggle('a *[word]* here', Format.italic), 'a [word] here');
  });

  test('italic isn\'t mistaken for half of bold', () {
    expect(_toggle('a **[word]** here', Format.italic), 'a ***[word]*** here');
    expect(_toggle('a [**word**] here', Format.italic), 'a *[**word**]* here');
  });

  test('with nothing selected, an empty pair around the cursor', () {
    expect(_toggle('say |', Format.bold), 'say **|**');
    expect(_toggle('|', Format.code), '`|`');
  });

  test('code over several lines is a block', () {
    expect(_toggle('[fn a()\nfn b()]', Format.code), '```\n[fn a()\nfn b()]\n```');
    expect(_toggle('```\n[fn a()\nfn b()]\n```', Format.code), '[fn a()\nfn b()]');
  });

  test('selection menu items only when something is selected', () {
    final controller = TextEditingController(text: 'word');
    expect(formatMenuItems(controller), isEmpty);
    controller.selection = const TextSelection(baseOffset: 0, extentOffset: 4);
    final items = formatMenuItems(controller);
    expect([for (final i in items) i.label], ['Bold', 'Italic', 'Underline', 'Strikethrough', 'Code', 'Spoiler']);
  });

  test('an edit gets its spoilers back as typed', () {
    expect(
      spoilersBack(
        'Alice [Spoiler] in the movie, [Spoiler]',
        'Alice <span data-mx-spoiler>lived &amp; died</span> in the movie, '
            '<span data-mx-spoiler><strong>the end</strong></span>',
      ),
      'Alice ||lived & died|| in the movie, ||**the end**||',
    );
    expect(spoilersBack('a [Spoiler] someone typed', null), 'a [Spoiler] someone typed');
  });
}
