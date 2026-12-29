import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'qr_login_dialog.dart';
import '../auth_redirect.dart';
import '../rust/api/auth.dart';
import '../rust/api/client.dart';
import '../session_store.dart';
import '../theme.dart';
import '../errors.dart';
import '../proxy.dart' show proxyInUse;
import '../widgets/proxy_settings.dart';
import '../widgets/discord_moving.dart';
import '../widgets/invite_links.dart';
import '../l10n.dart';

/// Waits for the browser to send the app back after signing in; null on
/// desktop, where the Rust side listens on localhost itself.
typedef RedirectWaiter = ({Future<String> Function() next, void Function() cancel});

RedirectWaiter? get _platformRedirects =>
    defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS
    ? (next: AuthRedirects.next, cancel: AuthRedirects.cancel)
    : null;

Future<bool> _openExternally(Uri url) => launchUrl(url, mode: LaunchMode.externalApplication);

class LoginScreen extends StatefulWidget {
  LoginScreen({
    super.key,
    required this.store,
    required this.onLoggedIn,
    this.notice,
    this.onCancel,
    RedirectWaiter? redirects,
    Future<bool> Function(Uri url)? openUrl,
    this.probeDelay = const Duration(milliseconds: 600),
    this.readDiscordLink = discordJoinInfo,
    this.readInviteLink = inviteLinkInfo,
  }) : redirects = redirects ?? _platformRedirects,
       openUrl = openUrl ?? _openExternally;

  final SessionStore store;
  final ValueChanged<MiscordClient> onLoggedIn;

  /// Shown above the form, e.g. why the user was signed out.
  final String? notice;

  /// Back to the account that's open, when this adds another; Back does
  /// the same.
  final VoidCallback? onCancel;

  final RedirectWaiter? redirects;
  final Future<bool> Function(Uri url) openUrl;

  /// How long typing in the homeserver field pauses before asking it how
  /// to sign in.
  final Duration probeDelay;

  /// Reads a Discord person's link to a server, pasted as the homeserver.
  final Future<DiscordJoinInfo?> Function({required String link}) readDiscordLink;

  /// Reads an invite link pasted as the homeserver.
  final Future<InviteInfo?> Function({required String link}) readInviteLink;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _homeserver = TextEditingController(text: 'matrix.org');
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  /// What the server in the field offers; null until it answers.
  LoginOptions? _options;
  bool _probing = false;
  String? _probeError;
  Timer? _probeTimer;

  /// Ignores answers for a server that has since been replaced.
  int _probe = 0;

  /// The Discord server a link pasted as the homeserver joins, once in.
  DiscordJoinInfo? _discordJoin;
  InviteInfo? _inviteJoin;

  /// The user chose a password over the browser.
  bool _usePassword = false;

  /// A browser sign-in that hasn't come back yet.
  PendingLogin? _pending;

  /// Making an account on a server without OAuth, and what that takes
  /// there (null while it's being asked).
  bool _signingUp = false;
  Registration? _registration;
  bool _agreed = false;

  @override
  void initState() {
    super.initState();
    _probeNow();
  }

