import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/notify_cadence.dart';
import 'package:miscord/src/rust/api/types.dart';

void main() {
  late DateTime now;
  late CadenceGate gate;

  setUp(() {
    now = DateTime(2026, 12, 13, 20);
    gate = CadenceGate(clock: () => now);
  });

  test('every message alerts each time', () {
    final alerts = <bool>[];
    for (var i = 0; i < 5; i++) {
      alerts.add(gate.alerts('room', NotifyCadence.everyMessage, showing: i > 0, mention: false));
      now = now.add(const Duration(seconds: 1));
    }
    expect(alerts, everyElement(isTrue));
  });

  test('once until I look alerts first, then quietly until it\'s read', () {
    expect(gate.alerts('room', NotifyCadence.onceUntilLook, showing: false, mention: false), isTrue);
    expect(gate.alerts('room', NotifyCadence.onceUntilLook, showing: true, mention: false), isFalse);
    expect(gate.alerts('room', NotifyCadence.onceUntilLook, showing: true, mention: false), isFalse);
    // Read: the next alerts again.
    expect(gate.alerts('room', NotifyCadence.onceUntilLook, showing: false, mention: false), isTrue);
  });

  test('a mention gets through a quieted conversation', () {
    gate.alerts('room', NotifyCadence.onceUntilLook, showing: false, mention: false);
    expect(gate.alerts('room', NotifyCadence.onceUntilLook, showing: true, mention: true), isTrue);
  });

  test('automatically: each while it\'s quiet, then once it\'s busy, now and then', () {
    final alerts = <bool>[];
    for (var i = 0; i < 6; i++) {
      alerts.add(gate.alerts('room', NotifyCadence.automatic, showing: i > 0, mention: false));
      now = now.add(const Duration(seconds: 10));
    }
    expect(alerts, [true, true, true, false, false, false]);
    // Dismissed, but it alerted moments ago: still quiet.
    expect(gate.alerts('room', NotifyCadence.automatic, showing: false, mention: false), isFalse);
    // A couple of minutes on, dismissed: it alerts again.
    now = now.add(CadenceGate.quietGap);
    gate.alerts('room', NotifyCadence.automatic, showing: true, mention: false);
    expect(gate.alerts('room', NotifyCadence.automatic, showing: false, mention: false), isTrue);
  });

  test('a busy conversation calms down', () {
    for (var i = 0; i < 6; i++) {
      gate.alerts('room', NotifyCadence.automatic, showing: i > 0, mention: false);
    }
    now = now.add(CadenceGate.busyWindow + const Duration(seconds: 1));
    expect(gate.alerts('room', NotifyCadence.automatic, showing: true, mention: false), isTrue);
  });

  test('conversations are counted apart', () {
    for (var i = 0; i < 6; i++) {
      gate.alerts('busy', NotifyCadence.automatic, showing: i > 0, mention: false);
    }
    expect(gate.alerts('quiet', NotifyCadence.automatic, showing: false, mention: false), isTrue);
  });
}
