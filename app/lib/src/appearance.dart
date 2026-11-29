import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme.dart';

const _shapeKey = 'appearance.shape';

/// How the app looks on this device: for now, the shape of its corners.
class Appearance extends ValueNotifier<ShapeStyle> {
  Appearance([super.shape = ShapeStyle.rounded]);

  /// The saved choice; the default when there's none or it can't be read.
  static Future<Appearance> load() async {
    try {
      final saved = (await SharedPreferences.getInstance()).getString(_shapeKey);
      return Appearance(ShapeStyle.values.asNameMap()[saved] ?? ShapeStyle.rounded);
    } catch (e) {
      debugPrint('appearance: $e');
      return Appearance();
    }
  }

  Future<void> setShape(ShapeStyle shape) async {
    value = shape;
    try {
      await (await SharedPreferences.getInstance()).setString(_shapeKey, shape.name);
    } catch (e) {
      debugPrint('save appearance: $e');
    }
  }
}

/// Hands the [Appearance] down to the settings that change it.
class AppearanceScope extends InheritedNotifier<Appearance> {
  const AppearanceScope({super.key, required Appearance appearance, required super.child})
    : super(notifier: appearance);

  static Appearance? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppearanceScope>()?.notifier;
}
