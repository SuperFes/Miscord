import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/account_export.dart';
import 'package:miscord/src/rust/api/account_handover.dart';
import 'package:miscord/src/screens/handover.dart';
import 'package:miscord/src/theme.dart';

import 'screenshots/fake_client.dart';
import 'screenshots/fit_check.dart';

class _Client extends FakeClient {
  final asked = <(String, String, bool)>[];
  int waiting = 0;
  final acceptedFrom = <List<String>>[];

  @override
  List<HandoverStep> handoverSteps() => const [
    HandoverStep(roomId: '!haven', name: 'Nerd Haven', kind: ExportedRoomKind.server),
    HandoverStep(roomId: '!general', name: 'general', kind: ExportedRoomKind.room, server: 'Nerd Haven'),
    HandoverStep(roomId: '!mods', name: 'mods-only', kind: ExportedRoomKind.room, server: 'Nerd Haven'),
    HandoverStep(roomId: '!lounge', name: 'Open Lounge', kind: ExportedRoomKind.room),
    HandoverStep(roomId: '!dm', name: 'Mira', kind: ExportedRoomKind.direct),
  ];

  @override
  Future<HandedOn> handOnRoom({required String roomId, required String to, required bool give}) async {
    asked.add((roomId, to, give));
    return switch (roomId) {
      '!haven' => HandedOn(reach: const HandoverReach.invited(), level: 100, roles: 2),
      '!lounge' => const HandedOn(reach: HandoverReach.noPower(), roles: 0),
      _ => const HandedOn(reach: HandoverReach.invited(), roles: 0),
    };
  }

  @override
  Future<int> handoverInvites({required List<String> from}) async => waiting;

  @override
  Future<AcceptedHandover> acceptHandover({required List<String> from}) async {
    acceptedFrom.add(from);
    return const AcceptedHandover(joined: 4, failed: 0);
  }
}

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  test('Matrix IDs', () {
    expect(looksLikeUserId('@sam:miscord.me'), isTrue);
    expect(looksLikeUserId(' @sam:miscord.me '), isTrue);
    expect(looksLikeUserId('sam:miscord.me'), isFalse);
    expect(looksLikeUserId('@sam'), isFalse);
  });

  testWidgets('the old account asks the new one in, where picked, and says what came of each', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _Client();
    await tester.pumpWidget(
      _app(HandoverSection(client: client, ownUserId: '@sam:old.example', ownAccounts: const ['@sam:miscord.me'])),
    );
    await tester.pump();
    expect(find.text('INVITES FROM YOUR OTHER ACCOUNT'), findsNothing);
    OutlinedButton next() => tester.widget<OutlinedButton>(find.byKey(const ValueKey('handover-next')));
    await tester.enterText(find.byKey(const ValueKey('handover-to')), '@sam:old.example');
    await tester.pump();
    expect(next().onPressed, isNull, reason: 'not to itself');
    await tester.tap(find.byKey(const ValueKey('handover-own-@sam:miscord.me')));
    await tester.pump();
    expect(next().onPressed, isNotNull);
    await tester.tap(find.byKey(const ValueKey('handover-next')));
    await tester.pumpAndSettle();

    expect(find.byType(HandoverScreen), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('handover-step-!mods')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('handover-run')));
    await tester.pumpAndSettle();
    expect(client.asked.map((a) => a.$1), ['!haven', '!general', '!lounge', '!dm']);
    expect(client.asked.every((a) => a.$2 == '@sam:miscord.me' && a.$3), isTrue);
    expect(find.text('Invited, given your level and your 2 roles'), findsOneWidget);
    expect(find.text('Only some members may invite here: ask one'), findsOneWidget);
    expect(find.text('mods-only'), findsNothing);
    expect(find.byKey(const ValueKey('handover-next-steps')), findsOneWidget);
    expect(find.byKey(const ValueKey('handover-close')), findsOneWidget);
  });

  testWidgets('roles can be kept back', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _Client();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: HandoverScreen(client: client, ownUserId: '@sam:old.example', to: '@sam:miscord.me'),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('handover-give')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('handover-run')));
    await tester.pumpAndSettle();
    expect(client.asked.every((a) => !a.$3), isTrue);
  });

  testWidgets('the new account accepts the old one\'s invites at once', (tester) async {
    final client = _Client()..waiting = 4;
    await tester.pumpWidget(
      _app(HandoverSection(client: client, ownUserId: '@sam:miscord.me', ownAccounts: const ['@sam:old.example'])),
    );
    await tester.pump();
    expect(find.textContaining('asked this one into 4 places'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('handover-accept')));
    await tester.pumpAndSettle();
    expect(client.acceptedFrom.single, ['@sam:old.example']);
    expect(find.text('Joined 4.'), findsOneWidget);
  });

  testWidgets('both fit a small phone with large text', (tester) async {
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
    final client = _Client()..waiting = 3;
    await tester.pumpWidget(
      MaterialApp(
        theme: inter,
        home: Scaffold(
          body: SingleChildScrollView(
            child: HandoverSection(client: client, ownUserId: '@sam:miscord.me', ownAccounts: const ['@sam:old.example']),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(brokenWords(find.byType(MaterialApp)), isEmpty);
    await tester.pumpWidget(
      MaterialApp(
        theme: inter,
        home: HandoverScreen(client: client, ownUserId: '@sam:old.example', to: '@sam:miscord.me'),
      ),
    );
    expect(brokenWords(find.byType(MaterialApp)), isEmpty);
    await tester.tap(find.byKey(const ValueKey('handover-run')));
    await tester.pumpAndSettle();
    expect(brokenWords(find.byType(MaterialApp)), isEmpty);
  });
}
