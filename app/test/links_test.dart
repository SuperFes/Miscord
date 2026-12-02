import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/links.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/open_link.dart';

/// The text of each link found in [text].
List<String> found(String text) => [for (final l in findLinks(text)) text.substring(l.start, l.end)];

String href(String text) => findLinks(text).single.href;

void main() {
  group('finding links', () {
    test('web links, with the sentence\'s punctuation left out', () {
      expect(found('see https://matrix.org.'), ['https://matrix.org']);
      expect(found('(https://example.org/a?b=1&c=2#top), then'), ['https://example.org/a?b=1&c=2#top']);
      expect(found('"https://example.org/x"!'), ['https://example.org/x']);
      expect(found('**https://example.org/bold**'), ['https://example.org/bold']);
      expect(found('HTTPS://EXAMPLE.ORG/Up'), ['HTTPS://EXAMPLE.ORG/Up']);
    });

    test('brackets the link opened are kept', () {
      expect(found('(see https://en.wikipedia.org/wiki/Rust_(language))'), [
        'https://en.wikipedia.org/wiki/Rust_(language)',
      ]);
      expect(found('http://[2001:db8::1]:8080/path'), ['http://[2001:db8::1]:8080/path']);
      expect(found('[https://example.org/a]'), ['https://example.org/a']);
    });

    test('non-ASCII addresses and CJK punctuation', () {
      // CJK text has no spaces, so a link may follow a character directly.
      expect(found('看这个https://ja.wikipedia.org/wiki/日本。'), ['https://ja.wikipedia.org/wiki/日本']);
      expect(found('看这个 https://ja.wikipedia.org/wiki/日本。好'), ['https://ja.wikipedia.org/wiki/日本']);
      expect(found('https://ru.wikipedia.org/wiki/Матрица…'), ['https://ru.wikipedia.org/wiki/Матрица']);
    });

    test('any scheme with //, and known ones without', () {
      expect(
        found(
          'ftp://files.example.org/a sftp://host/x ssh://git@host:22/r irc://irc.libera.chat/#matrix '
          'gemini://gemini.circumlunar.space/ steam://run/440 spotify:track:6rqhFgbbKwnb9MLmUQDhG6',
        ),
        [
          'ftp://files.example.org/a',
          'sftp://host/x',
          'ssh://git@host:22/r',
          'irc://irc.libera.chat/#matrix',
          'gemini://gemini.circumlunar.space/',
          'steam://run/440',
          'spotify:track:6rqhFgbbKwnb9MLmUQDhG6',
        ],
      );
      expect(found('mailto:a@b.org?subject=Hi tel:+1-555-0100 sms:+15550100 xmpp:me@jabber.org'), [
        'mailto:a@b.org?subject=Hi',
        'tel:+1-555-0100',
        'sms:+15550100',
        'xmpp:me@jabber.org',
      ]);
      expect(found('geo:52.52,13.405;u=35 magnet:?xt=urn:btih:abc&dn=x urn:isbn:0451450523'), [
        'geo:52.52,13.405;u=35',
        'magnet:?xt=urn:btih:abc&dn=x',
        'urn:isbn:0451450523',
      ]);
    });

    test('words with colons stay text', () {
      expect(found('note: this, at 10:30, ratio 16:9, Re:subject, https:// and http:/'), isEmpty);
      expect(found('std::vector and C:\\Users'), isEmpty);
    });

    test('www addresses become https', () {
      expect(href('go to www.example.org/page.'), 'https://www.example.org/page');
      expect(found('www alone and awww.no'), isEmpty);
    });

    test('emails become mailto', () {
      expect(href('mail kai.b+miscord@mail.example.org, thanks'), 'mailto:kai.b+miscord@mail.example.org');
      expect(found('user@localhost and a@b'), isEmpty);
    });

    test('Matrix IDs become matrix.to links', () {
      expect(href('ask @mira:example.org'), 'https://matrix.to/#/@mira:example.org');
      expect(href('join #miscord:matrix.org!'), 'https://matrix.to/#/%23miscord:matrix.org');
      expect(href('on @bot:example.org:8448'), 'https://matrix.to/#/@bot:example.org:8448');
      expect(found('#1: first, @here: hi, mira@example.org'), ['mira@example.org']);
    });
  });

  group('where links go', () {
    test('kinds', () {
      expect(LinkTarget.of('https://a.org'), isA<WebLink>());
      expect(LinkTarget.of('mailto:a@b.org'), isA<AppLink>());
      expect(LinkTarget.of('magnet:?xt=1'), isA<AppLink>());
      expect(LinkTarget.of('steam://run/440'), isA<AppLink>());
      for (final bad in [
        'javascript:alert(1)',
        'JavaScript:x',
        'data:text/html,hi',
        'file:///etc/passwd',
        'relative/path',
      ]) {
        expect(LinkTarget.of(bad), isA<BlockedLink>(), reason: bad);
      }
    });

    test('matrix.to links', () {
      final m = MatrixLink.parse('https://matrix.to/#/%23dev%3Aexample.org/%24ev1?via=a.org&via=b.org')!;
      expect((m.kind, m.id, m.eventId), (MatrixKind.alias, '#dev:example.org', r'$ev1'));
      expect(m.via, ['a.org', 'b.org']);
      expect(MatrixLink.parse('https://matrix.to/#/@mira:example.org')!.kind, MatrixKind.user);
      expect(MatrixLink.parse('https://matrix.to/#/!room:example.org')!.kind, MatrixKind.room);
      expect(MatrixLink.parse('https://matrix.to/#/!hash_without_server?via=a.org')!.id, '!hash_without_server');
      // A server's link landing in one of its channels, as Miscord makes them.
      final landing = MatrixLink.parse('https://matrix.to/#/!srv:a.org?via=a.org&com.miscord.channel=%21chan%3Aa.org')!;
      expect((landing.id, landing.channel), ('!srv:a.org', '!chan:a.org'));
      expect(landing.via, ['a.org']);
      expect(MatrixLink.parse(landing.matrixTo)!.channel, '!chan:a.org');
      expect(MatrixLink.parse('https://matrix.to/#/!srv:a.org?com.miscord.channel=%40someone')!.channel, isNull);
      expect(MatrixLink.parse('matrix:roomid/hash_without_server')!.id, '!hash_without_server');
      expect(MatrixLink.parse('https://matrix.to/#/@nocolon'), isNull);
      expect(MatrixLink.parse('https://matrix.to/'), isNull);
      expect(MatrixLink.parse('https://matrix.to/#/nonsense'), isNull);
      expect(MatrixLink.parse('https://example.org/#/@mira:example.org'), isNull);
    });

    test('matrix: URIs, new and old spellings', () {
      final room = MatrixLink.parse('matrix:roomid/abc:example.org/e/ev1?via=example.org&action=join')!;
      expect((room.kind, room.id, room.eventId), (MatrixKind.room, '!abc:example.org', r'$ev1'));
      expect(room.via, ['example.org']);
      expect(MatrixLink.parse('matrix:u/mira:example.org')!.id, '@mira:example.org');
      expect(MatrixLink.parse('matrix:r/miscord:example.org')!.id, '#miscord:example.org');
      expect(MatrixLink.parse('matrix:user/mira:example.org')!.id, '@mira:example.org');
      expect(MatrixLink.parse('matrix:r/miscord%3Aexample.org')!.id, '#miscord:example.org');
      expect(MatrixLink.parse('matrix:x/what:example.org'), isNull);
      expect(MatrixLink.parse('matrix:u/nocolon'), isNull);
      expect(room.matrixTo, r'https://matrix.to/#/!abc:example.org/$ev1?via=example.org');
    });

    test('whether link text gives the destination away', () {
      expect(linkTextMatches('https://example.org/a/', 'https://example.org/a'), isTrue);
      expect(linkTextMatches('example.org/a', 'https://www.example.org/a'), isTrue);
      expect(linkTextMatches('a@b.org', 'mailto:a@b.org'), isTrue);
      expect(linkTextMatches('@mira:example.org', 'https://matrix.to/#/@mira:example.org'), isTrue);
      expect(linkTextMatches('click here', 'https://evil.example'), isFalse);
      expect(linkTextMatches('https://bank.example', 'https://evil.example'), isFalse);
    });
  });

  test('previewed pages: web links outside code, not <wrapped>, at most three', () {
    expect(
      previewUrls(
        'a https://one.example and `https://code.example` and <https://quiet.example> '
        'mailto:x@y.org https://matrix.to/#/@a:b.org https://one.example https://two.example\n'
        '```\nhttps://block.example\n```\nhttps://three.example https://four.example',
      ),
      ['https://one.example', 'https://two.example', 'https://three.example'],
    );
    expect(previewUrls('see the docs', extra: ['https://docs.example', 'mailto:a@b.org']), ['https://docs.example']);
    expect(previewUrls('<https://quiet.example>', extra: ['https://quiet.example']), isEmpty);
  });

  group('opening links', () {
    late BuildContext context;

    Future<void> pump(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [MiscordColors.dark]),
          home: Scaffold(
            body: Builder(
              builder: (c) {
                context = c;
                return const SizedBox();
              },
            ),
          ),
        ),
      );
    }

    testWidgets('scripts and local files are refused', (tester) async {
      await pump(tester);
      openLink(context, 'javascript:alert(1)', text: 'free nitro');
      await tester.pump();
      expect(find.text('Miscord doesn\'t open javascript: links.'), findsOneWidget);
    });

    testWidgets('a masked link shows where it goes first', (tester) async {
      await pump(tester);
      openLink(context, 'https://evil.example/login', text: 'https://bank.example');
      await tester.pumpAndSettle();
      expect(find.text('Leaving Miscord'), findsOneWidget);
      expect(find.text('https://evil.example/login'), findsOneWidget);
      await tester.tap(find.text('Go back'));
      await tester.pumpAndSettle();
      expect(find.text('Leaving Miscord'), findsNothing);
    });

    testWidgets('Matrix links open in Miscord when they can', (tester) async {
      await pump(tester);
      MatrixLink? opened;
      openLink(
        context,
        'matrix:roomid/dev:example.org?via=example.org',
        onMatrix: (link) {
          opened = link;
          return true;
        },
      );
      await tester.pump();
      expect(opened?.id, '!dev:example.org');
    });
  });
}
