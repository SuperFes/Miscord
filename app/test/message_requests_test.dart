import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';

import 'screenshots/fake_client.dart';

class _Reporting extends FakeClient {
  final reported = <(String, String)>[];

  @override
  Future<void> reportInvite({required String roomId, required String reason}) async => reported.add((roomId, reason));
}

void main() {
  testWidgets('a stranger\'s DM waits in Message requests, picture hidden, to be reported', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _Reporting();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
        home: HomeScreen(
          client: client,
          media: FixtureMedia(),
          onSessionChanged: () {},
          onLogout: () {},
          initialRoom: '!dm2',
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    await settle();
    expect(find.text('INVITES — 1'), findsOneWidget, reason: 'the server invite, from someone we know');
    expect(find.text('MESSAGE REQUESTS — 1'), findsOneWidget);
    expect(find.byTooltip('Accept'), findsOneWidget, reason: 'only the ordinary invite accepts from the list');
    await tester.tap(find.text('Noor').first);
    await settle();
    expect(find.textContaining('A message request'), findsOneWidget);
    await tester.tap(find.text('Report as spam'));
    await settle();
    await tester.enterText(find.byType(TextField).last, 'crypto scam');
    await tester.tap(find.text('Report'));
    await settle();
    expect(client.reported, [('!noor', 'crypto scam')]);
  });
}
