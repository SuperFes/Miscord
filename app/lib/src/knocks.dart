import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'account_prefs.dart';
import 'rust/api/client.dart';

/// Asks to join [roomId] by its [address] (the ID, an alias or a link),
/// and remembers asking: the invite that lets us in is accepted for us.
Future<void> knockOn(
  MiscordClient client, {
  required String address,
  required String roomId,
  List<String> via = const [],
}) async {
  await client.knock(space: address, via: via);
  // Without holding up whoever asked.
  unawaited(_remember(client, roomId));
}

/// Kept per account: another account here invited to the room didn't ask.
String _key(MiscordClient client) => accountKey('knocked_rooms', client.userId() ?? '');

Future<void> _remember(MiscordClient client, String roomId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final key = _key(client);
    await prefs.setStringList(key, {...?prefs.getStringList(key), roomId}.toList());
  } catch (e) {
    debugPrint('knocks: $e');
  }
}

/// Whether we asked to join [roomId], forgetting it: its invite is the
/// answer, accepted once.
Future<bool> takeKnock(MiscordClient client, String roomId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final key = _key(client);
    final knocked = prefs.getStringList(key) ?? const [];
    if (!knocked.contains(roomId)) return false;
    await prefs.setStringList(key, [...knocked.where((id) => id != roomId)]);
    return true;
  } catch (e) {
    debugPrint('knocks: $e');
    return false;
  }
}
