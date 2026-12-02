import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/recent_emoji.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/timeline/message_tile.dart' show quickReactions;
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/emoji_picker.dart';

Future<List<String>> _pump(WidgetTester tester, {RecentEmojiStore? recent}) async {
  final picked = <String>[];
  final grid = Scaffold(
    body: Center(child: EmojiGrid(onPick: picked.add)),
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
      home: recent == null ? grid : RecentEmojiScope(store: recent, child: grid),
    ),
  );
  await tester.pump();
  return picked;
}

/// A store over a list kept here, as the account data would be.
RecentEmojiStore _store(List<(String, int)> kept, {List<String>? saved}) {
  List<RecentEmoji> list() => [for (final (e, n) in kept) RecentEmoji(emoji: e, uses: BigInt.from(n))];
  return RecentEmojiStore(
    load: () async => list(),
    save: (emoji) async {
      saved?.add(emoji);
      return list();
    },
  );
}

Finder _glyph(String emoji) => find.byWidgetPredicate((w) => w is EmojiGlyph && w.emoji == emoji);

void main() {
  testWidgets('every group is in one list, scrolled through rather than paged', (tester) async {
    final picked = await _pump(tester);
    expect(_glyph('😀'), findsOneWidget);
    expect(find.text('SMILEYS & EMOTION'), findsOneWidget);

    // Not just the first screenful: keep scrolling and the later groups come.
    final list = find.byType(Scrollable).last;
    await tester.dragUntilVisible(_glyph('🐶'), list, const Offset(0, -300));
    expect(_glyph('🐶'), findsOneWidget);
    await tester.tap(_glyph('🐶'));
    expect(picked, ['🐶']);
  });

  testWidgets('a group\'s tab jumps to it and lights up as it is scrolled to', (tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('Flags'));
    await tester.pump();
    await tester.pump();
    expect(_glyph('😀'), findsNothing);
    expect(find.text('FLAGS'), findsOneWidget);
    expect(_glyph('🏁'), findsOneWidget);

    await tester.tap(find.byTooltip('Food & Drink'));
    await tester.pump();
    await tester.pump();
    expect(find.text('FOOD & DRINK'), findsOneWidget);
    expect(_glyph('🍇'), findsOneWidget);
  });

  testWidgets('searching finds emoji by name, Enter picks the first', (tester) async {
    final picked = await _pump(tester);
    await tester.enterText(find.byType(TextField), 'tada');
    await tester.pump();
    expect(_glyph('🎉'), findsOneWidget);
    expect(_glyph('😀'), findsNothing);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    expect(picked, ['🎉']);

    await tester.enterText(find.byType(TextField), 'zzzzqq');
    await tester.pump();
    expect(find.text('No emoji match that.'), findsOneWidget);

    // Cleared, the whole list is back.
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(_glyph('😀'), findsOneWidget);
  });

  testWidgets('what we use most comes first, ranked by use, and picking counts', (tester) async {
    final saved = <String>[];
    final recent = _store([('🎉', 1), ('🐶', 5), ('👍', 2)], saved: saved);
    final picked = await _pump(tester, recent: recent);
    expect(find.text('FREQUENTLY USED'), findsOneWidget);
    expect(find.byTooltip('Frequently Used'), findsOneWidget);
    final x = {
      for (final e in ['🐶', '👍️', '🎉']) e: tester.getTopLeft(_glyph(e).first).dx,
    };
    expect(x['🐶']! < x['👍️']! && x['👍️']! < x['🎉']!, isTrue, reason: 'most used first');

    await tester.tap(_glyph('🎉').first);
    await tester.pump();
    expect(picked, ['🎉']);
    expect(saved, ['🎉']);
    // The open picker doesn't reshuffle under the pointer.
    expect(tester.getTopLeft(_glyph('🎉').first).dx, x['🎉']);
  });

  testWidgets('with nothing used yet there is no Frequently Used', (tester) async {
    await _pump(tester, recent: _store([]));
    expect(find.text('FREQUENTLY USED'), findsNothing);
    expect(find.text('SMILEYS & EMOTION'), findsOneWidget);
  });

  testWidgets('quick reactions are the most used Unicode emoji, then the defaults', (tester) async {
    final recent = _store([('mxc://x/party', 9), ('🐶', 3), ('👍️', 2)]);
    recent.refresh();
    await tester.pump();
    late List<String> shown;
    await tester.pumpWidget(
      RecentEmojiScope(
        store: recent,
        child: Builder(
          builder: (context) {
            shown = quickReactionsFor(context, 4, quickReactions);
            return const SizedBox();
          },
        ),
      ),
    );
    // Custom emoji are skipped, and 👍 isn't offered twice.
    expect(shown, ['🐶', '👍️', '❤️', '😂']);
  });

  testWidgets('a skin tone is chosen beside the search and emoji are picked in it', (tester) async {
    addTearDown(() => emojiSkinTone.value = 0);
    final picked = await _pump(tester);
    await tester.tap(find.byTooltip('Skin tone'));
    await tester.pump();
    expect(find.byTooltip('Medium-dark'), findsOneWidget);
    await tester.tap(find.byTooltip('Dark'));
    await tester.pump();
    expect(emojiSkinTone.value, 5);
    expect(find.byTooltip('Medium-dark'), findsNothing, reason: 'the choices close');

    await tester.enterText(find.byType(TextField), 'thumbsup');
    await tester.pump();
    expect(_glyph('👍🏿'), findsOneWidget);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    expect(picked, ['👍🏿']);
    // Emoji that take no tone are as they are.
    await tester.enterText(find.byType(TextField), 'tada');
    await tester.pump();
    expect(_glyph('🎉'), findsOneWidget);
  });

  testWidgets('frequently used emoji stay in the tone they were used in', (tester) async {
    addTearDown(() => emojiSkinTone.value = 0);
    emojiSkinTone.value = 1;
    await _pump(tester, recent: _store([('👍🏾', 3)]));
    expect(_glyph('👍🏾'), findsOneWidget);
    expect(find.byTooltip(':+1::skin-tone-4:'), findsOneWidget);
  });
}
