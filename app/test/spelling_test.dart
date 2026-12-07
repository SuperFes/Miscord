import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/account_prefs.dart';
import 'package:miscord/src/appearance_sync.dart' show AccountSettings;
import 'package:miscord/src/rust/api/spelling.dart';
import 'package:miscord/src/rust/frb_generated.dart';
import 'package:miscord/src/spelling.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Flags "teh" wherever it is, and learns words.
class _Checker implements RustLibApi {
  final learned = <String>[];
  var checks = 0;

  @override
  Future<String?> crateApiSpellingBestSpellingLanguage({required String locale}) async => 'en_US';

  @override
  Future<void> crateApiSpellingAddSpellingWords({required List<String> words}) async => learned.addAll(words);

  @override
  Future<List<TextIssue>> crateApiSpellingCheckText({
    required String text,
    required String language,
    required bool grammar,
  }) async {
    checks++;
    return [
      for (final m in RegExp('teh').allMatches(text))
        if (!learned.contains('teh'))
          TextIssue(start: m.start, end: m.end, grammar: false, suggestions: const ['the', 'tech']),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Account implements AccountSettings {
  final incoming = StreamController<String>();
  final saved = <List<Object?>>[];

  @override
  Stream<String> watch() => incoming.stream;

  @override
  Future<void> save(String json) async => saved.add((jsonDecode(json) as Map)['words'] as List<Object?>);
}

void main() {
  final checker = _Checker();
  setUpAll(() => RustLib.initMock(api: checker));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('the dictionary across devices', () {
    test('words another device added are learned here, and ours go to the account', () async {
      SharedPreferences.setMockInitialValues({
        'spelling_words.@me:example.org': ['Miscord'],
      });
      final account = _Account();
      final sync = DictionarySync(account, userId: '@me:example.org');
      addTearDown(sync.dispose);

      account.incoming.add(
        jsonEncode({
          'words': ['Matrix', 'Synapse'],
        }),
      );
      await pumpEventQueue();
      expect(checker.learned, containsAll(['Matrix', 'Synapse']));
      expect((await SharedPreferences.getInstance()).getStringList('spelling_words.@me:example.org'), [
        'Miscord',
        'Matrix',
        'Synapse',
      ]);
      // The account hadn't got ours: it gets them all, merged.
      expect(account.saved, [
        ['Matrix', 'Miscord', 'Synapse'],
      ]);
    });

    test('adding a word sends it, and nothing goes when the account has them all', () async {
      final account = _Account();
      final sync = DictionarySync(account, userId: '@me:example.org');
      addTearDown(sync.dispose);
      account.incoming.add(
        jsonEncode({
          'words': ['Matrix'],
        }),
      );
      await pumpEventQueue();
      expect(account.saved, isEmpty);

      await addToDictionary('Kotlin');
      expect(account.saved, [
        ['Kotlin', 'Matrix'],
      ]);
      await addToDictionary('Kotlin');
      expect(account.saved, hasLength(1));
    });
  });

  List<TextSpan> underlined(SpellingController c, BuildContext context) {
    final span = c.buildTextSpan(context: context, withComposing: false);
    return [
      for (final s in span.children?.cast<TextSpan>() ?? const <TextSpan>[])
        if (s.style?.decoration == TextDecoration.underline) s,
    ];
  }

  testWidgets('misspellings are underlined after a pause, and fixed from the menu', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    final c = SpellingController();
    addTearDown(c.dispose);
    c.value = const TextEditingValue(text: 'say teh word', selection: TextSelection.collapsed(offset: 12));
    expect(underlined(c, context), isEmpty);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(underlined(c, context).map((s) => s.text), ['teh']);

    // Typing before it moves it along.
    c.value = const TextEditingValue(text: 'I say teh word', selection: TextSelection.collapsed(offset: 1));
    expect(underlined(c, context).map((s) => s.text), ['teh']);

    // The cursor on it offers the suggestions.
    c.selection = const TextSelection.collapsed(offset: 7);
    final items = spellingMenuItems(c);
    expect(items.map((i) => i.label), ['the', 'tech', 'Add to dictionary']);
    items.first.onPressed!();
    expect(c.text, 'I say the word');
    await tester.pump(const Duration(seconds: 1));
  });

  group('the dictionary with more than one account', () {
    test('words added on one account never go to another signed in here', () async {
      final first = _Account();
      final firstSync = DictionarySync(first, userId: '@me:example.org');
      first.incoming.add(jsonEncode({'words': <String>[]}));
      await pumpEventQueue();
      await addToDictionary('Kotlin');
      firstSync.dispose();

      final second = _Account();
      final secondSync = DictionarySync(second, userId: '@work:example.com');
      addTearDown(secondSync.dispose);
      second.incoming.add(
        jsonEncode({
          'words': ['Rust'],
        }),
      );
      await pumpEventQueue();
      await addToDictionary('Dart');
      expect(second.saved, [
        ['Dart', 'Rust'],
      ], reason: 'nothing of the first\'s');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('spelling_words.@me:example.org'), ['Kotlin']);
      expect(prefs.getStringList('spelling_words.@work:example.com'), ['Rust', 'Dart']);
    });

    test('words saved before there could be more accounts go to the first, merged', () async {
      SharedPreferences.setMockInitialValues({
        'spelling_words': ['Miscord'],
        'knocked_rooms': ['!cafe'],
      });
      final account = _Account();
      final sync = DictionarySync(
        account,
        userId: '@me:example.org',
        ready: adoptSettingsFromBefore('@me:example.org'),
      );
      addTearDown(sync.dispose);
      account.incoming.add(
        jsonEncode({
          'words': ['Matrix'],
        }),
      );
      await pumpEventQueue();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList('spelling_words.@me:example.org'), ['Miscord', 'Matrix']);
      expect(prefs.getStringList('knocked_rooms.@me:example.org'), ['!cafe']);
      expect(prefs.containsKey('spelling_words'), isFalse);
      expect(prefs.containsKey('knocked_rooms'), isFalse);
      expect(account.saved, [
        ['Matrix', 'Miscord'],
      ], reason: 'the account gets the old ones too');
    });
  });

  testWidgets('a word added to the dictionary stops being flagged', (tester) async {
    final c = SpellingController();
    addTearDown(c.dispose);
    c.text = 'teh';
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    c.selection = const TextSelection.collapsed(offset: 1);
    expect(c.issueAt(1), isNotNull);
    spellingMenuItems(c).last.onPressed!();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(checker.learned, contains('teh'));
    expect(c.issues, isEmpty);
    expect((await SharedPreferences.getInstance()).getStringList('spelling_words'), ['teh']);
  });
}
