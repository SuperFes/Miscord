import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account_prefs.dart';

import 'appearance_sync.dart' show AccountSettings;
import 'rust/api/spelling.dart';
import 'l10n.dart';

/// Spell checking choices, per device. Phones check spelling themselves,
/// through the keyboard's checker; on desktop it's the Hunspell
/// dictionaries installed, and grammar through Harper when that is.
@immutable
class SpellingSettings {
  const SpellingSettings({this.spelling = true, this.grammar = true, this.language});

  final bool spelling;

  /// Grammar too, where Harper is installed.
  final bool grammar;

  /// A dictionary's tag ("en_GB"); the system's language when null.
  final String? language;

  SpellingSettings copyWith({bool? spelling, bool? grammar, String? Function()? language}) => SpellingSettings(
    spelling: spelling ?? this.spelling,
    grammar: grammar ?? this.grammar,
    language: language == null ? this.language : language(),
  );
}

/// The settings now; changed from Settings.
final spellingSettings = ValueNotifier(const SpellingSettings());

/// Whether checking is done here rather than by the platform.
bool get checksHere => Platform.isLinux || Platform.isWindows || Platform.isMacOS;

const _spellingKey = 'spelling';
const _grammarKey = 'grammar';
const _languageKey = 'spelling_language';
const _wordsKey = 'spelling_words';

/// Reads the settings and the words added to the dictionary.
Future<void> loadSpelling() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    spellingSettings.value = SpellingSettings(
      spelling: prefs.getBool(_spellingKey) ?? true,
      grammar: prefs.getBool(_grammarKey) ?? true,
      language: prefs.getString(_languageKey),
    );
    if (checksHere) await addSpellingWords(words: prefs.getStringList(_wordsKey) ?? const []);
  } catch (e) {
    debugPrint('spelling: $e');
  }
}

Future<void> setSpellingSettings(SpellingSettings settings) async {
  spellingSettings.value = settings;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_spellingKey, settings.spelling);
  await prefs.setBool(_grammarKey, settings.grammar);
  if (settings.language case final language?) {
    await prefs.setString(_languageKey, language);
  } else {
    await prefs.remove(_languageKey);
  }
}

/// Never flags [word] again, on any of our devices.
Future<void> addToDictionary(String word) async {
  if (checksHere) await addSpellingWords(words: [word]);
  final prefs = await SharedPreferences.getInstance();
  // The signed-in account's, or, before any, kept for the next to sign in.
  final key = DictionarySync.current?._key ?? _wordsKey;
  final words = prefs.getStringList(key) ?? [];
  if (!words.contains(word)) await prefs.setStringList(key, [...words, word]);
  await DictionarySync.current?._send();
}

/// The words added to the dictionary follow the account, so every device
/// of ours knows them; only ever added to, so devices merge theirs. This
/// device keeps each account's apart, so words added on one never go to
/// another signed in here.
class DictionarySync {
  /// Starts once [ready] is done, such as words saved before there could be
  /// more accounts given to [userId]'s.
  DictionarySync(this.account, {required this.userId, Future<void>? ready}) {
    current = this;
    _sub = account
        .watch()
        .asyncMap((json) async {
          await ready;
          return json;
        })
        .listen(_arrived, onError: (Object e) => debugPrint('dictionary sync: $e'));
    ready?.then((_) => _learnLocal());
    if (ready == null) _learnLocal();
  }

  /// Whose words these are.
  final String userId;

  String get _key => accountKey(_wordsKey, userId);

  /// The account's settings type for it.
  static const kind = 'com.miscord.dictionary';

  /// The one following the signed-in account.
  static DictionarySync? current;

  final AccountSettings account;
  late final StreamSubscription<String> _sub;

  /// What the account has, as far as we know.
  Set<String> _kept = {};

  Future<void> _arrived(String json) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException {
      return;
    }
    final words = switch (decoded) {
      {'words': final List<Object?> words} => {...words.whereType<String>()},
      _ => <String>{},
    };
    _kept = words;
    final prefs = await SharedPreferences.getInstance();
    final local = prefs.getStringList(_key) ?? const [];
    final learned = words.difference(local.toSet());
    if (learned.isNotEmpty) {
      await prefs.setStringList(_key, [...local, ...learned]);
      if (checksHere) await addSpellingWords(words: learned.toList());
    }
    // Words this device had before the account did.
    if (!words.containsAll(local)) await _send();
  }

  /// Sends every word we know, when the account's missing some.
  Future<void> _send() async {
    final local = (await SharedPreferences.getInstance()).getStringList(_key) ?? const [];
    final all = {..._kept, ...local};
    if (_kept.containsAll(all)) return;
    _kept = all;
    try {
      await account.save(jsonEncode({'words': (all.toList()..sort())}));
    } catch (e) {
      debugPrint('dictionary sync: $e');
    }
  }

  /// Gives the checker the words this account has here already.
  Future<void> _learnLocal() async {
    if (!checksHere) return;
    final local = (await SharedPreferences.getInstance()).getStringList(_key) ?? const [];
    if (local.isNotEmpty) await addSpellingWords(words: local);
  }

  void dispose() {
    _sub.cancel();
    if (identical(current, this)) current = null;
  }
}

/// The dictionary to check in: the chosen one, else the nearest to the
/// system's language.
Future<String?> _language() async {
  if (spellingSettings.value.language case final chosen?) return chosen;
  return _systemLanguage ??= await bestSpellingLanguage(locale: Platform.localeName.split('.').first);
}

