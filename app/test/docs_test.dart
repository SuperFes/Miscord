import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/docs.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/docs.dart';

DocPage _page(String id, String title, String body) =>
    DocPage(id: id, title: title, body: body, editedBy: '@mod:x', editedAtMs: BigInt.zero);

class _Room implements DocsBackend {
  _Room({this.editor = true});

  final bool editor;
  var list = [_page('rules', 'Rules', '# Be kind\n\nNo spam.'), _page('faq', 'FAQ', '**When?** Fridays.')];
  final saved = <(String?, String, String)>[];
  final orders = <List<String>>[];
  final changed = StreamController<String>.broadcast();

  @override
  Future<List<DocPage>> pages(String roomId) async => list;

  @override
  Future<bool> mayEdit(String roomId) async => editor;

  @override
  Future<String> save(String roomId, String? id, String title, String body) async {
    saved.add((id, title, body));
    final newId = id ?? 'new';
    list = [
      for (final p in list)
        if (p.id != newId) p,
      _page(newId, title, body),
    ];
    return newId;
  }

  @override
  Future<void> delete(String roomId, String id) async => list = [
    for (final p in list)
      if (p.id != id) p,
  ];

  @override
  Future<void> reorder(String roomId, List<String> ids) async => orders.add(ids);

  @override
  Stream<String> changes() => changed.stream;
}

Future<void> _show(WidgetTester tester, _Room room, {double width = 1000}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(
        body: DocsView(backend: room, roomId: '!docs', nameOf: (id) => id == '@mod:x' ? 'Mod' : id),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a docs channel lists its pages beside the one open, and follows changes', (tester) async {
    final room = _Room(editor: false);
    await _show(tester, room);
    expect(find.text('Be kind'), findsOneWidget, reason: 'the first page opens, in Markdown');
    expect(find.textContaining('Edited by Mod'), findsOneWidget);
    expect(find.byKey(const ValueKey('docs-new-page')), findsNothing, reason: 'readers read');
    expect(find.byKey(const ValueKey('docs-edit')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('docs-page-faq')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Fridays'), findsOneWidget);

    room.list = [_page('faq', 'FAQ', 'Saturdays now.')];
    room.changed.add('!elsewhere');
    await tester.pumpAndSettle();
    expect(find.textContaining('Fridays'), findsOneWidget, reason: "another channel's change isn't ours");
    room.changed.add('!docs');
    await tester.pumpAndSettle();
    expect(find.text('Saturdays now.'), findsOneWidget);
    expect(find.byKey(const ValueKey('docs-page-rules')), findsNothing);
  });

  testWidgets('whoever may writes pages, previews them, and moves them', (tester) async {
    final room = _Room();
    await _show(tester, room);
    await tester.tap(find.byKey(const ValueKey('docs-new-page')));
    await tester.pumpAndSettle();
    final save = find.byKey(const ValueKey('docs-save'));
    expect(tester.widget<FilledButton>(save).onPressed, isNull, reason: 'a page needs a title');
    await tester.enterText(find.byKey(const ValueKey('docs-title')), 'Guides');
    await tester.enterText(find.byKey(const ValueKey('docs-body')), '## Raids\n\nBring potions.');
    await tester.pump();
    await tester.tap(find.text('Preview'));
    await tester.pumpAndSettle();
    expect(find.text('Raids'), findsOneWidget);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(room.saved.single.$1, isNull);
    expect(room.saved.single.$2, 'Guides');
    expect(find.text('Bring potions.'), findsOneWidget, reason: 'the saved page opens');

    // Edited where it is.
    await tester.tap(find.byKey(const ValueKey('docs-edit')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const ValueKey('docs-body'))).controller!.text, contains('potions'));
    await tester.enterText(find.byKey(const ValueKey('docs-body')), 'Bring snacks.');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(room.saved.last.$1, 'new');

    await tester.tap(find.byKey(const ValueKey('docs-page-rules')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('docs-page-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move down'));
    await tester.pumpAndSettle();
    expect(room.orders.single, ['faq', 'rules', 'new']);
  });

  testWidgets('on a narrow screen the list and a page take turns', (tester) async {
    await _show(tester, _Room(editor: false), width: 400);
    expect(find.byKey(const ValueKey('docs-page-rules')), findsOneWidget);
    expect(find.text('Be kind'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('docs-page-rules')));
    await tester.pumpAndSettle();
    expect(find.text('Be kind'), findsOneWidget);
    await tester.tap(find.byTooltip('Pages'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('docs-page-faq')), findsOneWidget);
  });
}
