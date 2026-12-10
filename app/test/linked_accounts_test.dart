import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/identity.dart';
import 'package:miscord/src/screens/linked_accounts.dart';
import 'package:miscord/src/session_store.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/handoff_banner.dart';
import 'package:miscord/src/widgets/profile_card.dart';

import 'screenshots/fake_client.dart';

class _Account extends FakeClient {
  _Account(this.published);

  String? published;
  final linkedWith = <List<String>>[];

  @override
  Future<String?> ownIdentity() async => published;

  @override
  Future<void> linkIdentity({required String key, required List<String> others}) async {
    published = 'public:$key';
    linkedWith.add(others);
  }

  @override
  Future<void> unlinkIdentity() async => published = null;
}

void main() {
  testWidgets('accounts are linked two at a time and unlinked together', (tester) async {
    String? stored;
    final keys = IdentityKeys(
      read: () async => stored,
      write: (k) async => stored = k,
      make: () => 'secret',
      publicOf: (k) => 'public:$k',
    );
    final home = _Account(null);
    final work = _Account(null);
    final other = _Account('public:elsewhere');
    final clients = {'': home, 'w': work, 'o': other};
    const accounts = [
      AccountInfo(id: '', userId: '@sam:home', name: 'Sam'),
      AccountInfo(id: 'w', userId: '@sam:work'),
      AccountInfo(id: 'o', userId: '@sam:other'),
      AccountInfo(id: 'x', userId: '@sam:closed'),
    ];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SingleChildScrollView(
            child: LinkedAccountsSection(accounts: accounts, clientOf: (id) => clients[id], keys: keys),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Open it once to link it'), findsOneWidget);
    expect(find.textContaining('a key that isn\'t on this device'), findsOneWidget);

    // One alone has nothing to link to: nothing's published yet.
    await tester.tap(find.byKey(const ValueKey('link-')));
    await tester.pumpAndSettle();
    expect(find.text('Pick another to link it to'), findsOneWidget);
    expect(stored, 'secret', reason: 'the key is made on first use');
    expect(home.linkedWith, isEmpty);
    expect(other.published, isNull, reason: 'the old key\'s claim comes down: it isn\'t picked');

    await tester.tap(find.byKey(const ValueKey('link-w')));
    await tester.pumpAndSettle();
    expect(home.linkedWith.last, ['@sam:work']);
    expect(work.linkedWith.last, ['@sam:home']);

    // Down to one: both claims come down.
    await tester.tap(find.byKey(const ValueKey('link-w')));
    await tester.pumpAndSettle();
    expect(home.published, isNull);
    expect(work.published, isNull);
  });

  testWidgets('a profile shows the accounts linked to it', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: ProfileCardView(userId: '@sam:old.example', name: 'Sam', linked: ['@sam:miscord.me']),
          ),
        ),
      ),
    );
    expect(find.text('ALSO THEM'), findsOneWidget);
    expect(find.text('@sam:miscord.me'), findsOneWidget);
  });

  testWidgets('a handoff asked of us is answered from its banner', (tester) async {
    final answers = <bool>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: HandoffBanner(
            handoff: const Handoff(roomId: '!dm', old: '@sam:old.example', oldName: 'Sam', new_: '@sam:miscord.me'),
            answer: (accept) async => answers.add(accept),
          ),
        ),
      ),
    );
    expect(find.textContaining('Sam moved to @sam:miscord.me', findRichText: true), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('handoff-accept')));
    await tester.pump();
    expect(answers, [true]);
  });
}
