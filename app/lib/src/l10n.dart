/// The app's words in the language picked (Settings → Language), or the
/// system's: `context.l.someWord`. English is what's written in
/// lib/l10n/app_en.arb; other languages come from translators through
/// Weblate (see docs/translating.md), and a language short of some words
/// falls back to English for those.
library;

import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_localizations.dart';

export '../l10n/app_localizations.dart' show L;

final L _english = lookupL(const Locale('en'));

extension Words on BuildContext {
  /// The app's words, in English where nothing's set above (as in a test).
  ///
  /// Where it can't be looked up (a field first read in dispose, say), the
  /// English is what's said.
  L get l {
    try {
      return L.of(this) ?? _english;
    } catch (_) {
      return _english;
    }
  }
}

/// The app's words where there's no BuildContext to ask: error messages,
/// notifications, tables of labels. They're the ones on screen, kept in
/// step as the app builds (see [wordsFrom]); in a background isolate with
/// no app, those [loadWords] picks; English until either has.
L get words => _words;
L _words = _english;
bool _wordsSet = false;

/// Called as the app builds, under its Localizations.
void wordsFrom(BuildContext context) {
  _words = context.l;
  _wordsSet = true;
}

/// For a background isolate (a push, the periodic check, a notification's
/// button) when the app isn't running: the language picked, else the
/// system's, as the app would pick it.
Future<void> loadWords() async {
  if (_wordsSet) return;
  final picked = (await Language.load()).value;
  final locale = picked ?? basicLocaleListResolution(WidgetsBinding.instance.platformDispatcher.locales, appLocales);
  _words = lookupL(appLocales.contains(locale) ? locale : Locale(locale.languageCode));
  _wordsSet = true;
}

/// What the app needs to show itself in a language: its own words, and
/// Material's, Cupertino's and Flutter's (dates, buttons, text fields).
const List<LocalizationsDelegate<Object>> appLocalizations = [
  L.delegate,
  GlobalMaterialLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
];

/// The languages Miscord has words in.
List<Locale> get appLocales => L.supportedLocales;

/// A language by its own name, as someone looking for theirs would know
/// it; the code for one this doesn't know.
String languageName(Locale locale) =>
    _names['${locale.languageCode}_${locale.countryCode}'] ?? _names[locale.languageCode] ?? locale.toLanguageTag();

const _names = {
  'ar': 'العربية',
  'ca': 'Català',
  'cs': 'Čeština',
  'da': 'Dansk',
  'de': 'Deutsch',
  'el': 'Ελληνικά',
  'en': 'English',
  'eo': 'Esperanto',
  'es': 'Español',
  'et': 'Eesti',
  'eu': 'Euskara',
  'fa': 'فارسی',
  'fi': 'Suomi',
  'fr': 'Français',
  'ga': 'Gaeilge',
  'gl': 'Galego',
  'he': 'עברית',
  'hi': 'हिन्दी',
  'hu': 'Magyar',
  'id': 'Bahasa Indonesia',
  'it': 'Italiano',
  'ja': '日本語',
  'ko': '한국어',
  'lt': 'Lietuvių',
  'lv': 'Latviešu',
  'nb': 'Norsk bokmål',
  'nl': 'Nederlands',
  'nn': 'Norsk nynorsk',
  'pl': 'Polski',
  'pt': 'Português',
  'pt_BR': 'Português (Brasil)',
  'ro': 'Română',
  'ru': 'Русский',
  'sk': 'Slovenčina',
  'sl': 'Slovenščina',
  'sr': 'Српски',
  'sv': 'Svenska',
  'th': 'ไทย',
  'tr': 'Türkçe',
  'uk': 'Українська',
  'vi': 'Tiếng Việt',
  'zh': '中文',
  'zh_CN': '中文（简体）',
  'zh_TW': '中文（繁體）',
};

const _key = 'language';

/// The language picked in Settings, or null to follow the system's. Kept
/// on this device: a phone and a desktop can each be in their own.
class Language extends ValueNotifier<Locale?> {
  Language([super.value]);

  static Future<Language> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return Language(_parse(prefs.getString(_key)));
    } catch (e) {
      debugPrint('language: $e');
      return Language();
    }
  }

  Future<void> set(Locale? locale) async {
    value = locale;
    final prefs = await SharedPreferences.getInstance();
    if (locale == null) {
      await prefs.remove(_key);
    } else {
      await prefs.setString(_key, locale.toLanguageTag());
    }
  }

  static Locale? _parse(String? tag) {
    if (tag == null || tag.isEmpty) return null;
    final parts = tag.split('-');
    final locale = Locale.fromSubtags(
      languageCode: parts.first,
      scriptCode: parts.length > 2 ? parts[1] : null,
      countryCode: parts.length > 1 ? parts.last : null,
    );
    // One no longer translated goes back to the system's.
    return appLocales.any((l) => l.languageCode == locale.languageCode) ? locale : null;
  }
}

/// [Language] for whatever's under it.
class LanguageScope extends InheritedNotifier<Language> {
  const LanguageScope({super.key, required Language language, required super.child}) : super(notifier: language);

  static Language? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LanguageScope>()?.notifier;
}
