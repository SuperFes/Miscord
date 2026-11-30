import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'dirs.dart';
import 'rust/api/auth.dart' as rust;
import 'rust/api/client.dart' as rust;

/// Keeps the Matrix session and the local store's passphrase in the
/// platform keychain, and knows where the local store lives.
class SessionStore {
  static const _sessionKey = 'matrix_session';
  static const _passphraseKey = 'store_passphrase';
  static const _storage = FlutterSecureStorage();

  Future<String> dataDir() async => '${(await Dirs.data()).path}${Platform.pathSeparator}matrix';

  /// The passphrase that encrypts the local sqlite store, created on first use.
  Future<String> passphrase() async {
    final existing = await _storage.read(key: _passphraseKey);
    if (existing != null) return existing;
    final rng = Random.secure();
    final fresh = base64Url.encode(List.generate(32, (_) => rng.nextInt(256)));
    await _storage.write(key: _passphraseKey, value: fresh);
    return fresh;
  }

  /// The saved session's JSON, or null if there is none.
  Future<String?> savedSession() => _storage.read(key: _sessionKey);

  /// The saved session, or null if there is none. Shares the session with
  /// a background check running in the same process.
  Future<rust.MiscordClient?> restore() async {
    final session = await savedSession();
    if (session == null) return null;
    return rust.restore(dataDir: await dataDir(), sessionJson: session, storePassphrase: await passphrase());
  }

  Future<rust.MiscordClient> login(String homeserver, String username, String password) async {
    final client = await rust.login(
      dataDir: await dataDir(),
      homeserver: homeserver,
      username: username,
      password: password,
      storePassphrase: await passphrase(),
    );
    await save(client);
    return client;
  }

  /// How [server] lets people sign in.
  Future<rust.LoginOptions> loginOptions(String server) => rust.loginOptions(server: server);

  /// Starts signing in through the browser, or with [create] making an
  /// account there; see [finishBrowserLogin].
  Future<rust.PendingLogin> startBrowserLogin(String homeserver, {bool create = false}) async => rust.startOauthLogin(
    dataDir: await dataDir(),
    homeserver: homeserver,
    create: create,
    storePassphrase: await passphrase(),
  );

  /// Prepares signing in by QR code from a device already signed in.
  Future<rust.PendingQrLogin> startQrLogin(String homeserver) async =>
      rust.startQrLogin(dataDir: await dataDir(), homeserver: homeserver, storePassphrase: await passphrase());

  /// What signing up takes on a server without OAuth 2.0.
  Future<rust.Registration> registration(String homeserver) => rust.registration(server: homeserver);

  /// Creates an account there, and saves the session.
  Future<rust.MiscordClient> register(String homeserver, String username, String password) async {
    final client = await rust.register(
      dataDir: await dataDir(),
      homeserver: homeserver,
      username: username,
      password: password,
      storePassphrase: await passphrase(),
    );
    await save(client);
    return client;
  }

  /// Starts single sign-on through the browser, at [provider] (an
  /// identity provider's ID) if given; see [finishBrowserLogin].
  Future<rust.PendingLogin> startSsoLogin(String homeserver, {String? provider}) async => rust.startSsoLogin(
    dataDir: await dataDir(),
    homeserver: homeserver,
    provider: provider,
    storePassphrase: await passphrase(),
  );

  /// Waits for the browser (desktop) or uses the URL it sent the app back
  /// with (Android), then saves the new session.
  Future<rust.MiscordClient> finishBrowserLogin(rust.PendingLogin login, {String? redirect}) async {
    final client = await login.finish(redirect: redirect);
    await save(client);
    return client;
  }

  Future<void> save(rust.MiscordClient client) => _storage.write(key: _sessionKey, value: client.sessionJson());

  /// Saves a session given as JSON, such as one signed back in after a soft
  /// logout; [restore] opens it.
  Future<void> saveJson(String session) => _storage.write(key: _sessionKey, value: session);

  Future<void> clear() => _storage.delete(key: _sessionKey);

  /// Deletes the local store, for a saved session that won't open.
  Future<void> forgetLocalData() async => rust.forgetLocalData(dataDir: await dataDir());
}
