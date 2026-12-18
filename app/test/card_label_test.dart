import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/media.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/profile_card.dart';

import 'screenshots/fake_client.dart';

Future<void> _card(WidgetTester tester, {String? label}) async {
  tester.view.physicalSize = const Size(900, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  const id = '@kai:example.org';
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(
        body: MediaScope(
          cache: MediaCache(FixtureMedia()),
          child: Center(
            child: ProfileCard(
              user: (userId: id, name: 'Kai', avatarUrl: null, role: null),
              load: () async => UserCard(
                links: const [],
                userId: id,
                displayName: 'Kai',
                label: label,
                themeColors: const [],
                playing: const [],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  testWidgets('a label of their own in the server shows beside their name on the card', (tester) async {
    await _card(tester, label: 'GM');
    expect(find.byKey(const ValueKey('card-label')), findsOneWidget);
    expect(find.text('GM'), findsOneWidget);
  });

  testWidgets('no label, none shown', (tester) async {
    await _card(tester);
    expect(find.byKey(const ValueKey('card-label')), findsNothing);
  });
}