String? _systemLanguage;

/// A text controller that underlines misspellings in red and grammar in
/// blue, checked a moment after typing stops.
class SpellingController extends TextEditingController {
  SpellingController() {
    addListener(_changed);
    spellingSettings.addListener(_recheck);
  }

  static const _pause = Duration(milliseconds: 350);

  Timer? _timer;
  int _generation = 0;

  /// What the issues are for, and the issues.
  String _checked = '';
  List<TextIssue> _issues = const [];

  /// The text last seen, so moving the cursor doesn't check again.
  String _seen = '';

  /// Colours for the underlines; set by the field's owner.
  Color spellingColor = const Color(0xFFED4245);
  Color grammarColor = const Color(0xFF5865F2);

  bool get _enabled => checksHere && (spellingSettings.value.spelling || spellingSettings.value.grammar);

  void _changed() {
    if (text == _seen) return;
    _seen = text;
    _schedule();
  }

  void _recheck() {
    _issues = const [];
    _schedule();
    notifyListeners();
  }

  void _schedule() {
    _timer?.cancel();
    if (!_enabled || text.trim().isEmpty) {
      if (_issues.isNotEmpty) _issues = const [];
      return;
    }
    _timer = Timer(_pause, _check);
  }

  Future<void> _check() async {
    final generation = ++_generation;
    final checking = text;
    final settings = spellingSettings.value;
    List<TextIssue> found;
    try {
      final language = await _language();
      if (language == null) return;
      found = await checkText(text: checking, language: language, grammar: settings.grammar);
    } catch (e) {
      debugPrint('spelling: $e');
      return;
    }
    if (generation != _generation) return;
    if (!settings.spelling) {
      found = [
        for (final i in found)
          if (i.grammar) i,
      ];
    }
    _checked = checking;
    _issues = found;
    notifyListeners();
  }

  /// The issues, moved along to the text as it is now: those in text
  /// changed since the check are dropped until it's checked again.
  List<TextIssue> get issues {
    if (_issues.isEmpty || _checked == text) return _issues;
    final (before, after) = (_checked, text);
    var prefix = 0;
    final shorter = before.length < after.length ? before.length : after.length;
    while (prefix < shorter && before.codeUnitAt(prefix) == after.codeUnitAt(prefix)) {
      prefix++;
    }
    var suffix = 0;
    while (suffix < shorter - prefix &&
        before.codeUnitAt(before.length - 1 - suffix) == after.codeUnitAt(after.length - 1 - suffix)) {
      suffix++;
    }
    final shift = after.length - before.length;
    return [
      for (final i in _issues)
        if (i.end < prefix)
          i
        else if (i.start > before.length - suffix)
          TextIssue(
            start: i.start + shift,
            end: i.end + shift,
            grammar: i.grammar,
            message: i.message,
            suggestions: i.suggestions,
          ),
    ];
  }

  /// The issue at [offset], if any.
  TextIssue? issueAt(int offset) {
    for (final i in issues) {
      if (offset >= i.start && offset <= i.end) return i;
    }
    return null;
  }

  /// Puts [replacement] in place of [issue].
  void fix(TextIssue issue, String replacement) {
    value = TextEditingValue(
      text: text.replaceRange(issue.start, issue.end, replacement),
      selection: TextSelection.collapsed(offset: issue.start + replacement.length),
    );
  }

  /// Stops flagging [issue]'s word, here and from now on.
  Future<void> learn(TextIssue issue) async {
    await addToDictionary(text.substring(issue.start, issue.end));
    _issues = [
      for (final i in _issues)
        if (i != issue) i,
    ];
    _recheck();
  }

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final found = _enabled ? issues : const <TextIssue>[];
    if (found.isEmpty) return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    final cursor = selection.isCollapsed ? selection.baseOffset : -1;
    final spans = <TextSpan>[];
    var at = 0;
    for (final i in found) {
      if (i.start < at || i.end > text.length) continue;
      // Not the word being typed.
      if (!i.grammar && cursor == i.end) continue;
      if (i.start > at) spans.add(TextSpan(text: text.substring(at, i.start)));
      spans.add(
        TextSpan(
          text: text.substring(i.start, i.end),
          style: TextStyle(
            decoration: TextDecoration.underline,
            decorationStyle: TextDecorationStyle.wavy,
            decorationColor: i.grammar ? grammarColor : spellingColor,
          ),
        ),
      );
      at = i.end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return TextSpan(style: style, children: spans);
  }

  @override
  void dispose() {
    _timer?.cancel();
    spellingSettings.removeListener(_recheck);
    super.dispose();
  }
}

/// Context menu buttons for the issue under the cursor: its suggestions,
/// then adding a word to the dictionary.
List<ContextMenuButtonItem> spellingMenuItems(SpellingController controller) {
  final selection = controller.selection;
  if (!selection.isValid) return const [];
  final issue = controller.issueAt(selection.baseOffset);
  if (issue == null) return const [];
  return [
    for (final s in issue.suggestions.take(4))
      ContextMenuButtonItem(label: s, onPressed: () => controller.fix(issue, s)),
    if (!issue.grammar)
      ContextMenuButtonItem(label: words.addToDictionary, onPressed: () => controller.learn(issue))
    else if (issue.suggestions.isEmpty && issue.message != null)
      ContextMenuButtonItem(label: issue.message!, onPressed: null),
  ];
}
