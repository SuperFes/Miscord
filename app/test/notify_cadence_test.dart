import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/notify_cadence.dart';
import 'package:miscord/src/quiet_hours.dart';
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

  test('a later run carries on from what an earlier one remembered', () {
    for (var i = 0; i < 4; i++) {
      gate.alerts('room', NotifyCadence.automatic, showing: i > 0, mention: false);
      now = now.add(const Duration(seconds: 10));
    }
    final saved = gate.remember('room');
    // A background check, started afresh, sees it's busy and alerted lately.
    final later = CadenceGate(clock: () => now)..recall('room', saved);
    expect(later.knows('room'), isTrue);
    expect(later.alerts('room', NotifyCadence.automatic, showing: false, mention: false), isFalse);
    // Without what was remembered, it would have alerted.
    expect(
      CadenceGate(clock: () => now).alerts('room', NotifyCadence.automatic, showing: false, mention: false),
      isTrue,
    );
    // Nonsense is ignored.
    expect((CadenceGate()..recall('room', 'garbage')).knows('room'), isFalse);
  });

  test('while we\'re talking there, nothing pops up, a reply to us included', () {
    expect(gate.alerts('room', NotifyCadence.everyMessage, showing: false, mention: true, talking: true), isFalse);
    expect(gate.alerts('room', NotifyCadence.everyMessage, showing: false, mention: false), isTrue);
  });

  test('quiet on the phone while active at the computer, only if chosen', () {
    expect(QuietWhileActive.quiets(5, 0), isTrue);
    expect(QuietWhileActive.quiets(5, 4 * 60 * 1000), isTrue);
    expect(QuietWhileActive.quiets(5, 6 * 60 * 1000), isFalse);
    expect(QuietWhileActive.quiets(0, 0), isFalse);
    expect(QuietWhileActive.quiets(5, null), isFalse);
  });
}
