import 'dart:async';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dirs.dart';

const _styleKey = 'appearance.emoji_style';

/// Which emoji Miscord draws: the device's own, or a set fetched when
/// picked. Each is pinned to one file, checked by its hash, so what's
/// downloaded is what was tried here.
enum EmojiStyle {
  system('Your device\'s', null, null, 0, null),
  noto(
    'Noto',
    'https://github.com/googlefonts/noto-emoji/raw/e20cbc2bbec1926686be9f9bee7d1d2cfa1fea0e/2D/fonts/Noto-COLRv1.ttf',
    'b8e25ea68db82f9e4d0aee921f4420be2be39887bd5c893a2ad98710531f9d0c',
    5.0,
    'Noto Emoji © Google, under the SIL Open Font License 1.1.',
  ),
  twemoji(
    'Twemoji',
    'https://github.com/mozilla/twemoji-colr/releases/download/v0.7.0/Twemoji.Mozilla.ttf',
    '6d90152ee0d29e82fe2a87793af5aa4b7ad13e6538360889e141e81ed299ee8e',
    1.5,
    'Twemoji graphics © Twitter, Inc. and other contributors, under CC BY 4.0 '
        '(https://creativecommons.org/licenses/by/4.0/); font by Mozilla, under the Apache License 2.0.',
  ),
  openmoji(
    'OpenMoji',
    'https://github.com/hfg-gmuend/openmoji/raw/17.0.0/font/OpenMoji-color-glyf_colr_1/OpenMoji-color-glyf_colr_1.ttf',
    'b6c86e3d95f557dae9a7d59a993b5a6f2274c401d6d975747d43612c6fab236d',
    2.4,
    'OpenMoji, the open-source emoji and icon project, © HfG Schwäbisch Gmünd, under CC BY-SA 4.0 '
        '(https://creativecommons.org/licenses/by-sa/4.0/).',
  ),
  blobmoji(
    'Blobmoji',
    'https://github.com/C1710/blobmoji/releases/download/v15.0/Blobmoji.ttf',
    'dcc3d6675036ba9b35ef574d2221532770b5bd9886cba23c645ef46947eb78f9',
    12.9,
    'Blobmoji © Google and contributors, under the Apache License 2.0.',
  );

  const EmojiStyle(this.label, this.url, this.sha256, this.megabytes, this.credit);

  final String label;
  final String? url;
  final String? sha256;

  /// The download's size, roughly.
  final double megabytes;

  /// What its licence asks to be said, for the licences page.
  final String? credit;

  /// The family it's loaded as.
  String get family => 'Miscord Emoji $name';
}

/// The style picked.
final emojiStyle = ValueNotifier(EmojiStyle.system);

/// The picked style's family, once it's loaded; null for the device's own.
final emojiStyleFamily = ValueNotifier<String?>(null);

/// How far a style's download has got, 0 to 1; null when none is going.
final emojiDownload = ValueNotifier<double?>(null);

/// The colour emoji fonts, in the order they're tried: the picked style's,
/// then Linux's and Android's, Windows' and Apple's. Named, or Flutter
/// draws some emoji (❤️) from a plain symbol font, in one colour. They're
/// only ever a fallback: emoji fonts carry digits and spaces too.
List<String> get emojiFonts => [?emojiStyleFamily.value, 'Noto Color Emoji', 'Segoe UI Emoji', 'Apple Color Emoji'];

Future<File> _file(EmojiStyle style) async {
  final dir = await Dirs.data();
  // By hash: a newer file for the style is a new name.
  return File(
    '${dir.path}${Platform.pathSeparator}emoji${Platform.pathSeparator}${style.sha256!.substring(0, 16)}.ttf',
  );
}

/// Loads the saved style, if it's been downloaded; the device's own until
/// then.
Future<void> loadEmojiStyle() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final style = EmojiStyle.values.asNameMap()[prefs.getString(_styleKey)] ?? EmojiStyle.system;
    emojiStyle.value = style;
    if (style == EmojiStyle.system) return;
    final file = await _file(style);
    if (await file.exists()) await _register(style, await file.readAsBytes());
  } catch (e) {
    debugPrint('emoji style: $e');
  }
}

