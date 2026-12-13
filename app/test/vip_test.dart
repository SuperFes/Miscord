import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/vip.dart';
import 'package:miscord/src/widgets/notify_menu.dart';

import 'screenshots/fake_client.dart';

void main() {
  late FakeClient client;

  setUp(() {
    client = FakeClient();
    vips.attach(client);
  });
  tearDown(() => vips.detach(client));

  Future<void> page(WidgetTester tester, String id) => tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(onPressed: () => toggleVip(context, id, 'Mum'), child: const Text('go')),
        ),
      ),
    ),
  );

  testWidgets('making someone a VIP and back', (tester) async {
    await page(tester, '@mum:x');
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(client.vipCalls, ['on @mum:x']);
    expect(vips.has('@mum:x'), isTrue);
    expect(find.textContaining('Mum always gets through'), findsOneWidget);
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(client.vipCalls, ['on @mum:x', 'off @mum:x']);
    expect(vips.has('@mum:x'), isFalse);
  });

  testWidgets('a refusal puts the list back', (tester) async {
    client.vipFails = true;
    await page(tester, '!alerts:x');
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(vips.has('!alerts:x'), isFalse);
    expect(find.textContaining('Couldn\'t change Mum'), findsOneWidget);
  });

  testWidgets('a channel\'s menu offers it, ticked once chosen', (tester) async {
    await vips.set('!c:x', true);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: notifyMenuItems(
                context,
                noun: 'channel',
                level: NotifyLevel.mute,
                unread: false,
                onMarkRead: () {},
                onLevel: (_) {},
                vipId: '!c:x',
              ),
            ),
          ),
        ),
      ),
    );
    final item = find.byKey(const ValueKey('vip-toggle'));
    expect(item, findsOneWidget);
    expect(find.descendant(of: item, matching: find.byIcon(Icons.check_rounded)), findsOneWidget);
  });

  test('ourselves can\'t be a VIP', () {
    expect(vips.canSet(client.userId()!), isFalse);
    expect(vips.canSet('@someone:else'), isTrue);
  });
}
