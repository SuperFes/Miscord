import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import 'src/about.dart';
import 'src/account_prefs.dart';
import 'src/appearance.dart';
import 'src/appearance_sync.dart';
import 'src/desktop_theme.dart';
import 'src/dirs.dart';
import 'src/emoji_font.dart';
import 'src/emoji_style.dart';
import 'src/background.dart';
import 'src/last_place.dart';
import 'src/media.dart';
import 'src/notifications.dart';
import 'src/rust/api/client.dart';
import 'src/rust/api/types.dart';
import 'src/rust/frb_generated.dart';
import 'src/screens/home_screen.dart';
import 'src/app_icon.dart';
import 'src/taskbar_icon.dart';
import 'src/screens/reauth_screen.dart';
import 'src/screens/login_screen.dart';
import 'src/session_store.dart';
import 'src/incoming.dart';
import 'src/gifs.dart';
import 'src/timeline/code_cards.dart' show loadCodeCardSettings;
import 'src/timeline/linked_media.dart' show loadLinkedMediaSettings;
import 'src/timeline/now_playing.dart' show mediaPlayersReady;
import 'src/site_keys.dart' show loadSiteKeys;
import 'src/timeline/post_cards.dart' show loadPostCardSettings;
import 'src/timeline/receipts.dart' show loadReceiptSettings;
import 'src/server_folders.dart' show loadOpenFolders;
import 'src/spelling.dart';
import 'src/call_window.dart';
import 'src/theme.dart';
import 'src/tray.dart';

Future<void> main(List<String> args) async {
  // Before the binding starts, which looks once for windowing.
  CallWindow.enable();
  WidgetsFlutterBinding.ensureInitialized();
  await RustLib.init();
  await useDirs();
  await initBackgroundDelivery();
  // A push woke the app to fetch a message; there's no window to show.
  if (args.contains('--unifiedpush-bg')) return;
  MediaKit.ensureInitialized();
  mediaPlayersReady = true;
  registerLicenses();
  unawaited(clearMediaFiles());
  unawaited(loadSpelling());
  unawaited(loadAndroidEmojiFont());
  unawaited(loadEmojiStyle());
  unawaited(loadGifSettings());
  unawaited(loadCodeCardSettings());
  unawaited(loadLinkedMediaSettings());
  unawaited(loadPostCardSettings());
  unawaited(loadReceiptSettings());
  unawaited(loadSiteKeys());
  unawaited(loadOpenFolders());
  unawaited(CallWindow.instance.loadSize());
  unawaited(IncomingHub.instance.start());
  final desktop = DesktopTheme();
  unawaited(desktop.start());
  runApp(MiscordApp(appearance: await Appearance.load(desktop: desktop)));
  if (Platform.isLinux) unawaited(LinuxAppIcon().current().then(TaskbarIcon.show));
  unawaited(Tray.start());
}

class MiscordApp extends StatelessWidget {
  const MiscordApp({super.key, required this.appearance});

  final Appearance appearance;

  @override
  Widget build(BuildContext context) => AppearanceScope(
    appearance: appearance,
    child: ListenableBuilder(
      // A new emoji style is a new font fallback, in the theme.
      listenable: Listenable.merge([appearance, emojiStyleFamily]),
      builder: (context, _) {
        final themes = appearance.build();
        return MaterialApp(
          title: 'Miscord',
          debugShowCheckedModeBanner: false,
          theme: themes.light,
          darkTheme: themes.dark,
          themeMode: themes.mode,
          builder: (context, child) {
            final s = appearance.value;
            var app = child!;
            // Asking for less motion here does what the system's setting does.
            if (s.reduceMotion) {
              app = MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: app);
            }
            if (s.saturation < 1) app = ColorFiltered(colorFilter: saturationFilter(s.saturation), child: app);
            return app;
          },
          home: const AuthGate(),
        );
      },
    ),
  );
}

