/// A proxy for everything Miscord sends, for networks that block Matrix and
/// for Tor: a SOCKS5 or HTTP proxy, put in place as the app starts, before
/// any session opens. The core's clients go through it themselves; the
/// app's own requests and the media player go through the core's relay,
/// a local HTTP proxy that carries them on, since neither speaks SOCKS.
///
/// Calls can't go through a proxy (they're WebRTC, over UDP), so they wait
/// for a yes; the sites' own players don't play in place while it's on.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'rust/api/net.dart' as rust;
import 'session_store.dart' show keychainOnThisDevice;

enum ProxyMode { off, tor, other }

enum ProxyKind { socks5, http }

/// The proxy as chosen. The address is kept with the app's settings; a
/// username and password, in the keychain.
@immutable
class ProxySettings {
  const ProxySettings({
    this.mode = ProxyMode.off,
    this.kind = ProxyKind.socks5,
    this.host = '',
    this.port,
    this.torPort = torDefaultPort,
    this.user = '',
    this.password = '',
    this.callsDirect = false,
  });

  /// Tor's own (the service, Orbot); Tor Browser's is 9150.
  static const torDefaultPort = 9050;

  final ProxyMode mode;
  final ProxyKind kind;
  final String host;
  final int? port;
  final int torPort;
  final String user;
  final String password;

  /// Calls may connect directly while the proxy is on.
  final bool callsDirect;

  bool get on => mode != ProxyMode.off;

  /// As the core takes it: `socks5h://` or `http://`, or null when off.
  String? get url {
    switch (mode) {
      case ProxyMode.off:
        return null;
      case ProxyMode.tor:
        return 'socks5h://127.0.0.1:$torPort';
      case ProxyMode.other:
        final scheme = kind == ProxyKind.socks5 ? 'socks5h' : 'http';
        final auth = user.isEmpty
            ? ''
            : '${Uri.encodeComponent(user)}${password.isEmpty ? '' : ':${Uri.encodeComponent(password)}'}@';
        final h = host.trim().contains(':') ? '[${host.trim()}]' : host.trim();
        return '$scheme://$auth$h:${port ?? ''}';
    }
  }

  /// What's wrong with it, before it's saved.
  String? get problem => switch (mode) {
    ProxyMode.off => null,
    ProxyMode.tor => torPort > 0 && torPort < 65536 ? null : 'Tor\'s port is a number up to 65535.',
    ProxyMode.other when host.trim().isEmpty => 'Fill in the proxy\'s address.',
    ProxyMode.other when port == null || port! <= 0 || port! > 65535 => 'Fill in the proxy\'s port.',
    _ => null,
  };

  ProxySettings copyWith({
    ProxyMode? mode,
    ProxyKind? kind,
    String? host,
    int? Function()? port,
    int? torPort,
    String? user,
    String? password,
    bool? callsDirect,
  }) => ProxySettings(
    mode: mode ?? this.mode,
    kind: kind ?? this.kind,
    host: host ?? this.host,
    port: port != null ? port() : this.port,
    torPort: torPort ?? this.torPort,
    user: user ?? this.user,
    password: password ?? this.password,
    callsDirect: callsDirect ?? this.callsDirect,
  );

  @override
  bool operator ==(Object other) =>
      other is ProxySettings &&
      other.mode == mode &&
      other.kind == kind &&
      other.host == host &&
      other.port == port &&
      other.torPort == torPort &&
      other.user == user &&
      other.password == password &&
      other.callsDirect == callsDirect;

  @override
  int get hashCode => Object.hash(mode, kind, host, port, torPort, user, password, callsDirect);

  static const _key = 'proxy';
  static const _secretKey = 'proxy_login';
  static const _storage = FlutterSecureStorage(iOptions: keychainOnThisDevice);

