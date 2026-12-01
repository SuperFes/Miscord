import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/screens/channel_permissions.dart';
import 'package:miscord/src/theme.dart';

import 'screenshots/fake_client.dart';

Future<void> _show(WidgetTester tester, FakeClient client) async {
  tester.view.physicalSize = const Size(900, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: ChannelPermissionsScreen(client: client, serverId: '!haven', channelId: '!news', channelName: '#news'),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _choice(String permission, String tooltip) => find.descendant(
  of: find.ancestor(of: find.text(permission), matching: find.byType(Row)).first,
  matching: find.byTooltip(tooltip),
);

void main() {
  testWidgets('an announcement channel: @everyone may not post, moderators may', (tester) async {
    final client = FakeClient()
      ..overrideWarnings = const [OverrideWarning(roleId: '!role-host', permission: Permission.sendMessages)];
    await _show(tester, client);
    // @everyone is picked first.
    expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '@everyone')).selected, isTrue);
    await tester.tap(_choice('Send messages', 'Deny'));
    await tester.pump();
    expect(find.widgetWithText(ChoiceChip, '@everyone •'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Moderator'));
    await tester.pump();
    await tester.tap(_choice('Send messages', 'Allow'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    final saved = {for (final o in client.savedOverrides.single) o.roleId: 'allow ${o.allow} deny ${o.deny}'};
    expect(saved, {
      'everyone': 'allow [] deny [Permission.sendMessages]',
      '!role-mod': 'allow [Permission.sendMessages] deny []',
    });
    expect(find.text('Event Host can still send messages here, because a role below it can.'), findsOneWidget);
  });

  testWidgets('what a channel already says shows, and can\'t change without the power', (tester) async {
    final client = FakeClient()
      ..overridesNow = const ChannelOverrides(
        overrides: [
          ChannelOverride(roleId: 'everyone', allow: [], deny: [Permission.addReactions]),
        ],
        canEdit: false,
      );
    await _show(tester, client);
    expect(find.widgetWithText(ChoiceChip, '@everyone •'), findsOneWidget);
    expect(find.text('You don\'t have permission to change this.'), findsOneWidget);
    await tester.tap(_choice('Add reactions', 'Allow'));
    await tester.pump();
    expect(find.text('Save changes'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Save changes')).dy, greaterThan(1200), reason: 'nothing changed');
  });
}
