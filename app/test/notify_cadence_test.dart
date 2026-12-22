import 'package:fake_async/fake_async.dart';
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
      now = now.add(CadenceGate.alertGap);
    }
    expect(alerts, everyElement(isTrue));
  });

  test('once until I look alerts first, then quietly until it\'s read', () {
    expect(gate.alerts('room', NotifyCadence.onceUntilLook, showing: false, mention: false), isTrue);
    expect(gate.alerts('room', NotifyCadence.onceUntilLook, showing: true, mention: false), isFalse);
    expect(gate.alerts('room', NotifyCadence.onceUntilLook, showing: true, mention: false), isFalse);
    // Read: the next alerts again.
    now = now.add(CadenceGate.alertGap);
    expect(gate.alerts('room', NotifyCadence.onceUntilLook, showing: false, mention: false), isTrue);
  });

  test('a mention gets through a quieted conversation', () {
    gate.alerts('room', NotifyCadence.onceUntilLook, showing: false, mention: false);
    now = now.add(CadenceGate.alertGap);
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
    now = now.add(CadenceGate.alertGap);
    expect(gate.alerts('quiet', NotifyCadence.automatic, showing: false, mention: false), isTrue);
  });

  test('one ping for a rush across conversations, mentions too', () {
    expect(gate.alerts('a', NotifyCadence.everyMessage, showing: false, mention: false), isTrue);
    now = now.add(const Duration(seconds: 1));
    expect(gate.alerts('b', NotifyCadence.everyMessage, showing: false, mention: false), isFalse);
    expect(gate.alerts('c', NotifyCadence.automatic, showing: false, mention: true), isFalse);
    // Two hundred mentions a minute: one ping each gap, not two hundred.
    var pings = 0;
    for (var i = 0; i < 200; i++) {
      if (gate.alerts('raid', NotifyCadence.automatic, showing: i > 0, mention: true)) pings++;
      now = now.add(const Duration(milliseconds: 300));
    }
    expect(pings, 20);
  });

  test('a conversation the gap kept quiet pings with its next message', () {
    gate.alerts('a', NotifyCadence.everyMessage, showing: false, mention: false);
    // Held back: once until I look, and it's now showing.
    expect(gate.alerts('b', NotifyCadence.onceUntilLook, showing: false, mention: false), isFalse);
    now = now.add(CadenceGate.alertGap);
    expect(gate.alerts('b', NotifyCadence.onceUntilLook, showing: true, mention: false), isTrue);
    // Given: quiet again until it's read.
    now = now.add(CadenceGate.alertGap);
    expect(gate.alerts('b', NotifyCadence.onceUntilLook, showing: true, mention: false), isFalse);
  });

  group('quiet updates', () {
    late UpdatePacer pacer;
    late List<String> posted;
    Future<void> Function() say(String what) =>
        () async => posted.add(what);

    setUp(() {
      pacer = UpdatePacer(clock: () => now);
      posted = [];
    });

    test('a rush posts the first, then the last once the gap is up', () {
      fakeAsync((async) {
        for (var i = 0; i < 50; i++) {
          pacer.post('room', say('$i'), quiet: i > 0);
          now = now.add(const Duration(milliseconds: 10));
          async.elapse(const Duration(milliseconds: 10));
        }
        expect(posted, ['0']);
        now = now.add(pacer.gap);
        async.elapse(pacer.gap);
        expect(posted, ['0', '49']);
      });
    });

    test('an alert goes at once, taking what was held with it', () {
      fakeAsync((async) {
        pacer.post('room', say('first'), quiet: false);
        pacer.post('room', say('held'), quiet: true);
        pacer.post('room', say('alert'), quiet: false);
        async.elapse(pacer.gap * 2);
        expect(posted, ['first', 'alert']);
      });
    });

    test('a conversation taken down drops what was held for it', () {
      fakeAsync((async) {
        pacer.post('room', say('first'), quiet: true);
        pacer.post('room', say('held'), quiet: true);
        pacer.drop('room');
        async.elapse(pacer.gap * 2);
        expect(posted, ['first']);
      });
    });

    test('conversations wait apart, and a background check sends what\'s held', () async {
      await pacer.post('a', say('a1'), quiet: true);
      await pacer.post('b', say('b1'), quiet: true);
      await pacer.post('a', say('a2'), quiet: true);
      expect(posted, ['a1', 'b1']);
      await pacer.flush();
      expect(posted, ['a1', 'b1', 'a2']);
    });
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
