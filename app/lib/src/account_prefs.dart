import 'package:shared_preferences/shared_preferences.dart';

/// The name a setting of one account's is kept under on this device, so
/// that no other account signed in here reads it. Settings that are the
/// device's (its look, voice, downloads…) keep plain names.
String accountKey(String base, String userId) => '$base.$userId';

/// Account settings saved before there could be more than one account,
/// under their plain names.
const _fromBefore = ['knocked_rooms', 'spelling_words'];

/// Gives the first account the settings it saved before there could be
/// more, merged into any it has since. Call when the first account opens;
/// another account never gets them.
Future<void> adoptSettingsFromBefore(String userId) async {
  final prefs = await SharedPreferences.getInstance();
  for (final base in _fromBefore) {
    final old = prefs.getStringList(base);
    if (old == null) continue;
    final key = accountKey(base, userId);
    await prefs.setStringList(key, {...?prefs.getStringList(key), ...old}.toList());
    await prefs.remove(base);
  }
}