/// Restores the saved session on launch, otherwise shows the login screen.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final _store = SessionStore();
  MiscordClient? _client;
  bool _restoring = true;
  StreamSubscription<SessionEvent>? _sessionSub;

  /// Why the login screen is showing, when it isn't a fresh start.
  String? _notice;

  /// A session the server soft-logged out, waiting for its password.
  MiscordClient? _expired;

  /// Signs [client] back in as the same device and opens the session anew.
  Future<void> _reauthenticate(MiscordClient client, String password) async {
    final session = await client.reauthenticate(password: password);
    await _store.saveJson(session);
    await _sessionSub?.cancel();
    _sessionSub = null;
    setState(() {
      _expired = null;
      _client = null;
    });
    await _restore();
  }

  /// The saved session wouldn't open. It's kept, so a passing problem
  /// doesn't sign anyone out; they can try again or sign out.
  Object? _restoreError;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    setState(() {
      _restoring = true;
      _restoreError = null;
    });
    Object? error;
    try {
      final client = await _store.restore();
      if (client != null) _signedIn(client);
    } catch (e) {
      debugPrint('session restore failed: $e');
      if ('$e'.contains('encrypted data is missing')) {
        // Restoring would make new keys under the old session, which no
        // other session would trust: a new sign-in makes a new one.
        await _store.clear();
        _notice =
            'This device\'s encrypted data was missing, so sign in again: it starts a new session. '
            'The old one can be signed out from Settings → Sessions.';
      } else {
        error = e;
      }
    }
    if (mounted) {
      setState(() {
        _restoring = false;
        _restoreError = error;
      });
    }
  }

  /// Gives up on a session that won't open: forgets it and its local data.
  Future<void> _forgetSession() async {
    try {
      await _store.clear();
      await _store.forgetLocalData();
    } catch (e) {
      debugPrint('forget session: $e');
    }
    if (mounted) setState(() => _restoreError = null);
  }

  @override
  void dispose() {
    _sessionSub?.cancel();
    _appearanceSync?.dispose();
    _dictionarySync?.dispose();
    super.dispose();
  }

  /// The look, and the words added to the dictionary, following the
  /// account across our devices.
  AppearanceSync? _appearanceSync;
  DictionarySync? _dictionarySync;

  void _signedIn(MiscordClient client) {
    _client = client;
    _notice = null;
    final userId = client.userId() ?? '';
    // Settings saved before there could be more accounts are the first's.
    final adopted = _store.account == Accounts.first ? adoptSettingsFromBefore(userId) : null;
    _dictionarySync?.dispose();
    _dictionarySync = DictionarySync(
      ClientAccountSettings(client, DictionarySync.kind),
      userId: userId,
      ready: adopted,
    );
    _appearanceSync?.dispose();
    _appearanceSync = switch (AppearanceScope.maybeOf(context)) {
      final appearance? => AppearanceSync(appearance, ClientAccountSettings(client, AppearanceSync.kind)),
      null => null,
    };
    _sessionSub?.cancel();
    _sessionSub = client.watchSession().listen((event) {
      switch (event) {
        // Browser sign-ins use short-lived tokens; the old ones stop working.
        case SessionEvent_TokensRefreshed():
          _store.save(client);
        // The device is kept: signing back in carries on where it was.
        case SessionEvent_SignedOut(softLogout: true) when client.signedInWithPassword():
          setState(() => _expired = client);
        case SessionEvent_SignedOut():
          _logout(
            notice:
                'You were signed out, perhaps from another device or the server\'s account page. '
                'Sign in again to carry on.',
          );
      }
    });
  }

  Future<void> _logout({String? notice}) async {
    final client = _client;
    if (client == null) return;
    _sessionSub?.cancel();
    _sessionSub = null;
    _appearanceSync?.dispose();
    _appearanceSync = null;
    _dictionarySync?.dispose();
    _dictionarySync = null;
    setState(() {
      _client = null;
      _notice = notice;
    });
    try {
      await stopBackgroundDelivery(client);
    } catch (e) {
      debugPrint('stop background delivery: $e');
    }
    await _store.clear();
    if (client.userId() case final me?) await PrefsPlaceStore.forget(me);
    try {
      await logout(client: client);
    } catch (e) {
      debugPrint('logout failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_restoring) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_restoreError case final error?) {
      return _RestoreFailed(error: error, onRetry: _restore, onSignOut: _forgetSession);
    }
    if (_expired case final expired?) {
      return ReauthScreen(
        userId: expired.userId() ?? '',
        onPassword: (password) => _reauthenticate(expired, password),
        onSignOut: () {
          setState(() => _expired = null);
          _logout();
        },
      );
    }
    final client = _client;
    if (client == null) {
      return LoginScreen(store: _store, notice: _notice, onLoggedIn: (c) => setState(() => _signedIn(c)));
    }
    return HomeScreen(
      client: client,
      onSessionChanged: () => _store.save(client),
      onLogout: _logout,
      notifications: SystemNotifier.create,
      places: PrefsPlaceStore(client.userId() ?? ''),
    );
  }
}

/// The saved session didn't open: say why, and offer to try again or sign out.
class _RestoreFailed extends StatelessWidget {
  const _RestoreFailed({required this.error, required this.onRetry, required this.onSignOut});

  final Object error;
  final VoidCallback onRetry;
  final VoidCallback onSignOut;

  Future<void> _confirmSignOut(BuildContext context) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text(
          'This forgets the session on this device. Messages in encrypted rooms can be read again '
          'once you sign back in and verify, or unlock with your recovery key.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Sign out')),
        ],
      ),
    );
    if (sure ?? false) onSignOut();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.cloud_off_rounded, size: 48, color: c.textFaint),
                  const SizedBox(height: 16),
                  Text(
                    'Couldn\'t open your session',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 20),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'You\'re still signed in. This is often the connection; try again in a moment.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.textMuted),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '$error',
                    textAlign: TextAlign.center,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.textFaint, fontSize: 12),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(onPressed: onRetry, child: const Text('Try again')),
                  const SizedBox(height: 8),
                  TextButton(onPressed: () => _confirmSignOut(context), child: const Text('Sign out')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
