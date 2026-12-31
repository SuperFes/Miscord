import 'package:flutter/foundation.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge.dart' show AnyhowException;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/chat_app_settings_page.dart';
import 'package:miscord/src/widgets/chat_apps_settings.dart';

import 'screenshots/fake_client.dart';

/// A cookie Google Messages' bridge asks for.
BridgeField _cookie(String name, String domain) => BridgeField(
  id: name,
  kind: 'cookie',
  name: name,
  description: '',
  defaultValue: '',
  optional: false,
  pattern: '',
  options: const [],
  cookie: name,
  cookieDomain: domain,
  localStorage: '',
  special: '',
);

const _page = BridgePage(initScript: '', cookies: [], hidden: false, scriptRequired: false, doneAt: '');

final _googleStep = BridgeLoginStep(
  process: 'g1',
  stepId: 'fi.mau.gmessages.google_account',
  instructions: 'Enter a JSON object with your cookies, or a cURL command copied from browser devtools.',
  ask: BridgeAsk.cookies(
    url: 'https://accounts.google.com/AccountChooser?continue=https://messages.google.com/web/config',
    script: '',
    fields: [_cookie('SID', '.google.com'), _cookie('HSID', '.google.com'), _cookie('OSID', 'messages.google.com')],
    page: _page,
  ),
);

const _gmessages = ChatBridge(
  id: 'gmessages',
  name: 'Google Messages',
  icon: '',
  flows: [
    BridgeFlow(id: 'google', name: 'Google account', description: 'Sign in with your Google account'),
    BridgeFlow(id: 'qr', name: 'QR', description: 'Pair by scanning a QR code on your phone'),
  ],
  logins: [],
);

/// Turns down the first cookies it's given, as the bridge does an account
/// Google won't pair, and drops that sign-in.
class _Refusing extends FakeClient {
  var refused = false;

  @override
  Future<BridgeLoginStep> answerBridgeCookies({
    required String bridge,
    required String process,
    required String stepId,
    required Map<String, String> values,
  }) async {
    if (!refused) {
      refused = true;
      bridgeLog.add('refused $process');
      throw AnyhowException("That Google Account doesn't seem to have permission to use Google Messages for Web");
    }
    return super.answerBridgeCookies(bridge: bridge, process: process, stepId: stepId, values: values);
  }
}

