import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/blocking.dart';
import 'package:miscord/src/theme.dart';

import 'screenshots/fake_client.dart';

void main() {
  late FakeClient client;

  setUp(() {
    client = FakeClient();
    blocking.attach(client);
  });
  tearDown(() => blocking.detach(client));

  Future<void> page(WidgetTester tester, String userId) => tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(
        body: Builder(
          builder: (context) =>
              TextButton(onPressed: () => toggleBlock(context, userId, 'Sam'), child: const Text('go')),
        ),
      ),
    ),
  );

  testWidgets('blocking asks first, then blocks', (tester) async {
    await page(tester, '@sam:x');
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('Block Sam?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirm-block')));
    await tester.pumpAndSettle();
    expect(client.blockCalls, ['block @sam:x']);
    expect(blocking.has('@sam:x'), isTrue);
    expect(find.text('Blocked Sam.'), findsOneWidget);
  });

  testWidgets('cancelling blocks nobody', (tester) async {
    await page(tester, '@sam:x');
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(client.blockCalls, isEmpty);
  });

  testWidgets('someone blocked is unblocked at once', (tester) async {
    client.blockedUsers.add(['@sam:x']);
    await tester.pump();
    expect(blocking.has('@sam:x'), isTrue);
    await page(tester, '@sam:x');
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(client.blockCalls, ['unblock @sam:x']);
    expect(blocking.has('@sam:x'), isFalse);
  });

  test('ourselves can\'t be blocked', () {
    expect(blocking.canBlock(client.userId()!), isFalse);
    expect(blocking.canBlock('@someone:else'), isTrue);
  });
}
