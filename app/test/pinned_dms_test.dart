import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/media.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/dm_actions.dart';
import 'package:miscord/src/widgets/server_rail.dart';

import 'screenshots/fake_client.dart';

final _none = Unread(notifications: BigInt.zero, highlights: BigInt.zero, hasUnread: false);
final _two = Unread(notifications: BigInt.two, highlights: BigInt.zero, hasUnread: true);

RoomSummary _dm(String id, String name, {bool pinned = false, Unread? unread}) => RoomSummary(
  roomId: id,
  name: name,
  unread: unread ?? _none,
  notify: NotifyLevel.all,
  memberCount: BigInt.two,
  pinned: pinned,
);

Future<List<(String, bool)>> _rail(WidgetTester tester, List<RoomSummary> dms, List<String> pinned) async {
  final pins = <(String, bool)>[];
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
      home: MediaScope(
        cache: MediaCache(FixtureMedia()),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              height: 900,
              child: ServerRail(
                servers: const [],
                selected: null,
                onSelect: (_) {},
                onAddServer: () {},
                directMessages: dms,
                pinnedDms: pinned,
                dmActions: DmActions(
                  close: (_) {},
                  leave: (_) {},
                  rename: (_) {},
                  pin: (dm, p) => pins.add((dm.roomId, p)),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return pins;
}

List<String> _tips(WidgetTester tester) =>
    tester.widgetList<RailIcon>(find.byType(RailIcon)).map((r) => r.tooltip).toList();

void main() {
  testWidgets('pinned DMs show under Home in their order, read or not, before unread ones', (tester) async {
    // Most recent first, as the list has them.
    final dms = [
      _dm('!uma', 'Uma', unread: _two),
      _dm('!theo', 'Theo', pinned: true),
      _dm('!old', 'Old friend'),
      _dm('!mira', 'Mira', pinned: true, unread: _two),
    ];
    await _rail(tester, dms, ['!mira', '!theo']);
    expect(_tips(tester).take(4), ['Home', 'Mira', 'Theo', 'Uma']);
    expect(_tips(tester), isNot(contains('Old friend')));
  });

  testWidgets('a rail DM\'s menu unpins it, and offers no Close while pinned', (tester) async {
    final pins = await _rail(tester, [_dm('!theo', 'Theo', pinned: true)], ['!theo']);
    await tester.tap(find.byTooltip('Theo'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text('Close DM'), findsNothing);
    await tester.tap(find.text('Unpin from sidebar'));
    await tester.pumpAndSettle();
    expect(pins, [('!theo', false)]);
  });

  testWidgets('an unread DM in the rail can be pinned from its menu', (tester) async {
    final pins = await _rail(tester, [_dm('!uma', 'Uma', unread: _two)], const []);
    await tester.tap(find.byTooltip('Uma'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text('Close DM'), findsOneWidget);
    await tester.tap(find.text('Pin to sidebar'));
    await tester.pumpAndSettle();
    expect(pins, [('!uma', true)]);
  });
}
