import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/panel_sizes.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  home: Scaffold(body: child),
);

/// A panel on the left, as the channel list is, with the rest beside it.
Widget _left(PanelSizes sizes) => _app(
  Row(
    children: [
      SizedPanel(
        key: const Key('panel'),
        panel: Panel.channels,
        edge: AxisDirection.right,
        sizes: sizes,
        child: const ColoredBox(color: Colors.blue),
      ),
      const Expanded(child: SizedBox.expand()),
    ],
  ),
);

double _width(WidgetTester tester) => tester.getSize(find.byKey(const Key('panel'))).width;

Future<void> _drag(WidgetTester tester, Offset by) async {
  await tester.drag(find.byType(PanelEdge), by, touchSlopX: 0, touchSlopY: 0);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('dragging a panel\'s edge sizes it, within its limits, and is kept', (tester) async {
    final sizes = PanelSizes();
    await tester.runAsync(() => sizes.loaded);
    await tester.pumpWidget(_left(sizes));
    expect(_width(tester), Panel.channels.standard);

    await _drag(tester, const Offset(60, 0));
    expect(_width(tester), Panel.channels.standard + 60);

    await _drag(tester, const Offset(-1000, 0));
    expect(_width(tester), Panel.channels.least);

    await _drag(tester, const Offset(1000, 0));
    expect(_width(tester), Panel.channels.most);

    // Another run on this device opens it as it was left.
    final again = PanelSizes();
    await tester.runAsync(() => again.loaded);
    expect(again.of(Panel.channels), Panel.channels.most);
  });

  testWidgets('double-clicking a panel\'s edge puts it back to its default', (tester) async {
    final sizes = PanelSizes();
    await tester.runAsync(() => sizes.loaded);
    await tester.pumpWidget(_left(sizes));
    await _drag(tester, const Offset(80, 0));
    expect(_width(tester), Panel.channels.standard + 80);

    await tester.tap(find.byType(PanelEdge));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byType(PanelEdge));
    await tester.pumpAndSettle();
    expect(_width(tester), Panel.channels.standard);
    expect(sizes.chosen(Panel.channels), isNull);

    final again = PanelSizes();
    await tester.runAsync(() => again.loaded);
    expect(again.chosen(Panel.channels), isNull);
  });

  testWidgets('a panel on the right grows when its left edge is dragged left', (tester) async {
    final sizes = PanelSizes();
    await tester.runAsync(() => sizes.loaded);
    await tester.pumpWidget(
      _app(
        Row(
          children: [
            const Expanded(child: SizedBox.expand()),
            SizedPanel(
              key: const Key('panel'),
              panel: Panel.members,
              edge: AxisDirection.left,
              sizes: sizes,
              child: const ColoredBox(color: Colors.blue),
            ),
          ],
        ),
      ),
    );
    await _drag(tester, const Offset(-40, 0));
    expect(_width(tester), Panel.members.standard + 40);
  });

  testWidgets('a share sized for the first time starts from how big it shows', (tester) async {
    final sizes = PanelSizes();
    await tester.runAsync(() => sizes.loaded);
    // A call taking 200 of a 1000-high window, as much as it needs.
    await tester.pumpWidget(
      _app(
        Align(
          alignment: Alignment.topCenter,
          child: PanelEdge(panel: Panel.call, edge: AxisDirection.down, scale: 1000, sizes: sizes, measure: () => 0.2),
        ),
      ),
    );
    await _drag(tester, const Offset(0, 100));
    expect(sizes.of(Panel.call), closeTo(0.3, 1e-9));
  });
}
