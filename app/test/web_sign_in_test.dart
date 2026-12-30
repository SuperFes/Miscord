import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/web_sign_in.dart';
import 'package:miscord/src/widgets/chat_apps_settings.dart';

import 'screenshots/fake_client.dart';

BridgeField _field(String id, {String cookie = '', String domain = '', String special = '', String pattern = ''}) =>
    BridgeField(
      id: id,
      kind: 'cookie',
      name: id,
      description: '',
      defaultValue: '',
      optional: false,
      pattern: pattern,
      options: const [],
      cookie: cookie,
      cookieDomain: domain,
      localStorage: '',
      special: special,
    );

void main() {
  test('cookies are asked for at their domain, and set as a header says them', () {
    expect(cookieUrl('.google.com'), 'https://google.com/');
    expect(cookieUrl('messages.google.com'), 'https://messages.google.com/');
    expect(
      setCookieLine(
        const BridgePageCookie(
          name: 'OSID',
          value: 'o=1',
          domain: 'messages.google.com',
          path: '',
          secure: true,
          httpOnly: true,
        ),
      ),
      'OSID=o=1; Domain=messages.google.com; Path=/; Secure; HttpOnly',
    );
    expect(cookieHeader('SID=a.b=; HSID=x; OSID=o'), {'SID': 'a.b=', 'HSID': 'x', 'OSID': 'o'});
  });

  test('the fields are collected once every required one is there, from its own domain', () {
    final fields = [
      _field('SID', cookie: 'SID', domain: '.google.com'),
      _field('OSID', cookie: 'OSID', domain: 'messages.google.com'),
    ];
    // Signed in to Google, not yet to Messages.
    expect(
      collected(
        fields,
        cookiesByDomain: {
          '.google.com': {'SID': 's'},
          'messages.google.com': {'SID': 's'},
        },
        found: {},
        storage: {},
      ),
      isNull,
    );
    expect(
      collected(
        fields,
        cookiesByDomain: {
          '.google.com': {'SID': 's'},
          'messages.google.com': {'SID': 's', 'OSID': 'o'},
        },
        found: {},
        storage: {},
      ),
      {'SID': 's', 'OSID': 'o'},
    );
  });

  test('what the script finds counts, a pattern must match, and the page must have got where it ends', () {
    final token = [_field('botguard_token', special: 'fi.mau.gmessages.botguard_token')];
    expect(collected(token, cookiesByDomain: {}, found: {'botguard_token': '{"token":"t"}'}, storage: {}), {
      'botguard_token': '{"token":"t"}',
    });
    final slack = [_field('auth_token', special: 'fi.mau.slack.auth_token', pattern: r'^xoxc-.+$')];
    expect(collected(slack, cookiesByDomain: {}, found: {'auth_token': 'nope'}, storage: {}), isNull);
    expect(
      collected(
        slack,
        cookiesByDomain: {},
        found: {'auth_token': 'xoxc-1'},
        storage: {},
        at: 'https://slack.com/signin',
        doneAt: r'^https://app\.slack\.com/',
      ),
      isNull,
    );
    expect(
      collected(
        slack,
        cookiesByDomain: {},
        found: {'auth_token': 'xoxc-1'},
        storage: {},
        at: 'https://app.slack.com/client',
        doneAt: r'^https://app\.slack\.com/',
      ),
      {'auth_token': 'xoxc-1'},
    );
  });

  test("the page's script reports what it finds, its own trailing semicolon or not", () {
    final js = reportingScript('(async () => ({a: "1"}))();\n', 'MiscordSignIn');
    expect(js, contains('Promise.resolve(((async () => ({a: "1"}))()))'));
    expect(js, contains('MiscordSignIn.postMessage'));
  });

  testWidgets("a check that needs Miscord's own browser says where to do it, where there's none", (tester) async {
    final client = FakeClient()
      ..bridgeSteps.add(
        BridgeLoginStep(
          process: 'g1',
          stepId: 'fi.mau.gmessages.botguard',
          instructions: "Completing Google's security check",
          ask: BridgeAsk.cookies(
            url: 'https://messages.google.com/web/config',
            script: '(async () => ({}))()',
            fields: [_field('botguard_token', special: 'fi.mau.gmessages.botguard_token')],
            page: const BridgePage(initScript: '', cookies: [], hidden: true, scriptRequired: true, doneAt: ''),
          ),
        ),
      );
    tester.view.physicalSize = const Size(700, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: BridgeLoginDialog(
            client: client,
            bridge: const ChatBridge(
              id: 'gmessages',
              name: 'Google Messages',
              icon: '',
              flows: [BridgeFlow(id: 'google', name: 'Google account', description: '')],
              logins: [],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bridge-page-elsewhere')), findsOneWidget);
    expect(find.byKey(const ValueKey('bridge-field-botguard_token')), findsNothing, reason: 'nothing to paste');
    expect(find.text('Next'), findsNothing);
  });
}
