import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/identity_warnings.dart';

import 'screenshots/fake_client.dart';

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
  home: Scaffold(body: child),
);

void main() {
  testWidgets('a changed identity is said until acknowledged', (tester) async {
    final client = FakeClient();
    await tester.pumpWidget(_app(IdentityWarnings(client: client, roomId: '!r')));
    expect(find.byType(Container), findsNothing);

    client.identityWarnings.add(const [
      IdentityWarning(userId: '@mira:x', name: 'Mira', change: IdentityChange.changed),
      IdentityWarning(userId: '@kai:x', name: 'Kai', change: IdentityChange.verifiedChanged),
    ]);
    await tester.pump();
    expect(find.textContaining('Mira\'s identity changed.'), findsOneWidget);
    expect(find.textContaining('since you verified them'), findsOneWidget);
    expect(find.text('Withdraw verification'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('identity-ok-@mira:x')));
    await tester.pump();
    expect(client.acknowledged, ['@mira:x']);

    client.identityWarnings.add(const []);
    await tester.pumpAndSettle();
    expect(find.textContaining('identity changed'), findsNothing);
  });

  testWidgets('sending only to verified sessions is on, and turning it off is kept, from the next start', (
    tester,
  ) async {
    final client = FakeClient();
    await tester.pumpWidget(_app(VerifiedSessionsOnlyTile(client: client)));
    expect(tester.widget<SwitchListTile>(find.byKey(const ValueKey('verified-sessions-only'))).value, isTrue);
    expect(find.textContaining('next starts'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('verified-sessions-only')));
    await tester.pump();
    expect(client.verifiedOnly, isFalse);
    expect(find.textContaining('next starts'), findsOneWidget);
  });
}
