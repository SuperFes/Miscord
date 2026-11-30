import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _compressKey = 'compress_pictures';

/// Whether big pictures are sent as a smaller copy; off unless chosen, as
/// in Discord, which sends pictures as they are.
Future<bool> compressPictures() async {
  try {
    return (await SharedPreferences.getInstance()).getBool(_compressKey) ?? false;
  } catch (e) {
    debugPrint('upload settings: $e');
    return false;
  }
}

Future<void> setCompressPictures(bool on) async => (await SharedPreferences.getInstance()).setBool(_compressKey, on);
