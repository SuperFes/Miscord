import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import 'src/background.dart';
import 'src/last_place.dart';
import 'src/media.dart';
import 'src/notifications.dart';
import 'src/rust/api/client.dart';
import 'src/rust/api/types.dart';
import 'src/rust/frb_generated.dart';
import 'src/screens/home_screen.dart';
import 'src/screens/login_screen.dart';
import 'src/session_store.dart';
import 'src/theme.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  await RustLib.init();
  await initBackgroundDelivery();
  // A push woke the app to fetch a message; there's no window to show.
  if (args.contains('--unifiedpush-bg')) return;
  MediaKit.ensureInitialized();
  unawaited(clearMediaFiles());
  runApp(const MiscordApp());
}

class MiscordApp extends StatelessWidget {
  const MiscordApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Miscord',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: ThemeMode.dark,
      home: const AuthGate(),
    );
  }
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

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      final client = await _store.restore();
      if (client != null) _signedIn(client);
    } catch (e) {
      // A stale or unreadable session: fall through to login.
      debugPrint('session restore failed: $e');
      await _store.clear();
    }
    if (mounted) setState(() => _restoring = false);
  }

  @override
  void dispose() {
    _sessionSub?.cancel();
    super.dispose();
  }

  void _signedIn(MiscordClient client) {
    _client = client;
    _notice = null;
    _sessionSub?.cancel();
    _sessionSub = client.watchSession().listen((event) {
      switch (event) {
        // Browser sign-ins use short-lived tokens; the old ones stop working.
        case SessionEvent_TokensRefreshed():
          _store.save(client);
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
