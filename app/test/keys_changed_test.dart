import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';

import 'screenshots/fake_client.dart';

Future<void> _open(WidgetTester tester, FakeClient client, {required VoidCallback onLogout}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
      home: HomeScreen(client: client, media: FixtureMedia(), onSessionChanged: () {}, onLogout: onLogout),
    ),
  );
  // Not pumpAndSettle: the typing dots in an open channel never stop.
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  testWidgets('a session whose keys changed under it says so, and signs in again', (tester) async {
    var signedOut = 0;
    await _open(tester, FakeClient()..keysChangedNow = true, onLogout: () => signedOut++);
    expect(find.textContaining('encryption keys changed'), findsOneWidget);
    await tester.tap(find.text('Sign in again'));
    expect(signedOut, 1);
  });

  testWidgets('a session with its own keys says nothing of them', (tester) async {
    await _open(tester, FakeClient(), onLogout: () {});
    expect(find.textContaining('encryption keys changed'), findsNothing);
  });
}
