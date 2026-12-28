import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/auth_redirect.dart';
import 'package:miscord/src/rust/api/auth.dart';
import 'package:miscord/src/rust/api/client.dart';
import 'package:miscord/src/screens/login_screen.dart';
import 'package:miscord/src/session_store.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/discord_moving.dart';
import 'package:miscord/src/widgets/invite_links.dart';

class _Client implements MiscordClient {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Pending implements PendingLogin {
  bool cancelled = false;

  @override
  String url() => 'https://auth.example.org/authorize?state=abc';

  @override
  Future<void> cancel() async => cancelled = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Store extends SessionStore {
  _Store(this.options);

  final Map<String, LoginOptions> options;
  final pending = _Pending();
  final calls = <String>[];

  /// Completes when the browser "comes back" on desktop.
  final finished = Completer<MiscordClient>();

  /// The servers asked about, in order.
  final probed = <String>[];

  @override
  Future<LoginOptions> loginOptions(String server) async {
    probed.add(server);
    return options[server] ?? (throw Exception('no such server'));
  }

  @override
  Future<MiscordClient> login(String homeserver, String username, String password) async {
    calls.add('password $homeserver $username');
    return _Client();
  }

  @override
  Future<PendingLogin> startBrowserLogin(String homeserver, {bool create = false}) async {
    calls.add('${create ? 'create' : 'browser'} $homeserver');
    return pending;
  }

  @override
  Future<Registration> registration(String homeserver) async => const Registration(
    open: true,
    here: true,
    terms: [Policy(name: 'Terms of service', url: 'https://old.example.org/terms')],
  );

  @override
  Future<MiscordClient> register(String homeserver, String username, String password) async {
    calls.add('register $homeserver $username');
    return _Client();
  }

  @override
  Future<PendingLogin> startSsoLogin(String homeserver, {String? provider}) async {
    calls.add('sso $homeserver $provider');
    return pending;
  }

  @override
  Future<MiscordClient> finishBrowserLogin(PendingLogin login, {String? redirect}) {
    calls.add('finish $redirect');
    return redirect != null ? Future.value(_Client()) : finished.future;
  }
}

const _oauth = LoginOptions(
  homeserver: 'https://matrix-client.example.org/',
  oauth: true,
  oauthRegister: true,
  password: false,
  sso: false,
  ssoProviders: [],
  qr: true,
);
const _oauthNoQr = LoginOptions(
  homeserver: 'https://matrix-client.matrix.org/',
  oauth: true,
  oauthRegister: true,
  password: false,
  sso: false,
  ssoProviders: [],
  qr: false,
);
const _both = LoginOptions(
  homeserver: 'https://both.example.org/',
  oauth: true,
  oauthRegister: true,
  password: true,
  sso: false,
  ssoProviders: [],
  qr: true,
);
const _password = LoginOptions(
  homeserver: 'https://old.example.org/',
  oauth: false,
  oauthRegister: false,
  password: true,
  sso: false,
  ssoProviders: [],
  qr: false,
);
const _sso = LoginOptions(
  homeserver: 'https://sso.example.org/',
  oauth: false,
  oauthRegister: false,
  password: false,
  sso: true,
  ssoProviders: [
    SsoProvider(id: 'oidc-github', name: 'GitHub'),
    SsoProvider(id: 'oidc-gitlab', name: 'GitLab'),
  ],
  qr: false,
);
const _nothing = LoginOptions(
  homeserver: 'https://odd.example.org/',
  oauth: false,
  oauthRegister: false,
  password: false,
  sso: false,
  ssoProviders: [],
  qr: false,
);

void main() {
  late List<Uri> opened;
  late List<MiscordClient> loggedIn;

  Future<_Store> pump(
    WidgetTester tester,
    Map<String, LoginOptions> options, {
    RedirectWaiter? redirects,
    Future<DiscordJoinInfo?> Function({required String link})? readDiscordLink,
    Future<InviteInfo?> Function({required String link})? readInviteLink,
  }) async {
    opened = [];
    loggedIn = [];
    final store = _Store(options);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: LoginScreen(
          store: store,
          onLoggedIn: loggedIn.add,
          redirects: redirects,
          openUrl: (url) async {
            opened.add(url);
            return true;
          },
          probeDelay: const Duration(milliseconds: 10),
          readDiscordLink: readDiscordLink ?? ({required link}) async => null,
          readInviteLink: readInviteLink ?? ({required link}) async => null,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  Future<void> server(WidgetTester tester, String name) async {
    if (find.widgetWithText(TextField, 'Homeserver').evaluate().isEmpty) {
      await tester.tap(find.byKey(const ValueKey('server-other')));
      await tester.pumpAndSettle();
    }
    await tester.enterText(find.widgetWithText(TextField, 'Homeserver'), name);
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pumpAndSettle();
  }

  testWidgets('miscord.me and matrix.org are a tap away, any other server typed under Other', (tester) async {
    final store = await pump(tester, {'matrix.org': _oauth, 'miscord.me': _oauth, 'den.example.org': _both});
    expect(find.widgetWithText(TextField, 'Homeserver'), findsNothing, reason: 'nothing to type for these two');
    expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('server-matrix.org'))).selected, isTrue);
    await tester.tap(find.byKey(const ValueKey('server-miscord.me')));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('server-miscord.me'))).selected, isTrue);
    expect(store.probed.last, 'miscord.me');
    expect(find.text('Continue in browser'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('server-other')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Homeserver'), findsOneWidget);
    expect(find.text('Continue in browser'), findsNothing, reason: 'no server yet');
    await server(tester, 'den.example.org');
    expect(store.probed.last, 'den.example.org');
    expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('server-other'))).selected, isTrue);
  });

  testWidgets('a Discord person\'s link fills in the server and is claimed once in', (tester) async {
    final read = <String>[];
    await pump(
      tester,
      {'matrix.org': _oauth, 'den.example.org': _both},
      readDiscordLink: ({required link}) async {
        read.add(link);
        return const DiscordJoinInfo(
          code: 'c0de',
          server: 'den.example.org',
          guild: 'The Den',
          name: 'Mira',
          avatarUrl: '',
          registrationToken: 'tok3n',
          claimed: false,
        );
      },
    );
    addTearDown(() => pendingDiscordClaim.value = null);
    await server(tester, 'https://matrix.den.example.org/discord/join/c0de');
    expect(read, ['https://matrix.den.example.org/discord/join/c0de']);
    expect(find.widgetWithText(TextField, 'den.example.org'), findsOneWidget);
    expect(find.text('Joining The Den as Mira'), findsOneWidget);
    expect(find.text('tok3n', findRichText: true), findsNothing);
    expect(find.textContaining('tok3n', findRichText: true), findsOneWidget);
    expect(find.text('Continue in browser'), findsOneWidget, reason: 'the server it named, asked as usual');
    expect(pendingDiscordClaim.value, 'c0de');

    await server(tester, 'matrix.org');
    expect(find.text('Joining The Den as Mira'), findsNothing);
    expect(pendingDiscordClaim.value, isNull, reason: 'another server: not that link any more');
  });

  testWidgets('an invite link fills in its server and is used once in', (tester) async {
    await pump(
      tester,
      {'matrix.org': _oauth, 'den.example.org': _both},
      readInviteLink: ({required link}) async => InviteInfo(
        code: 'AbCdEf2345',
        link: link.trim(),
        server: 'den.example.org',
        space: '!den:den.example.org',
        name: 'The Den',
        topic: '',
        members: 4,
        inviterName: 'Mira',
        registrationToken: 'tok3n',
      ),
    );
    addTearDown(() => pendingInviteLink.value = null);
    await server(tester, 'https://matrix.den.example.org/invite/AbCdEf2345');
    expect(find.widgetWithText(TextField, 'den.example.org'), findsOneWidget);
    expect(find.text('Joining The Den'), findsOneWidget);
    expect(find.textContaining('Mira invited you'), findsOneWidget);
    expect(find.textContaining('tok3n', findRichText: true), findsOneWidget);
    expect(find.text('Continue in browser'), findsOneWidget);
    expect(pendingInviteLink.value, 'https://matrix.den.example.org/invite/AbCdEf2345');

    await server(tester, 'matrix.org');
    expect(find.text('Joining The Den'), findsNothing);
    expect(pendingInviteLink.value, isNull, reason: 'another server: not that link any more');
  });

  testWidgets('an OAuth server signs in through the browser (desktop)', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final store = await pump(tester, {'matrix.org': _oauth});
    expect(find.text('Continue in browser'), findsOneWidget);
    expect(find.text('Password'), findsNothing);
    expect(find.text('Use a password instead'), findsNothing);

    await tester.tap(find.text('Continue in browser'));
    await tester.pump();
    await tester.pump();
    expect(opened.single.host, 'auth.example.org');
    expect(find.text('Finish signing in in your browser'), findsOneWidget);
    expect(store.calls, ['browser https://matrix-client.example.org/', 'finish null']);

    final client = _Client();
    store.finished.complete(client);
    await tester.pumpAndSettle();
    expect(loggedIn, [client]);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('on Android the redirect URL finishes the sign-in', (tester) async {
    final redirect = Completer<String>();
    final store = await pump(tester, {'matrix.org': _oauth}, redirects: (next: () => redirect.future, cancel: () {}));
    await tester.tap(find.text('Continue in browser'));
    await tester.pump();
    expect(store.calls, ['browser https://matrix-client.example.org/']);

    redirect.complete('com.github.superfes.miscord:/callback?code=x&state=abc');
    await tester.pumpAndSettle();
    expect(store.calls.last, 'finish com.github.superfes.miscord:/callback?code=x&state=abc');
    expect(loggedIn, hasLength(1));
  });

  testWidgets('cancelling goes back to the form', (tester) async {
    final redirect = Completer<String>();
    final store = await pump(
      tester,
      {'matrix.org': _oauth},
      redirects: (next: () => redirect.future, cancel: () => redirect.completeError(const AuthRedirectCancelled())),
    );
    await tester.tap(find.text('Continue in browser'));
    await tester.pump();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(store.pending.cancelled, isTrue);
    expect(find.text('Continue in browser'), findsOneWidget);
    expect(find.textContaining('didn\'t finish'), findsNothing);
    expect(loggedIn, isEmpty);
  });

  testWidgets('signing in with a QR code is offered only where the server keeps its rendezvous', (tester) async {
    await pump(tester, {'matrix.org': _oauthNoQr, 'miscord.me': _oauth});
    await server(tester, 'matrix.org');
    expect(find.text('Continue in browser'), findsOneWidget);
    expect(find.byIcon(Icons.qr_code_2_rounded), findsNothing);
    await server(tester, 'miscord.me');
    expect(find.byIcon(Icons.qr_code_2_rounded), findsOneWidget);
  });

  testWidgets('a password-only server asks for a password', (tester) async {
    final store = await pump(tester, {'matrix.org': _oauth, 'old.example.org': _password});
    await server(tester, 'old.example.org');
    expect(find.text('Continue in browser'), findsNothing);
    await tester.enterText(find.widgetWithText(TextField, 'Username'), 'mira');
    await tester.enterText(find.widgetWithText(TextField, 'Password'), 'hunter2');
    await tester.tap(find.text('Log In'));
    await tester.pumpAndSettle();
    expect(store.calls, ['password https://old.example.org/ mira']);
    expect(loggedIn, hasLength(1));
  });

  testWidgets('a server with both can switch to a password and back', (tester) async {
    await pump(tester, {'matrix.org': _both});
    await tester.tap(find.text('Use a password instead'));
    await tester.pump();
    expect(find.widgetWithText(TextField, 'Password'), findsOneWidget);
    await tester.tap(find.text('Sign in with the browser instead'));
    await tester.pump();
    expect(find.text('Continue in browser'), findsOneWidget);
  });

  testWidgets('unreachable servers, and ones with no way in we know, say so', (tester) async {
    await pump(tester, {'matrix.org': _oauth, 'odd.example.org': _nothing});
    await server(tester, 'nowhere.invalid');
    expect(find.textContaining('Couldn\'t reach nowhere.invalid'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);

    await server(tester, 'odd.example.org');
    expect(find.textContaining('no way to sign in that Miscord knows'), findsOneWidget);
    expect(find.text('Continue in browser'), findsNothing);
  });

  testWidgets('an OAuth server makes accounts in the browser', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final store = await pump(tester, {'matrix.org': _oauth});
    await tester.tap(find.text('Create an account'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Finish signing in in your browser'), findsOneWidget);
    expect(store.calls.first, 'create https://matrix-client.example.org/');
    store.finished.complete(_Client());
    await tester.pumpAndSettle();
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a password server signs up here, once its terms are agreed to', (tester) async {
    final store = await pump(tester, {'matrix.org': _oauth, 'old.example.org': _password});
    await server(tester, 'old.example.org');
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    expect(find.text('Terms of service'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Username'), 'newbie');
    await tester.enterText(find.widgetWithText(TextField, 'Password'), 'hunter2');
    await tester.pump();
    final create = find.widgetWithText(FilledButton, 'Create account');
    expect(tester.widget<FilledButton>(create).onPressed, isNull, reason: 'not before agreeing');
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(store.calls, ['register https://old.example.org/ newbie']);
    expect(loggedIn, hasLength(1));
  });

  testWidgets('a single sign-on server offers its identity providers', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final store = await pump(tester, {'matrix.org': _oauth, 'sso.example.org': _sso});
    await server(tester, 'sso.example.org');
    expect(find.text('Continue with GitHub'), findsOneWidget);
    expect(find.text('Continue with GitLab'), findsOneWidget);
    await tester.tap(find.text('Continue with GitLab'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Finish signing in in your browser'), findsOneWidget);
    expect(store.calls, ['sso https://sso.example.org/ oidc-gitlab', 'finish null']);
    final client = _Client();
    store.finished.complete(client);
    await tester.pumpAndSettle();
    expect(loggedIn, [client]);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a sign-out notice shows above the form', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: LoginScreen(
          store: _Store({'matrix.org': _oauth}),
          onLoggedIn: (_) {},
          notice: 'You were signed out.',
          openUrl: (_) async => true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('You were signed out.'), findsOneWidget);
  });

  testWidgets('adding an account, Back returns to the one open, as the back key does', (tester) async {
    var cancelled = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: LoginScreen(
          store: _Store({'matrix.org': _oauth}),
          onLoggedIn: (_) {},
          onCancel: () => cancelled++,
          openUrl: (_) async => true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Add an account'), findsOneWidget);
    await tester.tap(find.byTooltip('Back'));
    expect(cancelled, 1);
    await tester.binding.handlePopRoute();
    expect(cancelled, 2);
  });
}
