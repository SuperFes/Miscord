import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/account_export.dart';
import 'package:miscord/src/screens/account_data.dart';
import 'package:miscord/src/screens/archive_reader.dart';
import 'package:miscord/src/screens/linked_accounts.dart';
import 'package:miscord/src/theme.dart';

import 'screenshots/fake_client.dart';
import 'screenshots/fit_check.dart';

class _Export implements AccountExport {
  @override
  String? get displayName => 'Sam';
  @override
  BigInt get exportedAtMs => BigInt.from(DateTime(2026, 12, 10).millisecondsSinceEpoch);
  @override
  bool get hasKeys => true;
  @override
  List<ExportedRoom> get rooms => const [
    ExportedRoom(id: '!haven', name: 'Nerd Haven', kind: ExportedRoomKind.server, dmWith: []),
    ExportedRoom(id: '!lounge', name: 'Open Lounge', kind: ExportedRoomKind.room, dmWith: []),
    ExportedRoom(id: '!back', name: 'Back Room', kind: ExportedRoomKind.room, dmWith: []),
    ExportedRoom(id: '!dm', name: 'Mira', kind: ExportedRoomKind.direct, dmWith: ['@mira:old.example']),
  ];
  @override
  int get settings => 12;
  @override
  String get userId => '@sam:old.example';

  String? identity;

  @override
  String? get identityKey => identity;

  @override
  List<ExportedHistory> get histories => const [
    ExportedHistory(roomId: '!dm', name: 'Mira', direct: true, messages: 3, complete: true),
  ];

  @override
  Future<List<ExportedMessage>> history({required String roomId}) async => [
    ExportedMessage(
      id: '\$1',
      sender: '@mira:old.example',
      senderName: 'Mira',
      timestampMs: DateTime(2026, 11, 3, 9, 15).millisecondsSinceEpoch,
      kind: ExportedMessageKind.text,
      body: 'Are we still on for Saturday?',
      edited: false,
    ),
    ExportedMessage(
      id: '\$2',
      sender: '@sam:old.example',
      senderName: 'Sam',
      timestampMs: DateTime(2026, 11, 3, 9, 20).millisecondsSinceEpoch,
      kind: ExportedMessageKind.image,
      body: '',
      note: 'Picture: map.png',
      replyTo: '\$1',
      edited: false,
    ),
    ExportedMessage(
      id: '\$3',
      sender: '@sam:old.example',
      senderName: 'Sam',
      timestampMs: DateTime(2026, 11, 4, 18, 2).millisecondsSinceEpoch,
      kind: ExportedMessageKind.text,
      body: 'See you at the bridge',
      edited: true,
    ),
  ];

  final pages = <String>[];

