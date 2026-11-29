import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/appearance.dart';
import 'package:miscord/src/screens/settings_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the shape is saved and loaded again', () async {
    SharedPreferences.setMockInitialValues({});
    expect((await Appearance.load()).value, ShapeStyle.rounded);
    await (await Appearance.load()).setShape(ShapeStyle.clipped);
    expect((await Appearance.load()).value, ShapeStyle.clipped);
  });

  test('an unknown saved shape falls back to rounded', () async {
    SharedPreferences.setMockInitialValues({'appearance.shape': 'wobbly'});
    expect((await Appearance.load()).value, ShapeStyle.rounded);
  });

  testWidgets('picking a shape changes the theme', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final appearance = Appearance();
    await tester.pumpWidget(
      ValueListenableBuilder<ShapeStyle>(
        valueListenable: appearance,
        builder: (context, shape, _) => MaterialApp(
          theme: buildTheme(Brightness.dark, shape: shape),
          home: Scaffold(body: AppearanceSection(appearance: appearance)),
        ),
      ),
    );
    await tester.tap(find.text('Squircle'));
    await tester.pump();
    // MaterialApp eases from one theme to the next.
    await tester.pump(const Duration(milliseconds: 300));
    expect(appearance.value, ShapeStyle.squircle);
    final context = tester.element(find.byType(AppearanceSection));
    expect(context.shapes.style, ShapeStyle.squircle);
    expect(context.shapes.control(), isA<ContinuousRectangleBorder>());
  });

  test('every style gives every shape', () {
    for (final style in ShapeStyle.values) {
      final s = MiscordShapes(style);
      for (final border in [
        s.avatar(40),
        s.icon(48),
        s.icon(48, active: true),
        s.control(),
        s.field(),
        s.surface(),
        s.corners(const BorderRadius.vertical(top: Radius.circular(8))),
      ]) {
        expect(border.getOuterPath(const Rect.fromLTWH(0, 0, 40, 40)).getBounds().isEmpty, isFalse);
      }
    }
  });
}