  static Future<ProxySettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_key);
    if (saved == null) return const ProxySettings();
    try {
      final json = (jsonDecode(saved) as Map).cast<String, Object?>();
      var settings = ProxySettings(
        mode: ProxyMode.values.byName(json['mode'] as String? ?? 'off'),
        kind: ProxyKind.values.byName(json['kind'] as String? ?? 'socks5'),
        host: json['host'] as String? ?? '',
        port: json['port'] as int?,
        torPort: json['torPort'] as int? ?? torDefaultPort,
        callsDirect: json['callsDirect'] as bool? ?? false,
      );
      if (json['login'] == true) {
        // Without them the proxy turns it away: nothing goes around it.
        try {
          final login = (jsonDecode(await _storage.read(key: _secretKey) ?? '{}') as Map).cast<String, Object?>();
          settings = settings.copyWith(
            user: login['user'] as String? ?? '',
            password: login['password'] as String? ?? '',
          );
        } catch (e) {
          debugPrint('proxy login: $e');
        }
      }
      return settings;
    } catch (e) {
      debugPrint('proxy: $e');
      // Unreadable, but one was set: never go around it.
      return const ProxySettings(mode: ProxyMode.other, host: '127.0.0.1', port: 9);
    }
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    final login = mode == ProxyMode.other && user.isNotEmpty;
    if (login) {
      await _storage.write(key: _secretKey, value: jsonEncode({'user': user, 'password': password}));
    } else {
      await _storage.delete(key: _secretKey);
    }
    await prefs.setString(
      _key,
      jsonEncode({
        'mode': mode.name,
        'kind': kind.name,
        'host': host.trim(),
        'port': port,
        'torPort': torPort,
        'callsDirect': callsDirect,
        'login': login,
      }),
    );
  }
}

/// The proxy in use since the app started (or since it was set before
/// signing in); what Settings changes waits for a restart.
ProxySettings proxyInUse = const ProxySettings();

/// The core's relay, for the app's own requests and the media player.
Uri? _relay;

/// Puts [settings] in place, as the app starts or before signing in.
Future<void> useProxy(ProxySettings settings) async {
  proxyInUse = settings;
  final url = settings.url;
  try {
    await rust.setProxy(url: url);
  } catch (e) {
    // Unreadable: a dead end rather than going around it.
    debugPrint('proxy: $e');
    await rust.setProxy(url: 'socks5h://127.0.0.1:9');
  }
  if (url == null) {
    _relay = null;
    HttpOverrides.global = null;
    return;
  }
  try {
    _relay = switch (await rust.proxyRelay()) {
      final r? => Uri.parse(r),
      null => null,
    };
  } catch (e) {
    debugPrint('proxy relay: $e');
    _relay = null;
  }
  HttpOverrides.global = ProxyOverrides(_relay);
}

/// Loads the saved proxy and puts it in place; each isolate that sends
/// anything (the app, background checks, pushes) calls it, and only the
/// first call does anything, so a change in Settings waits for a restart.
Future<void> startProxy() => _started ??= _loadAndUse();

Future<void> _loadAndUse() async => useProxy(await ProxySettings.load());

Future<void>? _started;

/// Every HttpClient made in this isolate goes through the relay, or
/// nowhere when it couldn't start; the device itself is reached directly.
class ProxyOverrides extends HttpOverrides {
  ProxyOverrides(this.relay);

  final Uri? relay;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)..findProxy = (uri) => findProxyFor(uri, relay);
}

/// The proxy line Dart's HttpClient takes for [uri].
@visibleForTesting
String findProxyFor(Uri uri, Uri? relay) {
  if (_local(uri.host)) return 'DIRECT';
  if (relay == null) return 'PROXY 127.0.0.1:9';
  return 'PROXY ${relay.userInfo}@${relay.host}:${relay.port}';
}

bool _local(String host) => host == 'localhost' || host == '127.0.0.1' || host == '::1' || host == '[::1]';

/// Sends [player]'s streams through the proxy, before it opens anything.
Future<void> proxyPlayer(Player player) async {
  if (!proxyInUse.on) return;
  final platform = player.platform;
  if (platform is! NativePlayer) return;
  // Without the relay, nothing: a dead end rather than around it.
  await platform.setProperty('http-proxy', _relay?.toString() ?? 'http://127.0.0.1:9');
}

/// Why a call didn't connect.
const callsBlockedByProxy =
    'Calls can\'t go through your proxy. To connect them directly, allow it in Settings → Proxy.';

/// Whether a call may connect while the proxy's on.
bool get callsAllowed => !proxyInUse.on || proxyInUse.callsDirect;

/// Asks [server] through the proxy in [settings]: how long it took.
Future<Duration> checkProxy(ProxySettings settings, String server) async {
  final ms = await rust.checkProxy(url: settings.url!, server: server);
  return Duration(milliseconds: ms.toInt());
}
