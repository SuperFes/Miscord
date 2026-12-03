import 'dart:io';

import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/emoji_style.dart';
import 'package:miscord/src/screens/settings_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the picked style comes first among the emoji fonts, and only behind the text font', () {
    expect(emojiFonts.first, 'Noto Color Emoji');
    emojiStyleFamily.value = EmojiStyle.twemoji.family;
    addTearDown(() => emojiStyleFamily.value = null);
    expect(emojiFonts.first, 'Miscord Emoji twemoji');
    final theme = buildTheme(Brightness.dark);
    expect(theme.textTheme.bodyMedium!.fontFamily, 'Inter');
    expect(theme.textTheme.bodyMedium!.fontFamilyFallback!.first, 'Miscord Emoji twemoji');
  });

  test('every set to download is pinned to a file and its hash, with its credit', () {
    for (final style in EmojiStyle.values.where((s) => s != EmojiStyle.system)) {
      expect(style.url, startsWith('https://'), reason: style.name);
      expect(style.sha256, matches(RegExp(r'^[0-9a-f]{64}$')), reason: style.name);
      expect(style.credit, isNotEmpty, reason: style.name);
    }
  });

  // Tests draw text with a plain font, as a device with no colour emoji does.
  testWidgets('the setting offers the sets, and says when the device\'s emoji aren\'t in colour', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Scaffold(body: EmojiStyleSetting()),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await tester.pump();
    expect(find.text('Your device\'s'), findsOneWidget);
    expect(find.text('Twemoji · 1.5 MB'), findsOneWidget);
    expect(find.textContaining('aren\'t all in colour'), findsOneWidget);
  });

  // Inter had plain glyphs of its own for some emoji (❤, ⚠, ☀...), which
  // won over the emoji font: a white heart in every message and menu.
  testWidgets('a heart in Inter text comes out in colour, from the emoji font', (tester) async {
    await tester.runAsync(() async {
      Future<void> load(String family, List<String> paths) async {
        final loader = FontLoader(family);
        for (final path in paths) {
          loader.addFont(File(path).readAsBytes().then(ByteData.sublistView));
        }
        await loader.load();
      }

      await load('Inter', ['assets/fonts/Inter-Regular.ttf']);
      await load('Noto Color Emoji', ['test/fixtures/fonts/Noto-COLRv1.ttf']);
      expect(await emojiInColour(), isTrue);
    });
  });
}
