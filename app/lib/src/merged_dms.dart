import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _key = 'merged_dms';

/// Whether the direct messages list shows every account's on this device
/// together, each marked with its account; off unless chosen, since some
/// keep their accounts apart.
final mergedDms = ValueNotifier<bool>(false);

bool _loaded = false;

/// Reads the choice once.
Future<void> loadMergedDms() async {
  if (_loaded) return;
  _loaded = true;
  try {
    mergedDms.value = (await SharedPreferences.getInstance()).getBool(_key) ?? false;
  } catch (e) {
    debugPrint('merged DMs: $e');
  }
}

Future<void> setMergedDms(bool on) async {
  mergedDms.value = on;
  try {
    await (await SharedPreferences.getInstance()).setBool(_key, on);
  } catch (e) {
    debugPrint('merged DMs: $e');
  }
}
