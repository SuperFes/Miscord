import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'timeline/message_list.dart' show ReadingPosition;

/// What was open: a room, a server's activity feed, or a mentions inbox.
enum PlaceView { room, activity, mentions, guide, events, unreads }

/// Where someone was: a server (null for Home), what was open in it, and
/// on a phone whether the conversation was showing rather than the list.
typedef Place = ({String? server, String? room, PlaceView view, bool chat});

/// Keeps the last place and reading positions between runs, so the app
/// opens where it was left.
abstract class PlaceStore {
  Future<Place?> load();
  Future<void> save(Place place);
  Future<Map<String, ReadingPosition>> loadPositions();
  Future<void> savePositions(Map<String, ReadingPosition> positions);

  /// Places visited lately (room or server IDs, newest first), for the
  /// quick switcher.
  Future<List<String>> loadRecent();
  Future<void> saveRecent(List<String> recent);
}

/// Reading positions kept; the oldest go first.
const _maxPositions = 200;

/// [PlaceStore] in shared preferences, per account.
class PrefsPlaceStore implements PlaceStore {
  PrefsPlaceStore(String userId)
    : _placeKey = 'place.$userId',
      _positionsKey = 'reading.$userId',
      _recentKey = 'recent.$userId';

  final String _placeKey;
  final String _positionsKey;
  final String _recentKey;

  /// Forgets an account's place, on signing out.
  static Future<void> forget(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('place.$userId');
    await prefs.remove('reading.$userId');
    await prefs.remove('recent.$userId');
  }

  @override
  Future<Place?> load() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_placeKey);
      if (raw == null) return null;
      final json = jsonDecode(raw) as Map<String, dynamic>;
      return (
        server: json['server'] as String?,
        room: json['room'] as String?,
        view: PlaceView.values.asNameMap()[json['view']] ?? PlaceView.room,
        chat: json['chat'] as bool? ?? false,
      );
    } catch (e) {
      debugPrint('last place: $e');
      return null;
    }
  }

  @override
  Future<void> save(Place place) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _placeKey,
      jsonEncode({'server': place.server, 'room': place.room, 'view': place.view.name, 'chat': place.chat}),
    );
  }

  @override
  Future<Map<String, ReadingPosition>> loadPositions() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_positionsKey);
      if (raw == null) return {};
      return {
        for (final MapEntry(:key, :value) in (jsonDecode(raw) as Map<String, dynamic>).entries)
          if (value case [final String eventId, final num fromBottom])
            key: (eventId: eventId, fromBottom: fromBottom.toDouble()),
      };
    } catch (e) {
      debugPrint('reading positions: $e');
      return {};
    }
  }

  @override
  Future<void> savePositions(Map<String, ReadingPosition> positions) async {
    final entries = positions.entries.toList();
    final kept = entries.skip(entries.length > _maxPositions ? entries.length - _maxPositions : 0);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _positionsKey,
      jsonEncode({
        for (final e in kept) e.key: [e.value.eventId, e.value.fromBottom],
      }),
    );
  }

  @override
  Future<List<String>> loadRecent() async {
    try {
      return (await SharedPreferences.getInstance()).getStringList(_recentKey) ?? [];
    } catch (e) {
      debugPrint('recent places: $e');
      return [];
    }
  }

  @override
  Future<void> saveRecent(List<String> recent) async =>
      (await SharedPreferences.getInstance()).setStringList(_recentKey, recent);
}
