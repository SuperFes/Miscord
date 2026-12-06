import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/session_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => '/data',
    );
  });

  test('the first account keeps its old keychain entries and folder; others get their own', () async {
    const storage = FlutterSecureStorage();
    await storage.write(key: 'matrix_session', value: '{"first": true}');
    await storage.write(key: 'store_passphrase', value: 'old');

    final first = SessionStore();
    expect(first.account, Accounts.first);
    expect(await first.savedSession(), '{"first": true}');
    expect(await first.passphrase(), 'old');
    expect(await first.dataDir(), '/data/matrix');

    final id = await Accounts.add();
    final other = SessionStore(id);
    expect(await other.savedSession(), isNull, reason: 'nothing of the first');
    expect(await other.passphrase(), isNot('old'), reason: 'a passphrase of its own');
    expect(await other.dataDir(), '/data/matrix-$id');
    await other.saveJson('{"other": true}');
    expect(await first.savedSession(), '{"first": true}', reason: 'saving one leaves the other be');
  });

  test('accounts are listed once they have a session; the active one falls back to the first', () async {
    expect(await Accounts.all(), isEmpty);
    expect(await Accounts.active(), Accounts.first);

    await SessionStore().saveJson('{}');
    final b = await Accounts.add();
    final c = await Accounts.add();
    expect(b, isNot(c));
    expect(await Accounts.all(), [Accounts.first], reason: 'not signed in yet');

    await SessionStore(c).saveJson('{}');
    await SessionStore(b).saveJson('{}');
    expect(await Accounts.all(), [Accounts.first, b, c], reason: 'in the order added');

    await Accounts.setActive(c);
    expect(await Accounts.active(), c);
    await Accounts.setActive(Accounts.first);
    expect(await Accounts.active(), Accounts.first);

    // Signing the first out keeps its place for the next sign-in.
    await Accounts.remove(Accounts.first);
    expect(await Accounts.all(), [b, c]);
    expect(await Accounts.active(), Accounts.first);
  });
}
