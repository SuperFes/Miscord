import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import 'clock.dart';
import 'rust/api/client.dart';

/// Where saved messages are kept: our account data, so every device of
/// ours has the same list and nobody else sees it. Only where each message
/// is goes there, never what it says.
const savedKind = 'com.miscord.saved';

/// A message kept for later, as Slack's Later and Telegram's Saved
/// Messages, maybe with a time to be reminded of it.
@immutable
class SavedItem {
  const SavedItem({required this.roomId, required this.eventId, required this.savedAt, this.remindAt});

  final String roomId;
  final String eventId;
  final DateTime savedAt;
  final DateTime? remindAt;

  SavedItem withReminder(DateTime? at) => SavedItem(roomId: roomId, eventId: eventId, savedAt: savedAt, remindAt: at);

  static SavedItem? fromJson(Object? json) {
    if (json is! Map) return null;
    final room = json['room_id'];
    final event = json['event_id'];
    if (room is! String || event is! String) return null;
    DateTime? time(Object? ms) => ms is int ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
    return SavedItem(
      roomId: room,
      eventId: event,
      savedAt: time(json['saved_at']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      remindAt: time(json['remind_at']),
    );
  }

  Map<String, Object> toJson() => {
    'room_id': roomId,
    'event_id': eventId,
    'saved_at': savedAt.millisecondsSinceEpoch,
    if (remindAt case final at?) 'remind_at': at.millisecondsSinceEpoch,
  };
}

/// Our saved messages, kept in step with our other devices, and their
/// reminders, which every device running Miscord gives when they're due.
class SavedMessages extends ChangeNotifier {
  SavedMessages({required Stream<String> changes, required this.write, this.onRemind}) {
    _sub = changes.listen(_read);
  }

  /// Saved messages in [client]'s account data.
  factory SavedMessages.of(MiscordClient client, {void Function(SavedItem item)? onRemind}) => SavedMessages(
    changes: client.watchAccountSettings(kind: savedKind),
    write: (json) => client.setAccountSettings(kind: savedKind, json: json),
    onRemind: onRemind,
  );

  final Future<void> Function(String json) write;

  /// Called as a reminder comes due, or on starting for one that came due
  /// while Miscord was closed.
  void Function(SavedItem item)? onRemind;

  late final StreamSubscription<String> _sub;
  Timer? _next;
  bool _disposed = false;

  /// Newest saved first.
  List<SavedItem> get items => _items;
  List<SavedItem> _items = const [];

  SavedItem? itemFor(String eventId) {
    for (final i in _items) {
      if (i.eventId == eventId) return i;
    }
    return null;
  }

  bool isSaved(String eventId) => itemFor(eventId) != null;

  void _read(String json) {
    try {
      final saved = (jsonDecode(json) as Map)['saved'];
      _items = [for (final i in saved is List ? saved : const []) ?SavedItem.fromJson(i)]
        ..sort((a, b) => b.savedAt.compareTo(a.savedAt));
    } catch (e) {
      debugPrint('saved messages unreadable: $e');
      return;
    }
    _changed();
  }

  void _changed() {
    if (_disposed) return;
    _remindLater();
    notifyListeners();
  }

  Future<void> _put(List<SavedItem> items) async {
    final before = _items;
    _items = items..sort((a, b) => b.savedAt.compareTo(a.savedAt));
    _changed();
    try {
      await write(
        jsonEncode({
          'saved': [for (final i in _items) i.toJson()],
        }),
      );
    } catch (_) {
      _items = before;
      _changed();
      rethrow;
    }
  }

  /// Keeps a message for later; with [remindAt], to be reminded of then.
  Future<void> save(String roomId, String eventId, {DateTime? remindAt}) {
    final existing = itemFor(eventId);
    final item =
        existing?.withReminder(remindAt ?? existing.remindAt) ??
        SavedItem(roomId: roomId, eventId: eventId, savedAt: clock(), remindAt: remindAt);
    return _put([
      for (final i in _items)
        if (i.eventId != eventId) i,
      item,
    ]);
  }

  /// Takes a message out of the list, its reminder with it.
  Future<void> unsave(String eventId) => _put([
    for (final i in _items)
      if (i.eventId != eventId) i,
  ]);

  /// A reminder of a saved message at [at], or with null none.
  Future<void> setReminder(String roomId, String eventId, DateTime? at) {
    if (at == null) {
      final existing = itemFor(eventId);
      if (existing == null) return Future.value();
      return _put([for (final i in _items) i.eventId == eventId ? i.withReminder(null) : i]);
    }
    return save(roomId, eventId, remindAt: at);
  }

  /// Gives the reminders that are due, then waits for the next.
  void _remindLater() {
    _next?.cancel();
    final now = clock();
    final due = [
      for (final i in _items)
        if (i.remindAt case final at? when !at.isAfter(now)) i,
    ];
    if (due.isNotEmpty) {
      for (final i in due) {
        onRemind?.call(i);
      }
      // Given: they stay saved, without the reminder, on every device.
      unawaited(
        _put([for (final i in _items) due.contains(i) ? i.withReminder(null) : i])
            .catchError((Object e) => debugPrint('couldn\'t clear a reminder given: $e')),
      );
      return;
    }
    final next = [for (final i in _items) ?i.remindAt]
        .fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
    if (next != null) _next = Timer(next.difference(now), _remindLater);
  }

  @override
  void dispose() {
    _disposed = true;
    _next?.cancel();
    _sub.cancel();
    super.dispose();
  }
}

/// Puts [SavedMessages] where message menus can find it.
class SavedScope extends InheritedNotifier<SavedMessages> {
  const SavedScope({super.key, required SavedMessages saved, required super.child}) : super(notifier: saved);

  /// Rebuilding the caller as the list changes; null outside one.
  static SavedMessages? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SavedScope>()?.notifier;

  /// Without rebuilding the caller.
  static SavedMessages? read(BuildContext context) => context.getInheritedWidgetOfExactType<SavedScope>()?.notifier;
}
