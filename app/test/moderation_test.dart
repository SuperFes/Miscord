import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/media.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/moderation.dart';
import 'package:miscord/src/widgets/roles.dart';

import 'screenshots/fake_client.dart';

Future<void> _show(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1000, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(
        body: MediaScope(cache: MediaCache(FixtureMedia()), child: child),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('members we outrank can be kicked or banned from their menu', (tester) async {
    final removed = <String>[];
    await _show(
      tester,
      Align(
        alignment: Alignment.centerRight,
        child: MemberList(
          groups: const [
            MemberGroup(
              name: 'Members',
              members: [
                Member(userId: '@kai:example.org', name: 'Kai', canKick: true, canBan: true),
                Member(userId: '@boss:example.org', name: 'Boss'),
              ],
            ),
          ],
          onRemove: (m, {required ban}) => removed.add('${ban ? 'ban' : 'kick'} ${m.userId}'),
        ),
      ),
    );

    await tester.tap(find.text('Kai'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ban Kai'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kai'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kick Kai'));
    await tester.pumpAndSettle();
    expect(removed, ['ban @kai:example.org', 'kick @kai:example.org']);

    // Someone we don't outrank has no menu at all.
    await tester.longPress(find.text('Boss'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Kick'), findsNothing);
  });

  testWidgets('a member is timed out from their menu, for a while and a reason, and it shows', (tester) async {
    final timedOut = <String>[];
    await _show(
      tester,
      Align(
        alignment: Alignment.centerRight,
        child: MemberList(
          groups: [
            MemberGroup(
              name: 'Members',
              members: [
                const Member(userId: '@kai:example.org', name: 'Kai', canKick: true, canTimeout: true),
                Member(
                  userId: '@troll:example.org',
                  name: 'Troll',
                  canKick: true,
                  canTimeout: true,
                  timedOutUntil: BigInt.from(DateTime(2030).millisecondsSinceEpoch),
                ),
              ],
            ),
          ],
          onTimeout: (m) => timedOut.add(m.userId),
        ),
      ),
    );
    expect(find.byTooltip('Timed out'), findsOneWidget);
    await tester.tap(find.text('Kai'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Timeout Kai'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Troll'));
    await tester.pumpAndSettle();
    expect(find.text('Timeout Troll'), findsNothing);
    await tester.tap(find.text('Remove timeout'));
    await tester.pumpAndSettle();
    expect(timedOut, ['@kai:example.org', '@troll:example.org']);
  });

  testWidgets('a timeout asks how long, and why', (tester) async {
    TimeoutChoice? choice;
    await _show(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => choice = await confirmTimeout(context, name: 'Kai'),
          child: const Text('go'),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 hour'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'cool off');
    await tester.tap(find.widgetWithText(FilledButton, 'Timeout'));
    await tester.pumpAndSettle();
    expect(choice, (minutes: 60, reason: 'cool off'));
  });

  testWidgets('kicking asks first, with a reason to give', (tester) async {
    Removal? removal = (reason: 'unset', purgeHours: -1);
    await _show(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => removal = await confirmRemoval(context, name: 'Kai', server: 'Gamers', ban: false),
          child: const Text('go'),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('Kick Kai?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(removal, isNull);

    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'spamming');
    // Their last day of messages go too.
    await tester.tap(find.text('Don\'t delete any'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('The last 24 hours').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Kick'));
    await tester.pumpAndSettle();
    expect(removal, (reason: 'spamming', purgeHours: 24));
  });

  testWidgets('the bans list lifts a ban', (tester) async {
    final client = FakeClient()
      ..bansNow = [
        const Ban(userId: '@spam:example.org', name: 'Spammer', reason: 'links everywhere'),
        const Ban(userId: '@troll:example.org'),
      ];
    await _show(tester, BansDialog(client: client, serverId: '!gamers', serverName: 'Gamers'));
    await tester.pumpAndSettle();
    expect(find.text('Spammer'), findsOneWidget);
    expect(find.text('“links everywhere”'), findsOneWidget);
    expect(find.text('@troll:example.org'), findsOneWidget);

    await tester.tap(find.text('Unban').first);
    await tester.pumpAndSettle();
    expect(client.moderated, ['unban @spam:example.org']);
    expect(find.text('Spammer'), findsNothing);
    expect(find.text('Unban'), findsOneWidget);
  });
}
