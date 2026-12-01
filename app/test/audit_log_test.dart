import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/media.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/screens/audit_log.dart';
import 'package:miscord/src/theme.dart';

import 'screenshots/fake_client.dart';

AuditEntry _entry(AuditAction action, String text, {String room = '!general', String? reason, int minutesAgo = 1}) =>
    AuditEntry(
      timestampMs: BigInt.from(DateTime.now().subtract(Duration(minutes: minutesAgo)).millisecondsSinceEpoch),
      actor: '@mira:example.org',
      actorName: 'Mira',
      action: action,
      text: text,
      roomId: room,
      reason: reason,
    );

void main() {
  testWidgets('the audit log lists who did what, where and why, and filters', (tester) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = FakeClient()
      ..auditEntries = [
        _entry(AuditAction.ban, 'banned Troll', room: '!haven', reason: 'spam links'),
        _entry(AuditAction.deleteMessage, 'deleted a message by Troll', minutesAgo: 2),
        _entry(AuditAction.roles, 'changed the roles', room: '!haven', minutesAgo: 3),
      ];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: MediaScope(
          cache: MediaCache(FixtureMedia()),
          child: AuditLogScreen(
            client: client,
            serverId: '!haven',
            places: const {'!haven': 'Nerd Haven', '!general': '#general'},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mira banned Troll', findRichText: true), findsOneWidget);
    expect(find.text('“spam links”'), findsOneWidget);
    expect(find.textContaining('#general · '), findsOneWidget);
    expect(find.textContaining('Nerd Haven · '), findsNWidgets(2));

    await tester.tap(find.text('Kicks, bans and timeouts'));
    await tester.pump();
    expect(find.text('Mira banned Troll', findRichText: true), findsOneWidget);
    expect(find.text('Mira changed the roles', findRichText: true), findsNothing);

    await tester.ensureVisible(find.text('Channels and settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Channels and settings'));
    await tester.pump();
    expect(find.text('Nothing here yet.'), findsOneWidget);
  });
}
