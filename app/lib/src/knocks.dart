import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'rust/api/client.dart';

const _key = 'knocked_rooms';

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
  unawaited(_remember(roomId));
}

Future<void> _remember(String roomId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, {...?prefs.getStringList(_key), roomId}.toList());
  } catch (e) {
    debugPrint('knocks: $e');
  }
}

/// Whether we asked to join [roomId], forgetting it: its invite is the
/// answer, accepted once.
Future<bool> takeKnock(String roomId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final knocked = prefs.getStringList(_key) ?? const [];
    if (!knocked.contains(roomId)) return false;
    await prefs.setStringList(_key, [...knocked.where((id) => id != roomId)]);
    return true;
  } catch (e) {
    debugPrint('knocks: $e');
    return false;
  }
}