/// Picks [style], downloading it first if it's not here. Throws when it
/// can't be fetched, or isn't the file it should be; the style stays as it
/// was.
Future<void> setEmojiStyle(EmojiStyle style, {HttpClient? http}) async {
  if (emojiDownload.value != null) return;
  if (style != EmojiStyle.system) {
    final file = await _file(style);
    final Uint8List bytes;
    if (await file.exists()) {
      bytes = await file.readAsBytes();
    } else {
      emojiDownload.value = 0;
      try {
        bytes = await _download(style, http ?? HttpClient());
      } finally {
        emojiDownload.value = null;
      }
      await file.parent.create(recursive: true);
      final part = File('${file.path}.part');
      await part.writeAsBytes(bytes, flush: true);
      await part.rename(file.path);
    }
    await _register(style, bytes);
  } else {
    emojiStyleFamily.value = null;
  }
  emojiStyle.value = style;
  await _forgetOthers(style);
  try {
    await (await SharedPreferences.getInstance()).setString(_styleKey, style.name);
  } catch (e) {
    debugPrint('emoji style: $e');
  }
}

Future<Uint8List> _download(EmojiStyle style, HttpClient http) async {
  http
    ..connectionTimeout = const Duration(seconds: 15)
    ..userAgent = 'Miscord';
  try {
    final response = await (await http.getUrl(Uri.parse(style.url!))).close();
    if (response.statusCode != 200) throw HttpException('${style.label} emoji: HTTP ${response.statusCode}');
    final total = response.contentLength > 0 ? response.contentLength : (style.megabytes * 1e6).round();
    final out = BytesBuilder(copy: false);
    await for (final chunk in response) {
      out.add(chunk);
      emojiDownload.value = (out.length / total).clamp(0, 1);
    }
    final bytes = out.takeBytes();
    if (sha256.convert(bytes).toString() != style.sha256) {
      throw HttpException('${style.label} emoji: the download isn\'t the file it should be');
    }
    return bytes;
  } finally {
    http.close();
  }
}

Future<void> _register(EmojiStyle style, Uint8List bytes) async {
  await (FontLoader(style.family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  emojiStyleFamily.value = style.family;
}

/// Deletes the styles' files other than [kept]'s, which only take space.
Future<void> _forgetOthers(EmojiStyle kept) async {
  try {
    final keep = kept == EmojiStyle.system ? null : (await _file(kept)).path;
    final dir = Directory('${(await Dirs.data()).path}${Platform.pathSeparator}emoji');
    if (!await dir.exists()) return;
    await for (final entry in dir.list()) {
      if (entry is File && entry.path != keep) await entry.delete();
    }
  } catch (e) {
    debugPrint('emoji style: $e');
  }
}

/// Whether ❤️ comes out in colour from the fonts [emojiFonts] names, which
/// it doesn't where the device has no colour emoji font Flutter can find.
Future<bool> emojiInColour() async {
  const size = 40;
  final painter = TextPainter(
    text: TextSpan(
      text: '❤️',
      // Behind Inter, as in messages: a plain glyph of its own would win.
      style: TextStyle(
        fontFamily: 'Inter',
        fontSize: 30,
        color: const Color(0xFF000000),
        fontFamilyFallback: emojiFonts,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), Offset.zero);
  painter.dispose();
  final image = await recorder.endRecording().toImage(size, size);
  final data = await image.toByteData();
  image.dispose();
  if (data == null) return true;
  // Text drawn in one colour is black and grey; an emoji has colours.
  for (var i = 0; i + 3 < data.lengthInBytes; i += 4) {
    final r = data.getUint8(i), g = data.getUint8(i + 1), b = data.getUint8(i + 2);
    if (data.getUint8(i + 3) > 128 && (r - g).abs() + (r - b).abs() > 60) return true;
  }
  return false;
}
