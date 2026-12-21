import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/l10n/app_localizations.dart';
import 'package:miscord/src/rust/api/client.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/invite_links.dart';

const _day = 86400;
const _week = 604800;

InviteLink _link(
  String code, {
  String creator = '@mira:example.org',
  int uses = 0,
  int maxUses = 0,
  int? lasts = _week,
  bool signsUp = true,
}) {
  const made = 1798000000000;
  return InviteLink(
    code: code,
    url: 'https://matrix.example.org/invite/$code',
    space: '!den:example.org',
    creator: creator,
    createdMs: BigInt.from(made),
    uses: uses,
    maxUses: maxUses,
    expiresAtMs: lasts == null ? null : BigInt.from(made + lasts * 1000),
    signsUp: signsUp,
  );
}

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  localizationsDelegates: L.localizationsDelegates,
  supportedLocales: L.supportedLocales,
  home: Scaffold(
    body: Padding(padding: const EdgeInsets.all(16), child: child),
  ),
);

void main() {
  test('invite links are told from other links', () {
    expect(inviteLinkCode(' https://matrix.example.org/invite/AbCdEf2345 '), 'AbCdEf2345');
    expect(inviteLinkCode('http://localhost:8094/invite/AbCdEf2345.json'), 'AbCdEf2345');
    expect(inviteLinkCode('https://matrix.example.org/discord/join/AbCdEf2345'), isNull);
    expect(inviteLinkCode('https://matrix.example.org/invite/a-b'), isNull);
    expect(inviteLinkCode('#den:example.org'), isNull);
    expect(inviteLinkCode('den.example.org'), isNull);
  });

  testWidgets('without invite links, the server\'s own link stays', (tester) async {
    await tester.pumpWidget(
      _app(
        InviteLinkSection(
          name: 'Den',
          fallback: const Text('matrix.to link'),
          calls: InviteLinkCalls(
            available: () async => false,
            mine: () async => fail('not asked'),
            create: (_, _) async => fail('not asked'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('matrix.to link'), findsOneWidget);
    expect(find.text('Create invite link'), findsNothing);
  });

  testWidgets('a link is made as Discord makes one, and remade as set', (tester) async {
    final made = <(int, int)>[];
    await tester.pumpWidget(
      _app(
        InviteLinkSection(
          name: 'Den',
          calls: InviteLinkCalls(
            available: () async => true,
            mine: () async => null,
            create: (maxUses, expiresIn) async {
              made.add((maxUses, expiresIn));
              return _link('L$maxUses${expiresIn}xx', maxUses: maxUses, lasts: expiresIn == 0 ? null : expiresIn);
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create invite link'));
    await tester.pumpAndSettle();
    expect(made, [(0, _week)], reason: 'no use limit, for a week');
    expect(find.text('https://matrix.example.org/invite/L0${_week}xx'), findsOneWidget);
    expect(find.textContaining('Your invite link expires in 7 days'), findsOneWidget);
    expect(find.textContaining('newcomers can sign up with it'), findsOneWidget);

    await tester.tap(find.text('Edit invite link'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invite expiry')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 day').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invite uses')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 use').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Make link'));
    await tester.pumpAndSettle();
    expect(made.last, (1, _day));
    expect(find.textContaining('Your invite link expires in 1 day · 1 use'), findsOneWidget);
  });

  testWidgets('a link of ours still going is offered again', (tester) async {
    await tester.pumpWidget(
      _app(
        InviteLinkSection(
          name: 'Den',
          calls: InviteLinkCalls(
            available: () async => true,
            mine: () async => _link('Ours12345', lasts: null),
            create: (_, _) async => fail('not made again'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('https://matrix.example.org/invite/Ours12345'), findsOneWidget);
    expect(find.textContaining('Your invite link never expires'), findsOneWidget);
  });

  testWidgets('the server\'s links list who made them and how often they\'re used, and end', (tester) async {
    final ended = <String>[];
    await tester.pumpWidget(
      _app(
        InviteLinksDialog(
          serverName: 'Den',
          calls: InviteLinksCalls(
            list: () async => InviteLinks(
              links: [
                _link('First1234', uses: 3),
                _link('Second123', creator: '@kai:example.org', uses: 1, maxUses: 5, lasts: null),
              ],
              mayManage: true,
            ),
            revoke: (code) async => ended.add(code),
            nameOf: (id) => id == '@kai:example.org' ? 'Kai' : 'Mira',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Made by Mira · Used 3 times · Expires'), findsOneWidget);
    expect(find.text('Made by Kai · Used 1 of 5 · Never'), findsOneWidget);

    await tester.tap(find.descendant(of: find.byKey(const ValueKey('First1234')), matching: find.text('End')));
    await tester.pumpAndSettle();
    expect(ended, ['First1234']);
    expect(find.text('First1234'), findsNothing);
    expect(find.text('Second123'), findsOneWidget);
  });
}
