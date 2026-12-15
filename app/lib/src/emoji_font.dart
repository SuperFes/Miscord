import 'dart:io';

import 'package:flutter/services.dart';

import 'l10n.dart';

/// Android's colour emoji font, by the name [emojiFonts] asks for.
///
/// Android lists its emoji font without a family name, so Flutter can't be
/// asked for it, and picks a font for each emoji by what it covers. For
/// emoji that also have a plain form (❤️, ☺️, ✌️) that's a plain symbol font
/// drawing them in one colour. Loaded from the system's own file, it costs
/// nothing to download; text redraws once it's in.
Future<void> loadAndroidEmojiFont() async {
  if (!Platform.isAndroid) return;
  try {
    final files = Directory('/system/fonts').listSync().whereType<File>().where((f) {
      final name = f.uri.pathSegments.last;
      return name.endsWith('.ttf') && name.contains('ColorEmoji') && !name.contains('Flags');
    }).toList();
    if (files.isEmpty) return;
    // Noto's where there's a choice; else the maker's own (Samsung's, say).
    files.sort((a, b) => (b.path.contains('Noto') ? 1 : 0) - (a.path.contains('Noto') ? 1 : 0));
    final bytes = await files.first.readAsBytes();
    await (FontLoader(words.notoColorEmoji)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  } catch (_) {
    // Emoji still show, mostly in colour, from Flutter's own choice.
  }
}