  @override
  Future<void> saveWebPage({required String path}) async {
    File(path).writeAsStringSync('<!doctype html>');
    pages.add(path);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Progress implements ExportProgress {
  @override
  int get conversation => 2;
  @override
  int get conversations => 4;
  @override
  BigInt get messages => BigInt.from(1234);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Client extends FakeClient {
  final exported = <(String, String, bool, List<String>)>[];
  String? exportedKey;
  final linkedTo = <(String, List<String>)>[];

  @override
  Future<void> linkIdentity({required String key, required List<String> others}) async {
    linkedTo.add((key, others));
    linkedToOld = true;
  }

  final steps = <String>[];
  final dms = <List<String>>[];

  @override
  List<HistoryChoice> historyChoices() => const [
    HistoryChoice(roomId: '!dm', name: 'Mira', direct: true),
    HistoryChoice(roomId: '!general', name: 'general', direct: false, server: 'Nerd Haven'),
    HistoryChoice(roomId: '!games', name: 'games', direct: false, server: 'Nerd Haven'),
  ];

  @override
  Future<ExportSummary> exportAccount({
    required String path,
    required String passphrase,
    required bool keys,
    required List<String> history,
    required ExportProgress progress,
    String? identityKey,
  }) async {
    exported.add((path, passphrase, keys, history));
    exportedKey = identityKey;
    return ExportSummary(
      servers: 2,
      rooms: 5,
      direct: 3,
      settings: 14,
      keys: keys,
      conversations: history.length,
      messages: history.length * 1500,
    );
  }

  @override
  Future<int> importAccountProfile({required AccountExport from}) async {
    steps.add('profile');
    return 2;
  }

  @override
  Future<int> importAccountSettings({required AccountExport from}) async {
    steps.add('settings');
    return 9;
  }

  @override
  Future<ImportedKeys> importAccountKeys({required AccountExport from, required String passphrase}) async {
    steps.add('keys $passphrase');
    return ImportedKeys(new_: BigInt.from(40), total: BigInt.from(42));
  }

  @override
  Future<RoomComeback> importAccountRoom({required AccountExport from, required String roomId}) async {
    steps.add(roomId);
    return switch (roomId) {
      '!haven' => const RoomComeback.alreadyIn(),
      '!lounge' => const RoomComeback.joined(),
      _ => const RoomComeback.needsInvite(),
    };
  }

  @override
  Future<String> startDm({required List<String> userIds}) async {
    dms.add(userIds);
    return '!new';
  }

  /// Whether the export's account is linked to this one.
  bool linkedToOld = false;
  final askedBack = <(String, String, List<String>)>[];

  @override
  String? userId() => '@sam:miscord.me';

  @override
  Future<bool> samePerson({required String a, required String b}) async => linkedToOld;

  @override
  Future<int> askHandoff({required String roomId, required String old, required List<String> people}) async {
    askedBack.add((roomId, old, people));
    return 2;
  }
}

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  testWidgets('the export is locked with a passphrase typed twice, and says what it took', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _Client();
    final saved = <String>[];
    await tester.pumpWidget(
      _app(
        AccountDataSection(
          client: client,
          newProgress: _Progress.new,
          keys: IdentityKeys(read: () async => 'device key', write: (_) async {}, make: () => '', publicOf: (k) => k),
          save: (file, name) async {
            saved.add(name);
            return '/home/sam/$name';
          },
        ),
      ),
    );
    FilledButton download() => tester.widget<FilledButton>(find.byKey(const ValueKey('export-download')));
    expect(download().onPressed, isNull);
    await tester.enterText(find.byKey(const ValueKey('export-passphrase')), 'short');
    await tester.pump();
    expect(find.text('At least 8 characters'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('export-passphrase')), 'a long passphrase');
    await tester.enterText(find.byKey(const ValueKey('export-again')), 'a long passphrasf');
    await tester.pump();
    expect(find.text('The two don\'t match'), findsOneWidget);
    expect(download().onPressed, isNull);
    await tester.enterText(find.byKey(const ValueKey('export-again')), 'a long passphrase');
    await tester.tap(find.byKey(const ValueKey('export-keys')));
    await tester.pump();
    // One channel's messages along with the direct messages.
    await tester.tap(find.byKey(const ValueKey('export-history-channels')));
    await tester.pumpAndSettle();
    expect(find.text('NERD HAVEN'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('history-pick-!games')));
    await tester.tap(find.byKey(const ValueKey('history-pick-done')));
    await tester.pumpAndSettle();
    expect(find.text('1 channel picked'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('export-download')));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    expect(client.exported.single.$2, 'a long passphrase');
    expect(client.exported.single.$3, isFalse, reason: 'keys switched off');
    expect(client.exported.single.$4, ['!dm', '!games']);
    expect(client.exportedKey, 'device key', reason: 'the linking key goes along');
    expect(saved.single, endsWith('.miscord'));
    final done = tester.widget<Text>(find.byKey(const ValueKey('export-done'))).data!;
    expect(done, contains('2 servers, 5 rooms, 3 direct messages'));
    expect(done, contains('14 settings'));
    expect(done, contains('the messages of 2 conversations (3,000)'));
  });

  testWidgets('an export finished after Settings was left waits there to be saved', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _Client();
    final saved = <String>[];
    Widget page() => _app(
      AccountDataSection(
        client: client,
        newProgress: _Progress.new,
        keys: IdentityKeys(read: () async => null, write: (_) async {}, make: () => '', publicOf: (k) => k),
        save: (file, name) async {
          saved.add(name);
          return '/home/sam/$name';
        },
      ),
    );
    await tester.pumpWidget(page());
    await tester.enterText(find.byKey(const ValueKey('export-passphrase')), 'a long passphrase');
    await tester.enterText(find.byKey(const ValueKey('export-again')), 'a long passphrase');
    await tester.pump();
    await tester.runAsync(() async => tester.tap(find.byKey(const ValueKey('export-download'))));
    // Left before it's done.
    await tester.pumpWidget(_app(const Text('elsewhere')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    expect(client.exported, hasLength(1));
    expect(saved, isEmpty);
    expect(accountExport.result, isNotNull, reason: 'kept, not thrown away');

    await tester.pumpWidget(page());
    await tester.pump();
    expect(find.text('Your export is ready.'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('export-save')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    expect(saved.single, endsWith('.miscord'));
    expect(accountExport.result, isNull);
    expect(find.byKey(const ValueKey('export-done')), findsOneWidget);
  });

  testWidgets('with the accounts linked, a DM\'s person is asked to let the new account back in', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _Client()..linkedToOld = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: ImportScreen(client: client, export: _Export(), passphrase: 'x'),
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('import-start')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('import-dm-!dm')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('import-handoff-!dm')));
    await tester.pumpAndSettle();
    final asked = client.askedBack.single;
    expect((asked.$1, asked.$2), ('!dm', '@sam:old.example'));
    expect(asked.$3, ['@mira:old.example']);
    expect(find.text('Asked them to let you back in'), findsOneWidget);
  });

  testWidgets('an export\'s linking key links the new account, and then DMs can be asked back into', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _Client();
    String? stored;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: ImportScreen(
          client: client,
          export: _Export()..identity = 'their key',
          passphrase: 'x',
          keys: IdentityKeys(
            read: () async => stored,
            write: (k) async => stored = k,
            make: () => '',
            publicOf: (k) => k,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('import-link')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('import-start')));
    await tester.pumpAndSettle();
    expect(stored, 'their key');
    expect(client.linkedTo.single.$1, 'their key');
    expect(client.linkedTo.single.$2, ['@sam:old.example']);
    expect(find.text('Linked with @sam:old.example'), findsOneWidget);
    expect(find.byKey(const ValueKey('import-handoff-!dm')), findsOneWidget);
  });

