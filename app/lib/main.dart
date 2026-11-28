import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';

import 'src/background.dart';
import 'src/media.dart';
import 'src/notifications.dart';
import 'src/rust/api/client.dart';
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

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      _client = await _store.restore();
    } catch (e) {
      // A stale or unreadable session: fall through to login.
      debugPrint('session restore failed: $e');
      await _store.clear();
    }
    if (mounted) setState(() => _restoring = false);
  }

  Future<void> _logout() async {
    final client = _client;
    if (client == null) return;
    setState(() => _client = null);
    try {
      await stopBackgroundDelivery(client);
    } catch (e) {
      debugPrint('stop background delivery: $e');
    }
    await _store.clear();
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
      return LoginScreen(store: _store, onLoggedIn: (c) => setState(() => _client = c));
    }
    return HomeScreen(
      client: client,
      onSessionChanged: () => _store.save(client),
      onLogout: _logout,
      notifications: SystemNotifier.create,
    );
  }
}
