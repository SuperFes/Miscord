import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'dirs.dart';
import 'rust/api/auth.dart' as rust;
import 'rust/api/client.dart' as rust;

/// The accounts signed in on this device, by ID. The first, [first], is
/// the one signed in before there could be more: it keeps the keychain
/// entries and data folder it always had. Each other has its own, named by
/// its ID, so nothing of one account reaches another's.
abstract final class Accounts {
  static const first = '';
  static const _othersKey = 'accounts';
  static const _activeKey = 'active_account';
  static const _orderKey = 'account_order';
  static const _storage = FlutterSecureStorage(iOptions: keychainOnThisDevice);

  /// Every account with a saved session, in the order they were put in,
  /// else the first first, then the others in the order they were added.
  static Future<List<String>> all() async {
    final ids = ordered([first, ...await _others()], await _order());
    final saved = await Future.wait(ids.map((id) => SessionStore(id).savedSession()));
    return [
      for (final (i, id) in ids.indexed)
        if (saved[i] != null) id,
    ];
  }

  /// [ids] in [order]'s order, those it doesn't have after, as they were.
  @visibleForTesting
  static List<String> ordered(List<String> ids, List<String> order) {
    final at = {for (final (i, id) in order.indexed) id: i};
    return [...ids]
      ..sort((a, b) => (at[a] ?? order.length + ids.indexOf(a)).compareTo(at[b] ?? order.length + ids.indexOf(b)));
  }

  static const _identityKeyKey = 'identity_key';

  /// The identity key that signs the claims linking this device's accounts
  /// (see the core's identity), kept on this device only; none until
  /// accounts are first linked.
  static Future<String?> identityKey() => _storage.read(key: _identityKeyKey);

  static Future<void> setIdentityKey(String key) => _storage.write(key: _identityKeyKey, value: key);

  /// Keeps the order the switcher shows the accounts in.
  static Future<void> reorder(List<String> ids) => _storage.write(key: _orderKey, value: jsonEncode(ids));

  static Future<List<String>> _order() async {
    final raw = await _storage.read(key: _orderKey);
    if (raw == null) return [];
    try {
      return [for (final id in jsonDecode(raw) as List) id as String];
    } on Object {
      return [];
    }
  }

  /// The account on screen: the one last switched to, or the first.
  static Future<String> active() async {
    final id = await _storage.read(key: _activeKey);
    return id != null && (await _others()).contains(id) ? id : first;
  }

  /// What the switcher shows of [id] while it isn't open, kept from when
  /// it last was: its own, never fetched through another account.
  static Future<AccountInfo?> info(String id) async {
    final store = SessionStore(id);
    final raw = await _storage.read(key: store._infoKey);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, Object?>;
      final picture = File(await store._picturePath());
      return AccountInfo(
        id: id,
        userId: json['userId']! as String,
        name: json['name'] as String?,
        picture: await picture.exists() ? await picture.readAsBytes() : null,
      );
    } on Object {
      return null;
    }
  }

  /// Keeps what [info] gives for [id]; a null [picture] forgets the old one.
  static Future<void> saveInfo(String id, {required String userId, String? name, Uint8List? picture}) async {
    final store = SessionStore(id);
    await _storage.write(key: store._infoKey, value: jsonEncode({'userId': userId, 'name': ?name}));
    final file = File(await store._picturePath());
    try {
      if (picture != null) {
        await file.parent.create(recursive: true);
        await file.writeAsBytes(picture);
      } else if (await file.exists()) {
        await file.delete();
      }
    } on FileSystemException {
      // Initials stand in.
    }
  }

  /// [all] with what's known of each.
  static Future<List<AccountInfo>> infos() async {
    final ids = await all();
    final infos = await Future.wait(ids.map(info));
    return [for (final (i, id) in ids.indexed) infos[i] ?? AccountInfo(id: id, userId: '')];
  }

  static Future<void> setActive(String id) =>
      id == first ? _storage.delete(key: _activeKey) : _storage.write(key: _activeKey, value: id);

  /// A place for another account, to sign in with through its
  /// [SessionStore]. Until it has a session it isn't in [all].
  static Future<String> add() async {
    final others = await _others();
    final rng = Random.secure();
    String id;
    do {
      id = List.generate(8, (_) => rng.nextInt(16).toRadixString(16)).join();
    } while (others.contains(id));
    await _storage.write(key: _othersKey, value: jsonEncode([...others, id]));
    return id;
  }

  /// Forgets an account: its keychain entries and data folder. The first
  /// only loses its session; its place stays for the next sign-in.
  static Future<void> remove(String id) async {
    final store = SessionStore(id);
    await store.clear();
    await _storage.delete(key: store._infoKey);
    if (id == first) {
      final picture = File(await store._picturePath());
      if (await picture.exists()) await picture.delete();
      return;
    }
    await store.forgetLocalData();
    await _storage.delete(key: store._passphraseKey);
    // Forgetting the local data may already have taken it, or be taking it.
    final folder = Directory(await store.dataDir());
    try {
      await folder.delete(recursive: true);
    } on PathNotFoundException {
      // Gone already.
    }
    await _storage.write(key: _othersKey, value: jsonEncode((await _others())..remove(id)));
    if (await _storage.read(key: _activeKey) == id) await setActive(first);
  }

  static Future<List<String>> _others() async {
    final raw = await _storage.read(key: _othersKey);
    if (raw == null) return [];
    try {
      return [for (final id in jsonDecode(raw) as List) id as String];
    } on Object {
      return [];
    }
  }
}

/// The keychain on iOS: readable once the phone's been unlocked since it
/// started, so Miscord woken with the phone locked still finds its account,
/// and kept to this device, out of backups and iCloud.
const keychainOnThisDevice = IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device);

/// An account as the switcher shows it.
@immutable
class AccountInfo {
  const AccountInfo({required this.id, required this.userId, this.name, this.picture});

  /// Which of [Accounts].
  final String id;
  final String userId;
  final String? name;

  /// Its avatar, small.
  final Uint8List? picture;
}

/// Keeps one account's Matrix session and its local store's passphrase in
/// the platform keychain, and knows where its local store lives.
class SessionStore {
  SessionStore([this.account = Accounts.first]);

  /// Which of [Accounts] this is.
  final String account;

  static const _storage = FlutterSecureStorage(iOptions: keychainOnThisDevice);

  String get _sessionKey => account == Accounts.first ? 'matrix_session' : 'matrix_session.$account';
  String get _infoKey => account == Accounts.first ? 'account_info' : 'account_info.$account';
  Future<String> _picturePath() async => '${await dataDir()}${Platform.pathSeparator}picture';
  String get _passphraseKey => account == Accounts.first ? 'store_passphrase' : 'store_passphrase.$account';

  /// Where the local store lives. Its caches go in a folder of the same
  /// name in the cache folder (see `useDirs`).
  Future<String> dataDir() async =>
      '${(await Dirs.data()).path}${Platform.pathSeparator}${account == Accounts.first ? 'matrix' : 'matrix-$account'}';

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

  /// Signing in from the code a device already signed in shows, scanned
  /// here; the code says which server.
  Future<rust.PendingQrLogin> startScannedQrLogin(Uint8List code) async =>
      rust.startScannedQrLogin(dataDir: await dataDir(), code: code, storePassphrase: await passphrase());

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
