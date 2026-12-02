import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/media.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/code_cards.dart';

import 'screenshots/fake_client.dart';

void main() {
  test('links to code are told apart from other links', () {
    for (final url in [
      'https://github.com/o/r/issues/1',
      'https://github.com/o/r/pull/12/files',
      'https://github.com/o/r/commit/abcdef1',
      'https://github.com/o/r/blob/main/src/lib.rs#L3-L9',
      'https://gitlab.com/g/sub/p/-/merge_requests/4',
      'https://codeberg.org/o/r/pulls/2',
      'https://codeberg.org/o/r/src/branch/main/x.rs#L4',
    ]) {
      expect(isCodeLink(url), isTrue, reason: url);
    }
    for (final url in [
      'https://github.com/o/r',
      'https://github.com/o/r/blob/main/README.md',
      'http://github.com/o/r/issues/1',
      'https://example.org/o/r/issues/1',
    ]) {
      expect(isCodeLink(url), isFalse, reason: url);
    }
    expect(languageOf('core/src/lib.rs'), 'rust');
    expect(languageOf('Makefile'), isNull);
  });

  testWidgets('a link\'s card comes from the media cache', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: MediaScope(
            cache: MediaCache(FixtureMedia()),
            child: CodeCards(
              urls: const ['https://github.com/example/miscord/pull/42', 'https://github.com/o/r/issues/404'],
              onOpen: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Member list: group by role'), findsOneWidget);
    expect(find.text('Open'), findsOneWidget);
    // A link the forge doesn't know shows nothing.
    expect(find.byType(CodeCardView), findsOneWidget);
  });
}
