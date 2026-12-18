import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/l10n.dart';
import 'package:miscord/src/connections.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';

const _github = LinkedAccount(kind: LinkedAccountKind.github, url: 'https://github.com/octocat');
const _twitch = LinkedAccount(kind: LinkedAccountKind.twitch, url: 'https://www.twitch.tv/kai_plays');

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  localizationsDelegates: L.localizationsDelegates,
  home: Scaffold(body: child),
);

void main() {
  tearDown(() => linkChecksEnabled.value = true);

  test('each account is said as people say it', () {
    String label(LinkedAccountKind kind, String url) => linkedAccountLabel(LinkedAccount(kind: kind, url: url));
    expect(label(LinkedAccountKind.github, 'https://github.com/octocat'), 'octocat');
    expect(label(LinkedAccountKind.twitch, 'https://www.twitch.tv/kai_plays'), 'kai_plays');
    expect(label(LinkedAccountKind.youtube, 'https://www.youtube.com/@sam.plays'), '@sam.plays');
    expect(label(LinkedAccountKind.youtube, 'https://www.youtube.com/channel/UC1234567890123456789012'), 'YouTube');
    expect(label(LinkedAccountKind.steam, 'https://steamcommunity.com/id/kai'), 'kai');
    expect(label(LinkedAccountKind.steam, 'https://steamcommunity.com/profiles/76561197960287930'), 'Steam');
    expect(label(LinkedAccountKind.mastodon, 'https://mastodon.social/@kai'), '@kai@mastodon.social');
    expect(label(LinkedAccountKind.bluesky, 'https://bsky.app/profile/kai.bsky.social'), '@kai.bsky.social');
    expect(label(LinkedAccountKind.website, 'https://kai.example.com/'), 'kai.example.com');
    expect(label(LinkedAccountKind.website, 'https://kai.example.com/about'), 'kai.example.com/about');
  });

  testWidgets('a ✓ only where the account links back, each asked once', (tester) async {
    final asked = <String>[];
    final checks = LinkChecks((account, userId) async {
      asked.add('$userId ${account.url}');
      return account.kind == LinkedAccountKind.github ? LinkCheck.linksBack : LinkCheck.cantTell;
    });
    Widget view() =>
        _app(LinkedAccountsView(userId: '@kai:example.org', links: const [_github, _twitch], checks: checks));
    await tester.pumpWidget(view());
    await tester.pumpAndSettle();
    expect(find.text('octocat'), findsOneWidget);
    expect(find.text('kai_plays'), findsOneWidget);
    expect(find.byKey(const ValueKey('links-back https://github.com/octocat')), findsOneWidget);
    expect(find.byKey(const ValueKey('links-back https://www.twitch.tv/kai_plays')), findsNothing);

    // Opened again: not asked again.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(view());
    await tester.pumpAndSettle();
    expect(asked, ['@kai:example.org https://github.com/octocat', '@kai:example.org https://www.twitch.tv/kai_plays']);
  });

  testWidgets('with checks off in privacy, no site is asked and nothing is ticked', (tester) async {
    linkChecksEnabled.value = false;
    var asked = 0;
    final checks = LinkChecks((account, userId) async {
      asked++;
      return LinkCheck.linksBack;
    });
    await tester.pumpWidget(
      _app(LinkedAccountsView(userId: '@kai:example.org', links: const [_github], checks: checks)),
    );
    await tester.pumpAndSettle();
    expect(find.text('octocat'), findsOneWidget);
    expect(find.byIcon(Icons.verified_rounded), findsNothing);
    expect(asked, 0);
  });

  testWidgets('the editor adds what was typed, tidied, and says what is wrong', (tester) async {
    var links = <LinkedAccount>[];
    LinkedAccount tidy(LinkedAccountKind kind, String typed) {
      if (typed.contains('gitlab')) throw Exception("That isn't a GitHub account or its address.");
      return LinkedAccount(kind: kind, url: 'https://github.com/${typed.trim()}');
    }

    await tester.pumpWidget(
      _app(
        StatefulBuilder(
          builder: (context, setState) =>
              LinkedAccountsEditor(links: links, tidy: tidy, onChanged: (l) => setState(() => links = l)),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('linked-kind')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('GitHub').last);
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const ValueKey('linked-typed')), 'gitlab.com/kai');
    await tester.tap(find.byKey(const ValueKey('linked-add')));
    await tester.pumpAndSettle();
    expect(find.textContaining("isn't a GitHub account"), findsOneWidget);
    expect(links, isEmpty);

    await tester.enterText(find.byKey(const ValueKey('linked-typed')), ' octocat ');
    await tester.tap(find.byKey(const ValueKey('linked-add')));
    await tester.pumpAndSettle();
    expect(links, [_github]);
    expect(find.text('https://github.com/octocat'), findsOneWidget);

    // The same again is refused.
    await tester.enterText(find.byKey(const ValueKey('linked-typed')), 'octocat');
    await tester.tap(find.byKey(const ValueKey('linked-add')));
    await tester.pumpAndSettle();
    expect(find.textContaining('already on your profile'), findsOneWidget);
    expect(links, hasLength(1));

    await tester.tap(find.byTooltip('Remove'));
    await tester.pumpAndSettle();
    expect(links, isEmpty);
  });
}
