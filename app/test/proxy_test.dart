import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/proxy.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/proxy_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('as the core takes it, names resolved by the proxy', () {
    expect(const ProxySettings().url, isNull);
    expect(const ProxySettings(mode: ProxyMode.tor).url, 'socks5h://127.0.0.1:9050');
    expect(const ProxySettings(mode: ProxyMode.tor, torPort: 9150).url, 'socks5h://127.0.0.1:9150');
    expect(
      const ProxySettings(
        mode: ProxyMode.other,
        kind: ProxyKind.http,
        host: ' proxy.example ',
        port: 3128,
        user: 'me',
        password: 'p@ss',
      ).url,
      'http://me:p%40ss@proxy.example:3128',
    );
    expect(const ProxySettings(mode: ProxyMode.other, host: '::1', port: 1080).url, 'socks5h://[::1]:1080');
    expect(const ProxySettings(mode: ProxyMode.other, port: 1080).problem, isNotNull);
    expect(const ProxySettings(mode: ProxyMode.other, host: 'p').problem, isNotNull);
    expect(const ProxySettings(mode: ProxyMode.tor, torPort: 0).problem, isNotNull);
  });

  test('the app\'s requests go through the relay, or nowhere', () {
    final relay = Uri.parse('http://miscord:secret@127.0.0.1:4567');
    expect(findProxyFor(Uri.parse('https://matrix.org/x'), relay), 'PROXY miscord:secret@127.0.0.1:4567');
    expect(findProxyFor(Uri.parse('http://localhost:8008/x'), relay), 'DIRECT');
    // Without the relay, a dead end rather than around it.
    expect(findProxyFor(Uri.parse('https://matrix.org/x'), null), 'PROXY 127.0.0.1:9');
  });

  test('saved: the address with the settings, the login in the keychain', () async {
    const settings = ProxySettings(
      mode: ProxyMode.other,
      kind: ProxyKind.http,
      host: 'proxy.example',
      port: 3128,
      user: 'me',
      password: 'secret',
      callsDirect: true,
    );
    await settings.save();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('proxy'), isNot(contains('secret')));
    expect(await ProxySettings.load(), settings);

    await const ProxySettings(mode: ProxyMode.tor).save();
    expect(await ProxySettings.load(), const ProxySettings(mode: ProxyMode.tor));
    expect(await const FlutterSecureStorage().read(key: 'proxy_login'), isNull);
  });

  test('unreadable, but set: never around it', () async {
    SharedPreferences.setMockInitialValues({'proxy': '{not json'});
    final settings = await ProxySettings.load();
    expect(settings.on, isTrue);
    expect(settings.url, 'socks5h://127.0.0.1:9');
  });

  Future<List<String>> pumpSection(
    WidgetTester tester, {
    bool appliesNow = false,
    Future<Duration> Function(ProxySettings, String)? check,
  }) async {
    final log = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProxySection(
              server: 'example.org',
              appliesNow: appliesNow,
              inUse: const ProxySettings(),
              load: () async => const ProxySettings(),
              save: (s, {required now}) async => log.add('save ${s.url} calls=${s.callsDirect} now=$now'),
              check:
                  check ??
                  (s, server) async {
                    log.add('check ${s.url} $server');
                    return const Duration(milliseconds: 120);
                  },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return log;
  }

  testWidgets('Tor, tried and saved; a restart puts it in place', (tester) async {
    final log = await pumpSection(tester);
    expect(find.text('Test'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('proxy-tor')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tor-port')), findsOneWidget);
    await tester.tap(find.text('Test'));
    await tester.pumpAndSettle();
    expect(find.text('Reached example.org through it in 120 ms.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('calls-direct')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(log, ['check socks5h://127.0.0.1:9050 example.org', 'save socks5h://127.0.0.1:9050 calls=true now=false']);
    expect(find.textContaining('Restart Miscord to use it'), findsOneWidget);
  });

  testWidgets('another proxy needs its address and port; a failure is said', (tester) async {
    final log = await pumpSection(
      tester,
      appliesNow: true,
      check: (_, _) async => throw Exception('connection refused'),
    );
    await tester.tap(find.byKey(const ValueKey('proxy-other')));
    await tester.pumpAndSettle();
    FilledButton save() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'));
    expect(save().onPressed, isNull);
    await tester.tap(find.text('HTTP'));
    await tester.enterText(find.byKey(const ValueKey('proxy-host')), 'proxy.example');
    await tester.pump();
    expect(find.text('Fill in the proxy\'s port.'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('proxy-port')), '3128');
    await tester.pump();
    expect(save().onPressed, isNotNull);

    await tester.ensureVisible(find.text('Test'));
    await tester.tap(find.text('Test'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Couldn\'t reach example.org through it'), findsOneWidget);
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(log, ['save http://proxy.example:3128 calls=false now=true']);
    expect(find.text('Saved.'), findsOneWidget);
  });
}
