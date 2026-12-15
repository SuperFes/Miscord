import 'dart:ui' show Tristate;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart' show DebugCreator;
import 'package:matcher/src/expect/async_matcher.dart'; // ignore: implementation_imports, depend_on_referenced_packages

/// Matches the golden at [path], after making sure nothing in the picture is
/// squeezed: no label or title wrapped in the middle of a word ("Somewh /
/// ere"), which an overflow check doesn't catch. Overflows themselves fail
/// the test on their own, as Flutter reports them. Nothing on the screen
/// can be tapped without a name for screen readers, either.
AsyncMatcher fitsAndMatchesGolden(String path) => _Fits(matchesGoldenFile(path));

class _Fits extends AsyncMatcher {
  _Fits(this.golden);

  final AsyncMatcher golden;

  @override
  Future<String?> matchAsync(dynamic item) async {
    final broken = item is Finder ? brokenWords(item) : const <String>[];
    if (broken.isNotEmpty) return 'has words broken across lines: ${broken.join(', ')}';
    final unlabelled = unlabelledTargets();
    if (unlabelled.isNotEmpty) {
      return 'has things to tap with nothing for a screen reader to say:\n${unlabelled.join('\n')}';
    }
    final unreachable = unfocusableTargets();
    if (unreachable.isNotEmpty) {
      return 'has things to tap that the keyboard can\'t reach:\n${unreachable.join('\n')}';
    }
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
    // Wider than the paragraph, as a long word is in very large text, it
    // can only be broken.
    final width = p
        .getBoxesForSelection(TextSelection(baseOffset: start, extentOffset: stop))
        .fold<double>(0, (sum, box) => sum + box.right - box.left);
    if (stop - start <= 20 && width <= p.size.width) {
      yield '"${text.substring(start, end)}|${text.substring(end, stop)}"';
    }
  }
}

/// Things that can be tapped but have nothing for a screen reader to say:
/// no label and no tooltip, as Flutter's `labeledTapTargetGuideline` finds
/// them, each with the widgets it came from, to find it by.
List<String> unlabelledTargets() {
  final found = <String>[];
  final binding = TestWidgetsFlutterBinding.instance;
  final owners = <SemanticsNode, RenderObject>{};
  void index(RenderObject object) {
    final node = object.debugSemantics;
    if (node != null) owners.putIfAbsent(node, () => object);
    object.visitChildren(index);
  }

  void visit(SemanticsNode node) {
    node.visitChildren((child) {
      visit(child);
      return true;
    });
    if (node.isMergedIntoParent || node.isInvisible || node.flagsCollection.isHidden) return;
    if (node.flagsCollection.isTextField) return;
    final data = node.getSemanticsData();
    if (!data.hasAction(SemanticsAction.tap) && !data.hasAction(SemanticsAction.longPress)) return;
    if (data.label.isNotEmpty || data.tooltip.isNotEmpty) return;
    final creator = owners[node]?.debugCreator;
    final chain = creator is DebugCreator ? creator.element.debugGetCreatorChain(20) : '?';
    found.add('${node.toStringDeep()} <- $chain');
  }

  for (final view in binding.renderViews) {
    index(view);
    final root = view.owner?.semanticsOwner?.rootSemanticsNode;
    if (root != null) visit(root);
  }
  return found;
}

/// Things that can be tapped but not reached with Tab: no focus to take,
/// so the keyboard can't get to them. Left out: links in text (reached as
/// the text is), a dialog's barrier (Escape closes it), suggestions (the
/// arrow keys move through them from the box) and Material's own buttons.
List<String> unfocusableTargets() {
  final found = <String>[];
  final binding = TestWidgetsFlutterBinding.instance;
  final owners = <SemanticsNode, RenderObject>{};
  void index(RenderObject object) {
    final node = object.debugSemantics;
    if (node != null) owners.putIfAbsent(node, () => object);
    object.visitChildren(index);
  }

  for (final view in binding.renderViews) {
    index(view);
    final root = view.owner?.semanticsOwner?.rootSemanticsNode;
    if (root == null) continue;
    final screen = view.size;
    void visit(SemanticsNode node) {
      node.visitChildren((child) {
        visit(child);
        return true;
      });
      if (node.isMergedIntoParent || node.isInvisible || node.flagsCollection.isHidden) return;
      final data = node.getSemanticsData();
      if (!data.hasAction(SemanticsAction.tap)) return;
      final flags = data.flagsCollection;
      if (flags.isFocused != Tristate.none || flags.isLink || flags.isTextField) return;
      if (node.rect.size == screen) return;
      final creator = owners[node]?.debugCreator;
      final chain = creator is DebugCreator ? creator.element.debugGetCreatorChain(30) : '?';
      if (RegExp(r'SuggestionList|^Semantics ← (Filled|Text|Elevated|Outlined|Icon)Button').hasMatch(chain)) return;
      found.add('"${data.label.replaceAll('\n', ' ')}${data.tooltip}" <- $chain');
    }

    visit(root);
  }
  return found;
}