  testWidgets('a kept conversation can be read, searched and saved as a web page', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final export = _Export();
    final saved = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: ImportScreen(
          client: _Client(),
          export: export,
          passphrase: 'x',
          save: (file, name) async {
            saved.add(name);
            return '/home/sam/$name';
          },
        ),
      ),
    );
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('import-web-page')));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    expect(export.pages, hasLength(1));
    expect(saved.single, endsWith('.html'));

    await tester.tap(find.byKey(const ValueKey('import-history-!dm')));
    await tester.pumpAndSettle();
    expect(find.byType(ArchiveReader), findsOneWidget);
    expect(find.text('Are we still on for Saturday?'), findsOneWidget);
    expect(find.text('Picture: map.png'), findsOneWidget);
    expect(find.text('Mira: Are we still on for Saturday?'), findsOneWidget, reason: 'the reply quotes it');
    await tester.tap(find.byKey(const ValueKey('archive-search-toggle')));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('archive-search')), 'bridge');
    await tester.pump();
    expect(find.text('Are we still on for Saturday?'), findsNothing);
    expect(find.textContaining('See you at the bridge', findRichText: true), findsOneWidget);
  });

  testWidgets('an export is unlocked, then brought in step by step', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _Client();
    final tried = <String>[];
    await tester.pumpWidget(
      _app(
        AccountDataSection(
          client: client,
          pickFile: () async => '/home/sam/me.miscord',
          open: (path, passphrase) async {
            tried.add(passphrase);
            if (passphrase != 'right one') throw 'That passphrase doesn\'t open this export.';
            return _Export();
          },
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('import-choose')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('import-passphrase')), 'wrong');
    await tester.tap(find.byKey(const ValueKey('import-unlock')));
    await tester.pumpAndSettle();
    expect(find.textContaining('doesn\'t open'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('import-passphrase')), 'right one');
    await tester.tap(find.byKey(const ValueKey('import-unlock')));
    await tester.pumpAndSettle();

    expect(find.byType(ImportScreen), findsOneWidget);
    expect(find.textContaining('From Sam (@sam:old.example)'), findsOneWidget);
    // Leave one room out.
    await tester.tap(find.byKey(const ValueKey('import-room-!back')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('import-start')));
    await tester.pumpAndSettle();

    expect(client.steps, ['profile', 'settings', 'keys right one', '!haven', '!lounge', '!dm']);
    expect(find.text('Joined'), findsOneWidget);
    expect(find.text('Already in'), findsOneWidget);
    expect(find.text('Back Room'), findsNothing);
    expect(find.text('Takes an invite from them'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('import-dm-!dm')));
    await tester.pumpAndSettle();
    expect(client.dms.single, ['@mira:old.example']);
    expect(find.text('Asked them to a new conversation'), findsOneWidget);
    expect(find.byKey(const ValueKey('import-close')), findsOneWidget);
  });

  testWidgets('both fit a small phone with large text', (tester) async {
    // The real font: the test font's square letters wrap where Inter doesn't.
    await tester.runAsync(() async {
      final loader = FontLoader('Inter');
      for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
        loader.addFont(File('assets/fonts/Inter-$w.ttf').readAsBytes().then(ByteData.sublistView));
      }
      await loader.load();
    });
    final theme = buildTheme(Brightness.dark);
    final inter = theme.copyWith(textTheme: theme.textTheme.apply(fontFamily: 'Inter'));
    tester.view.physicalSize = const Size(360, 1600);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final client = _Client();
    await tester.pumpWidget(
      MaterialApp(
        theme: inter,
        home: Scaffold(
          body: SingleChildScrollView(
            child: AccountDataSection(client: client, newProgress: _Progress.new),
          ),
        ),
      ),
    );
    expect(brokenWords(find.byType(MaterialApp)), isEmpty);
    await tester.pumpWidget(
      MaterialApp(
        theme: inter,
        home: ImportScreen(client: client, export: _Export(), passphrase: 'x'),
      ),
    );
    expect(brokenWords(find.byType(MaterialApp)), isEmpty);
    await tester.tap(find.byKey(const ValueKey('import-start')));
    await tester.pumpAndSettle();
    expect(brokenWords(find.byType(MaterialApp)), isEmpty);
    await tester.pumpWidget(
      MaterialApp(
        theme: inter,
        home: ArchiveReader(export: _Export(), history: _Export().histories.single),
      ),
    );
    await tester.pumpAndSettle();
    expect(brokenWords(find.byType(MaterialApp)), isEmpty);
  });
}