Future<void> _open(WidgetTester tester, FakeClient client) async {
  tester.view.physicalSize = const Size(700, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(
        body: BridgeLoginDialog(client: client, bridge: _gmessages),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('cookies are found in a cURL command, a Cookie header or a plain list', () {
    const want = {'SID': 'a.b=', 'HSID': 'x%2Fy', 'OSID': 'o'};
    // Chrome's, for a shell.
    expect(
      cookiesIn(
        "curl 'https://messages.google.com/web/config' \\\n  -H 'accept: */*' \\\n"
        "  -b 'SID=a.b=; HSID=x%2Fy; OSID=o' \\\n  -H 'user-agent: Mozilla/5.0'",
      ),
      want,
    );
    // Firefox's, and with a shell's \$'…' quoting.
    expect(cookiesIn("curl 'https://x' -H 'Cookie: SID=a.b=; HSID=x%2Fy; OSID=o'"), want);
    expect(cookiesIn(r"curl 'https://x' -H $'cookie: SID=a.b=; HSID=x%2Fy; OSID=o'"), want);
    // Windows' cmd.
    expect(cookiesIn('curl ^"https://x^" -b ^"SID=a.b=; HSID=x^%2Fy; OSID=o^"'), want);
    // A header, or the list alone.
    expect(cookiesIn('Cookie: SID=a.b=; HSID=x%2Fy; OSID=o'), want);
    expect(cookiesIn('SID=a.b=; HSID=x%2Fy; OSID=o'), want);
    // Not cookies.
    expect(cookiesIn('{"SID": "a"}'), isEmpty);
    expect(cookiesIn('g.a000xyz='), isEmpty);
  });

  testWidgets('a cURL pasted into any box fills every cookie in', (tester) async {
    final client = FakeClient()..bridgeSteps.add(_googleStep);
    await _open(tester, client);
    await tester.tap(find.byKey(const ValueKey('bridge-way-google')));
    await tester.pumpAndSettle();
    expect(find.textContaining('right-click a request to messages.google.com'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('bridge-field-HSID')),
      "curl 'https://messages.google.com/web/config' -b 'SID=s1; HSID=h%2F1; OSID=o1; NID=n'",
    );
    await tester.pump();
    String box(String id) => tester.widget<TextField>(find.byKey(ValueKey('bridge-field-$id'))).controller!.text;
    expect([box('SID'), box('HSID'), box('OSID')], ['s1', 'h%2F1', 'o1']);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(client.bridgeLog.last, 'cookies fi.mau.gmessages.google_account SID=s1,HSID=h/1,OSID=o1');
  });

  testWidgets('a step the bridge turns down starts over, saying why, instead of answering a sign-in it dropped', (
    tester,
  ) async {
    final client = _Refusing()..bridgeSteps.add(_googleStep);
    await _open(tester, client);
    await tester.tap(find.byKey(const ValueKey('bridge-way-google')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('bridge-field-SID')), 'SID=s; HSID=h; OSID=o');
    await tester.pump();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.textContaining('permission to use Google Messages for Web'), findsOneWidget);
    expect(find.text('How would you like to sign in?'), findsOneWidget, reason: 'back to the ways in');
    expect(client.bridgeLog, ['start gmessages google', 'refused g1', 'cancel g1']);
  });

  testWidgets('on a computer the QR code comes first; on a phone, last, saying another phone scans it', (tester) async {
    Iterable<String> ways() =>
        tester.widgetList<ListTile>(find.byType(ListTile)).map((t) => (t.key! as ValueKey<String>).value);

    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await _open(tester, FakeClient());
    expect(ways(), ['bridge-way-qr', 'bridge-way-google']);
    expect(find.textContaining('needs another phone'), findsNothing);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await _open(tester, FakeClient());
    expect(ways(), ['bridge-way-google', 'bridge-way-qr']);
    expect(find.textContaining('needs another phone'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('signed out, an app offers signing that login back in, and removing the chats it left', (tester) async {
    tester.view.physicalSize = const Size(700, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = FakeClient()
      ..bridgesOffered = ['gmessages']
      ..bridges['gmessages'] = const ChatBridge(
        id: 'gmessages',
        name: 'Google Messages',
        icon: '',
        flows: [BridgeFlow(id: 'qr', name: 'QR', description: '')],
        logins: [BridgeLogin(id: 'g1', name: 'Pixel', state: 'BAD_CREDENTIALS', working: false)],
      )
      ..bridgeChats['gmessages'] = 7;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(body: ChatAppsSettings(client: client)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('7 chats from Google Messages'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('bridge-sign-in-again-g1')));
    await tester.pumpAndSettle();
    expect(client.bridgeLog, contains('start gmessages qr again g1'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('bridge-leave-chats-gmessages')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bridge-leave-chats-sure')));
    await tester.pumpAndSettle();
    expect(client.bridgeLog, contains('leave gmessages'));
    expect(find.text('Left 7 chats.'), findsOneWidget);
    expect(find.textContaining('from Google Messages still'), findsNothing);
  });

  testWidgets("an app's own settings: Google Messages stays out of DMs till chosen, and its choices are kept", (
    tester,
  ) async {
    tester.view.physicalSize = const Size(700, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = FakeClient();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ChatAppSettingsView(client: client, bridge: _gmessages),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final dms = tester.widget<SegmentedButton<ChatAppDms>>(find.byKey(const ValueKey('chat-app-dms')));
    expect(dms.selected, {ChatAppDms.none});

    await tester.tap(find.text('Ones I pick'));
    await tester.pumpAndSettle();
    expect(client.bridgeLog.last, 'settings gmessages picked rail true receipts true typing true');

    await tester.tap(find.byKey(const ValueKey('chat-app-receipts')));
    await tester.pumpAndSettle();
    expect(client.bridgeLog.last, 'settings gmessages picked rail true receipts false typing true');

    // Off the server list, every chat goes to Direct Messages.
    await tester.tap(find.byKey(const ValueKey('chat-app-rail')));
    await tester.pumpAndSettle();
    expect(client.bridgeLog.last, 'settings gmessages picked rail false receipts false typing true');
    final off = tester.widget<SegmentedButton<ChatAppDms>>(find.byKey(const ValueKey('chat-app-dms')));
    expect(off.selected, {ChatAppDms.all});
    expect(off.onSelectionChanged, isNull);
  });
}