  @override
  void dispose() {
    _probeTimer?.cancel();
    final pending = _pending;
    if (pending != null) _cancelBrowser(pending);
    _homeserver.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  String get _server => _homeserver.text.trim();

  /// The servers offered with a tap, so nobody types them.
  static const _known = ['miscord.me', 'matrix.org'];

  /// Typing a server of one's own, under Other.
  bool _other = false;

  bool get _typing => _other || !_known.contains(_server);

  void _pick(String? server) {
    setState(() => _other = server == null);
    _homeserver.text = server ?? '';
    _onServerChanged(_homeserver.text);
    if (server != null) _probeNow();
  }

  void _onServerChanged(String _) {
    _probeTimer?.cancel();
    if (_discordJoin case final join? when _server != join.server) {
      _discordJoin = null;
      pendingDiscordClaim.value = null;
    }
    if (_inviteJoin case final join? when _server != join.server) {
      _inviteJoin = null;
      pendingInviteLink.value = null;
    }
    setState(() {
      _options = null;
      _probeError = null;
      _error = null;
      _signingUp = false;
      _registration = null;
      _probing = _server.isNotEmpty;
    });
    if (_server.isNotEmpty) _probeTimer = Timer(widget.probeDelay, _probeNow);
  }

  Future<void> _probeNow() async {
    _probeTimer?.cancel();
    final server = _server;
    final probe = ++_probe;
    if (server.isEmpty) return;
    setState(() {
      _probing = true;
      _probeError = null;
    });
    // A Discord person's own link: its server, and the server it joins.
    if (discordJoinCode(server) != null) {
      try {
        final info = await widget.readDiscordLink(link: server);
        if (!mounted || probe != _probe) return;
        if (info == null) throw StateError('it isn\'t a link to a server');
        _homeserver.text = info.server;
        pendingDiscordClaim.value = info.code;
        if (info.registrationToken case final token? when !info.claimed) {
          unawaited(Clipboard.setData(ClipboardData(text: token)));
        }
        setState(() => _discordJoin = info);
        return await _probeNow();
      } catch (e) {
        if (!mounted || probe != _probe) return;
        setState(() {
          _probing = false;
          _probeError = 'Couldn\'t read that link: ${errorText(e)}';
        });
        return;
      }
    }
    // An invite link: its server to sign in on, and the server it joins.
    if (inviteLinkCode(server) != null) {
      try {
        final info = await widget.readInviteLink(link: server);
        if (!mounted || probe != _probe) return;
        if (info == null) throw StateError('it isn\'t an invite link');
        _homeserver.text = info.server;
        pendingInviteLink.value = info.link;
        if (info.registrationToken case final token?) {
          unawaited(Clipboard.setData(ClipboardData(text: token)));
        }
        setState(() => _inviteJoin = info);
        return await _probeNow();
      } catch (e) {
        if (!mounted || probe != _probe) return;
        setState(() {
          _probing = false;
          _probeError = 'Couldn\'t read that link: ${errorText(e)}';
        });
        return;
      }
    }
    try {
      final options = await widget.store.loginOptions(server);
      if (!mounted || probe != _probe) return;
      setState(() {
        _options = options;
        _probing = false;
      });
    } catch (e) {
      if (!mounted || probe != _probe) return;
      setState(() {
        _probing = false;
        _probeError = 'Couldn\'t reach $server. Check the address and your connection.';
      });
      debugPrint('login options for $server: $e');
    }
  }

  Future<void> _passwordLogin() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final client = await widget.store.login(_options?.homeserver ?? _server, _username.text.trim(), _password.text);
      widget.onLoggedIn(client);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Signs in in the browser: through OAuth 2.0, or with [sso] the older
  /// single sign-on, at [provider] if the server offers a choice.
  Future<void> _browserLogin({bool sso = false, SsoProvider? provider, bool create = false}) async {
    final options = _options;
    if (options == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    PendingLogin? login;
    try {
      login = sso
          ? await widget.store.startSsoLogin(options.homeserver, provider: provider?.id)
          : await widget.store.startBrowserLogin(options.homeserver, create: create);
      if (!mounted) {
        unawaited(login.cancel());
        return;
      }
      setState(() => _pending = login);
      await _openBrowser(login);
      final redirect = await widget.redirects?.next();
      if (!mounted || _pending != login) return;
      final client = await widget.store.finishBrowserLogin(login, redirect: redirect);
      if (!mounted) return;
      _pending = null;
      widget.onLoggedIn(client);
    } on AuthRedirectCancelled {
      // The user gave up; _cancel has reset the screen.
    } catch (e) {
      // Cancelling makes the waiting finish fail; that's not an error.
      if (mounted && (login == null || _pending == login)) {
        setState(() {
          _pending = null;
          _error = context.l.signInDidntFinish(errorText(e));
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Signs in by showing a QR code to a device already signed in.
  Future<void> _qrLogin() async {
    final options = _options;
    if (options == null) return;
    final client = await showDialog<MiscordClient>(
      context: context,
      barrierDismissible: false,
      builder: (_) => QrLoginDialog(
        start: () => widget.store.startQrLogin(options.homeserver),
        startScanned: widget.store.startScannedQrLogin,
        onSignedIn: widget.store.save,
      ),
    );
    if (client != null && mounted) widget.onLoggedIn(client);
  }

  /// Shows the sign-up form, once the server says what it takes.
  Future<void> _startSignUp() async {
    final options = _options;
    if (options == null) return;
    setState(() {
      _signingUp = true;
      _registration = null;
      _agreed = false;
      _error = null;
    });
    try {
      final registration = await widget.store.registration(options.homeserver);
      if (mounted && _options == options) setState(() => _registration = registration);
    } catch (e) {
      if (mounted) setState(() => _error = context.l.couldntAskAboutSigningUp(_hostOf(_server), errorText(e)));
    }
  }

  Future<void> _signUp() async {
    final options = _options;
    if (options == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final client = await widget.store.register(options.homeserver, _username.text.trim(), _password.text);
      widget.onLoggedIn(client);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openBrowser(PendingLogin login) async {
    final url = Uri.parse(login.url());
    if (!await widget.openUrl(url) && mounted) {
      setState(() => _error = context.l.couldntOpenABrowserOpenThis(url));
    }
  }

  void _cancel() {
    final pending = _pending;
    if (pending == null) return;
    setState(() {
      _pending = null;
      _busy = false;
    });
    _cancelBrowser(pending);
  }

  void _cancelBrowser(PendingLogin pending) {
    widget.redirects?.cancel();
    unawaited(pending.cancel());
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final onCancel = widget.onCancel;
    final screen = Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [c.rail, Color.lerp(c.rail, c.accent, 0.35)!],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: ShapeDecoration(
                  color: c.sidebar,
                  shape: context.shapes.surface(16),
                  shadows: const [BoxShadow(color: Color(0x66000000), blurRadius: 40, offset: Offset(0, 16))],
                ),
                child: AutofillGroup(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        onCancel == null ? context.l.welcomeToMiscord : context.l.addAnAccount,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: c.text, fontSize: 24, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        context.l.signInWithYourMatrixAccount,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: c.textMuted),
                      ),
                      if (widget.notice case final notice?) ...[
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: ShapeDecoration(color: c.elevated, shape: context.shapes.control()),
                          child: Text(notice, style: TextStyle(color: c.text, fontSize: 13)),
                        ),
                      ],
                      const SizedBox(height: 24),
                      if (_pending != null) ..._waiting(c) else ..._form(c),
                      if (_error case final error?) ...[
                        const SizedBox(height: 12),
                        SelectableText(error, style: TextStyle(color: c.mention)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (onCancel == null) return screen;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) onCancel();
      },
      child: Stack(
        children: [
          screen,
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: IconButton(
                tooltip: context.l.back,
                onPressed: onCancel,
                icon: Icon(Icons.arrow_back_rounded, color: c.text),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _form(MiscordColors c) {
    final options = _options;
    if (_signingUp && options != null) return _signUpForm(c);
    final passwordChosen = _usePassword && (options?.password ?? false);
    final browser = options != null && options.oauth && !passwordChosen;
    final sso = options != null && !options.oauth && options.sso && !passwordChosen;
    final password = options != null && options.password && !browser && !sso;
    Widget browserButton(String label, VoidCallback onPressed) => FilledButton.icon(
      onPressed: _busy ? null : onPressed,
      icon: _busy
          ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.open_in_new_rounded, size: 18),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
    );
    return [
      if (_discordJoin case final join?) ...[DiscordJoinCard(info: join), const SizedBox(height: 12)],
      if (_inviteJoin case final join?) ...[InviteJoinCard(info: join), const SizedBox(height: 12)],
      Text(context.l.homeserver, style: TextStyle(color: c.textMuted, fontSize: 13)),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final known in _known)
            ChoiceChip(
              key: ValueKey('server-$known'),
              label: Text(known),
              selected: !_typing && _server == known,
              onSelected: _busy ? null : (_) => _pick(known),
            ),
          ChoiceChip(
            key: const ValueKey('server-other'),
            label: Text(context.l.otherServer),
            selected: _typing,
            onSelected: _busy ? null : (_) => _typing ? null : _pick(null),
          ),
        ],
      ),
      if (_typing) ...[
        const SizedBox(height: 12),
        TextField(
          controller: _homeserver,
          autofocus: _other && _server.isEmpty,
          enabled: !_busy,
          onChanged: _onServerChanged,
          onSubmitted: (_) => _probeNow(),
          decoration: InputDecoration(
            labelText: context.l.homeserver,
            suffixIcon: _probing
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : null,
          ),
          keyboardType: TextInputType.url,
          autocorrect: false,
        ),
      ],
      if (_probeError case final error?) ...[
        const SizedBox(height: 12),
        Text(error, style: TextStyle(color: c.mention, fontSize: 13)),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: _probeNow, child: Text(context.l.tryAgain)),
      ] else if (options == null) ...[
        const SizedBox(height: 20),
        FilledButton(onPressed: null, child: Text(context.l.continueLabel)),
      ] else if (browser) ...[
        const SizedBox(height: 12),
        Text(context.l.signsYouInOnItsOwn(_hostOf(_server)), style: TextStyle(color: c.textMuted, fontSize: 13)),
        const SizedBox(height: 20),
        browserButton(context.l.continueInBrowser, _browserLogin),
        if (options.qr)
          TextButton.icon(
            onPressed: _busy ? null : _qrLogin,
            icon: const Icon(Icons.qr_code_2_rounded, size: 18),
            label: Text(context.l.signInWithAQrCode),
          ),
        if (options.password)
          TextButton(
            onPressed: _busy ? null : () => setState(() => _usePassword = true),
            child: Text(context.l.useAPasswordInstead),
          ),
      ] else if (sso) ...[
        const SizedBox(height: 12),
        Text(context.l.signsYouInOnItsOwn(_hostOf(_server)), style: TextStyle(color: c.textMuted, fontSize: 13)),
        const SizedBox(height: 20),
        if (options.ssoProviders.isEmpty)
          browserButton(context.l.continueInBrowser, () => _browserLogin(sso: true))
        else
          for (final (i, provider) in options.ssoProviders.indexed) ...[
            if (i > 0) const SizedBox(height: 8),
            browserButton(context.l.continueWith(provider.name), () => _browserLogin(sso: true, provider: provider)),
          ],
        if (options.password)
          TextButton(
            onPressed: _busy ? null : () => setState(() => _usePassword = true),
            child: Text(context.l.useAPasswordInstead),
          ),
      ] else if (password) ...[
        const SizedBox(height: 12),
        TextField(
          controller: _username,
          enabled: !_busy,
          decoration: InputDecoration(labelText: context.l.username),
          autofillHints: const [AutofillHints.username],
          autocorrect: false,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _password,
          enabled: !_busy,
          decoration: InputDecoration(labelText: context.l.password),
          autofillHints: const [AutofillHints.password],
          obscureText: true,
          onSubmitted: (_) => _busy ? null : _passwordLogin(),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _passwordLogin,
          child: _busy
              ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(context.l.logIn, style: TextStyle(fontWeight: FontWeight.w700)),
        ),
        if (options.oauth || options.sso)
          TextButton(
            onPressed: _busy ? null : () => setState(() => _usePassword = false),
            child: Text(context.l.signInWithTheBrowserInstead),
          ),
      ] else ...[
        const SizedBox(height: 12),
        Text(context.l.offersNoWayToSignIn(_hostOf(_server)), style: TextStyle(color: c.textMuted, fontSize: 13)),
      ],
      if (options != null && (options.oauthRegister || (!options.oauth && options.password))) ...[
        const SizedBox(height: 4),
        TextButton(
          onPressed: _busy ? null : () => options.oauthRegister ? _browserLogin(create: true) : _startSignUp(),
          child: Text(context.l.createAnAccount),
        ),
      ],
      // Before any account's signed in: with one, Settings has it.
      if (widget.onCancel == null) ...[
        const SizedBox(height: 4),
        TextButton.icon(
          key: const ValueKey('login-proxy'),
          onPressed: _busy ? null : _proxy,
          icon: const Icon(Icons.vpn_lock_outlined, size: 18),
          label: Text(proxyInUse.on ? context.l.proxyOn : context.l.useAProxyOrTor),
        ),
      ],
    ];
  }

  Future<void> _proxy() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l.proxy),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: ProxySection(server: _server.isEmpty ? 'matrix.org' : _server, appliesNow: true),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.done))],
      ),
    );
    if (!mounted) return;
    setState(() {});
    // Asked again, the way it goes now.
    _probeNow();
  }

  /// Making an account on a server without OAuth: a username and password,
  /// and the server's terms to agree to.
  List<Widget> _signUpForm(MiscordColors c) {
    final registration = _registration;
    final host = _hostOf(_server);
    final back = TextButton(
      onPressed: _busy ? null : () => setState(() => _signingUp = false),
      child: Text(context.l.backToSigningIn),
    );
    Text note(String text) => Text(text, style: TextStyle(color: c.textMuted, fontSize: 13));
    if (registration == null) {
      return [
        if (_error == null)
          const Center(child: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2.5))),
        const SizedBox(height: 12),
        back,
      ];
    }
    if (!registration.open) return [note(context.l.isntTakingNewAccounts(host)), const SizedBox(height: 12), back];
    if (!registration.here) {
      return [note(context.l.asksForSomethingWhenSigningUp(host)), const SizedBox(height: 12), back];
    }
    final ready =
        _username.text.trim().isNotEmpty && _password.text.isNotEmpty && (registration.terms.isEmpty || _agreed);
    return [
      note(context.l.aNewAccountOn(host)),
      const SizedBox(height: 12),
      TextField(
        controller: _username,
        enabled: !_busy,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: context.l.username),
        autofillHints: const [AutofillHints.newUsername],
        autocorrect: false,
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _password,
        enabled: !_busy,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: context.l.password),
        autofillHints: const [AutofillHints.newPassword],
        obscureText: true,
      ),
      if (registration.terms.isNotEmpty) ...[
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(value: _agreed, onChanged: _busy ? null : (v) => setState(() => _agreed = v ?? false)),
            const SizedBox(width: 4),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Text(context.l.iAgreeToS(host), style: TextStyle(color: c.text, fontSize: 13)),
                    for (final policy in registration.terms)
                      GestureDetector(
                        onTap: () => widget.openUrl(Uri.parse(policy.url)),
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: Text(policy.name, style: TextStyle(color: c.link, fontSize: 13)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _busy || !ready ? null : _signUp,
        child: _busy
            ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : Text(context.l.createAccount, style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      back,
    ];
  }

  List<Widget> _waiting(MiscordColors c) {
    final pending = _pending!;
    return [
      const Center(child: SizedBox.square(dimension: 32, child: CircularProgressIndicator(strokeWidth: 3))),
      const SizedBox(height: 16),
      Text(
        context.l.finishSigningInInYourBrowser,
        textAlign: TextAlign.center,
        style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 6),
      Text(
        context.l.miscordCarriesOnOnceSendsYou(_hostOf(_server)),
        textAlign: TextAlign.center,
        style: TextStyle(color: c.textMuted, fontSize: 13),
      ),
      const SizedBox(height: 20),
      OutlinedButton(onPressed: () => _openBrowser(pending), child: Text(context.l.openTheBrowserAgain)),
      TextButton(onPressed: _cancel, child: Text(context.l.cancel)),
    ];
  }
}

/// `https://example.org/` → `example.org`; a bare server name stays as it is.
String _hostOf(String url) => Uri.tryParse(url)?.host.nonEmpty ?? url;

extension on String {
  String? get nonEmpty => isEmpty ? null : this;
}
