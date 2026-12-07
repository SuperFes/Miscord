import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/clock.dart';
import 'package:miscord/src/saved.dart';

/// Account data as the homeserver keeps it: what's written comes back.
class _AccountData {
  final changes = StreamController<String>.broadcast(sync: true);
  final writes = <Map<String, Object?>>[];

  Future<void> write(String json) async {
    writes.add(jsonDecode(json) as Map<String, Object?>);
    changes.add(json);
  }

  List<Map<String, Object?>> get last => [for (final i in writes.last['saved']! as List) i as Map<String, Object?>];
}

void main() {
  late DateTime now;
  final previous = clock;
  setUp(() {
    now = DateTime(2026, 12, 6, 12);
    clock = () => now;
  });
  tearDown(() => clock = previous);

  test('saved and taken out again, newest first, kept in account data', () async {
    final data = _AccountData();
    final saved = SavedMessages(changes: data.changes.stream, write: data.write);
    addTearDown(saved.dispose);

    await saved.save('!a', r'$1');
    now = now.add(const Duration(minutes: 1));
    await saved.save('!b', r'$2');
    expect([for (final i in saved.items) i.eventId], [r'$2', r'$1']);
    expect(saved.isSaved(r'$1'), isTrue);
    expect(data.last.first, {'room_id': '!b', 'event_id': r'$2', 'saved_at': now.millisecondsSinceEpoch});

    await saved.unsave(r'$2');
    expect([for (final i in saved.items) i.eventId], [r'$1']);
    expect(data.last.length, 1);
  });

  test('another device\'s list replaces ours', () {
    final data = _AccountData();
    final saved = SavedMessages(changes: data.changes.stream, write: data.write);
    addTearDown(saved.dispose);
    data.changes.add(
      jsonEncode({
        'saved': [
          {'room_id': '!a', 'event_id': r'$1', 'saved_at': 1},
          {'room_id': '!a', 'event_id': r'$2', 'saved_at': 2},
          {'nonsense': true},
        ],
      }),
    );
    expect([for (final i in saved.items) i.eventId], [r'$2', r'$1']);
  });

  test('a reminder is given when it\'s due, once, and the message stays saved', () {
    fakeAsync((async) {
      now = DateTime(2026, 12, 6, 12);
      clock = () => now;
      final data = _AccountData();
      final reminded = <String>[];
      final saved = SavedMessages(
        changes: data.changes.stream,
        write: data.write,
        onRemind: (i) => reminded.add(i.eventId),
      );
      saved.setReminder('!a', r'$1', now.add(const Duration(hours: 1)));
      async.flushMicrotasks();
      expect(saved.itemFor(r'$1')?.remindAt, now.add(const Duration(hours: 1)));
      expect(data.last.single['remind_at'], now.add(const Duration(hours: 1)).millisecondsSinceEpoch);

      now = now.add(const Duration(minutes: 59));
      async.elapse(const Duration(minutes: 59));
      expect(reminded, isEmpty);
      now = now.add(const Duration(minutes: 1));
      async.elapse(const Duration(minutes: 1));
      expect(reminded, [r'$1']);
      expect(saved.isSaved(r'$1'), isTrue);
      expect(saved.itemFor(r'$1')?.remindAt, isNull);
      expect(data.last.single.containsKey('remind_at'), isFalse, reason: 'cleared for every device');

      now = now.add(const Duration(hours: 5));
      async.elapse(const Duration(hours: 5));
      expect(reminded, [r'$1'], reason: 'only once');
      saved.dispose();
    });
  });

  test('a reminder that came due while Miscord was closed is given on starting', () {
    final data = _AccountData();
    final reminded = <String>[];
    final saved = SavedMessages(
      changes: data.changes.stream,
      write: data.write,
      onRemind: (i) => reminded.add(i.eventId),
    );
    addTearDown(saved.dispose);
    data.changes.add(
      jsonEncode({
        'saved': [
          {
            'room_id': '!a',
            'event_id': r'$late',
            'saved_at': 1,
            'remind_at': now.subtract(const Duration(days: 1)).millisecondsSinceEpoch,
          },
          {
            'room_id': '!a',
            'event_id': r'$later',
            'saved_at': 2,
            'remind_at': now.add(const Duration(days: 1)).millisecondsSinceEpoch,
          },
        ],
      }),
    );
    expect(reminded, [r'$late']);
    expect(saved.itemFor(r'$later')?.remindAt, isNotNull);
  });

  test('taking the reminder off keeps the message saved', () async {
    final data = _AccountData();
    final saved = SavedMessages(changes: data.changes.stream, write: data.write);
    addTearDown(saved.dispose);
    await saved.setReminder('!a', r'$1', now.add(const Duration(hours: 3)));
    await saved.setReminder('!a', r'$1', null);
    expect(saved.isSaved(r'$1'), isTrue);
    expect(saved.itemFor(r'$1')?.remindAt, isNull);
  });

  test('a failed write puts the list back', () async {
    final saved = SavedMessages(changes: const Stream.empty(), write: (_) async => throw Exception('offline'));
    addTearDown(saved.dispose);
    await expectLater(saved.save('!a', r'$1'), throwsException);
    expect(saved.items, isEmpty);
  });
}
