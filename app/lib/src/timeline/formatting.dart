import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Markdown the composer can put around what's selected, by shortcut or
/// from the selection menu on phones.
enum Format {
  bold('**', 'Bold', SingleActivator(LogicalKeyboardKey.keyB, control: true)),
  italic('*', 'Italic', SingleActivator(LogicalKeyboardKey.keyI, control: true)),
  underline('__', 'Underline', SingleActivator(LogicalKeyboardKey.keyU, control: true)),
  strikethrough('~~', 'Strikethrough', SingleActivator(LogicalKeyboardKey.keyX, control: true, shift: true)),
  code('`', 'Code', SingleActivator(LogicalKeyboardKey.keyE, control: true)),
  spoiler('||', 'Spoiler', SingleActivator(LogicalKeyboardKey.keyS, control: true, shift: true));

  const Format(this.marker, this.label, this.shortcut);

  final String marker;
  final String label;

  /// With Control; Command does the same on a Mac.
  final SingleActivator shortcut;

  /// The format [event] asks for, if any.
  static Format? of(KeyEvent event) {
    final keys = HardwareKeyboard.instance;
    if (!(keys.isControlPressed || keys.isMetaPressed) || keys.isAltPressed) return null;
    for (final format in values) {
      if (format.shortcut.trigger == event.logicalKey && format.shortcut.shift == keys.isShiftPressed) return format;
    }
    return null;
  }
}

/// [value] with [format] put around its selection, or taken off when it's
/// already there. With nothing selected, an empty pair with the cursor
/// between. Code over several lines is a fenced block.
TextEditingValue toggleFormat(TextEditingValue value, Format format) {
  final text = value.text;
  final sel = value.selection.isValid ? value.selection : TextSelection.collapsed(offset: text.length);
  final selected = sel.textInside(text);
  var open = format.marker;
  var close = format.marker;
  if (format == Format.code && selected.contains('\n')) {
    open = '```\n';
    close = '\n```';
  }

  // Already around the selection, just outside it or as part of it.
  final before = sel.textBefore(text);
  final after = sel.textAfter(text);
  if (selected.isNotEmpty && _endsWith(before, open) && after.startsWith(close)) {
    return TextEditingValue(
      text: before.substring(0, before.length - open.length) + selected + after.substring(close.length),
      selection: TextSelection(baseOffset: sel.start - open.length, extentOffset: sel.end - open.length),
    );
  }
  if (selected.length >= open.length + close.length &&
      _endsWith(selected, close) &&
      selected.startsWith(open) &&
      !selected.startsWith('${open[0]}$open')) {
    final inner = selected.substring(open.length, selected.length - close.length);
    return TextEditingValue(
      text: before + inner + after,
      selection: TextSelection(baseOffset: sel.start, extentOffset: sel.start + inner.length),
    );
  }

  return TextEditingValue(
    text: before + open + selected + close + after,
    selection: TextSelection(baseOffset: sel.start + open.length, extentOffset: sel.end + open.length),
  );
}

/// Whether [s] ends with [marker] itself, not a longer run of its
/// character (so `**bold**` doesn't count as ending in `*`).
bool _endsWith(String s, String marker) =>
    s.endsWith(marker) && !(marker.length == 1 && s.endsWith('$marker$marker') && !s.endsWith('$marker$marker$marker'));

/// Selection menu buttons for each format, when there's a selection.
List<ContextMenuButtonItem> formatMenuItems(TextEditingController controller) {
  if (controller.selection.isCollapsed) return const [];
  return [
    for (final format in Format.values)
      ContextMenuButtonItem(
        label: format.label,
        onPressed: () {
          ContextMenuController.removeAny();
          controller.value = toggleFormat(controller.value, format);
        },
      ),
  ];
}

final _spoilerSpan = RegExp(r'<span data-mx-spoiler[^>]*>(.*?)</span>', dotAll: true);

const _inlineMarkdown = {
  'strong': '**',
  'b': '**',
  'em': '*',
  'i': '*',
  'u': '__',
  'del': '~~',
  's': '~~',
  'code': '`',
};

/// [body] with each spoiler as typed again, `||text||`, from the [html]
/// body: what's sent says only "[Spoiler]" in the plain body, which is
/// what an edit starts from.
String spoilersBack(String body, String? html) {
  if (html == null) return body;
  var text = body;
  var from = 0;
  for (final span in _spoilerSpan.allMatches(html)) {
    final at = text.indexOf('[Spoiler]', from);
    if (at < 0) break;
    final inner = span[1]!
        .replaceAllMapped(RegExp(r'<(/?)(\w+)[^>]*>'), (m) => _inlineMarkdown[m[2]!.toLowerCase()] ?? '')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&amp;', '&');
    final typed = '||$inner||';
    text = text.replaceRange(at, at + '[Spoiler]'.length, typed);
    from = at + typed.length;
  }
  return text;
}
