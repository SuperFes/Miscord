import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/roles.dart';

Member _m(String name) =>
    Member(userId: '@${name.toLowerCase()}:example.org', name: name, canKick: false, canBan: false);

Widget _list(List<MemberGroup> groups) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  home: Scaffold(
    body: Row(children: [MemberList(groups: groups)]),
  ),
);

void main() {
  testWidgets('a big member list can be searched, by name or Matrix ID', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _list([
        MemberGroup(name: 'Moderators', members: [_m('Lena'), _m('Kai')]),
        MemberGroup(name: 'Members', members: [for (var i = 0; i < 14; i++) _m('Guest$i')]),
      ]),
    );
    expect(find.text('Lena'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'le');
    await tester.pump();
    expect(find.text('Lena'), findsOneWidget);
    expect(find.text('Kai'), findsNothing);
    expect(find.text('MODERATORS — 1'), findsOneWidget);
    expect(find.textContaining('MEMBERS'), findsNothing, reason: 'groups with nobody matching go');

    await tester.enterText(find.byType(TextField), 'guest1');
    await tester.pump();
    expect(find.text('MEMBERS — 5'), findsOneWidget, reason: 'Guest1 and Guest10 to Guest13');

    await tester.enterText(find.byType(TextField), '@kai:example');
    await tester.pump();
    expect(find.text('Kai'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'zed');
    await tester.pump();
    expect(find.text('Nobody here goes by “zed”.'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear'));
    await tester.pump();
    expect(find.text('Lena'), findsOneWidget);
    expect(find.text('Kai'), findsOneWidget);
  });

  testWidgets('a small one has no search', (tester) async {
    await tester.pumpWidget(
      _list([
        MemberGroup(name: 'Members', members: [_m('Lena'), _m('Kai')]),
      ]),
    );
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets("a member's own label shows beside their name", (tester) async {
    await tester.pumpWidget(
      _list([
        MemberGroup(
          name: 'Members',
          members: [
            Member(userId: '@gm:x', name: 'Rowan', label: 'GM', canKick: false, canBan: false),
            _m('Kai'),
          ],
        ),
      ]),
    );
    expect(find.widgetWithText(MemberLabel, 'GM'), findsOneWidget);
    expect(find.byType(MemberLabel), findsOneWidget, reason: 'only who has one');
  });
}
