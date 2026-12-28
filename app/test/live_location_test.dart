import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/clock.dart';
import 'package:miscord/src/live_location.dart';
import 'package:miscord/src/rust/api/client.dart';

class _Source implements PositionSource {
  Position here = (latitude: 51.5, longitude: -0.12, accuracy: 10);
  void Function(Position)? on;
  VoidCallback? stop;
  final log = <String>[];

  @override
  Future<Position> current() async => here;

  @override
  Future<void> watch(String text, void Function(Position) on) async {
    log.add('watch $text');
    this.on = on;
  }

  @override
  Future<void> unwatch() async {
    log.add('unwatch');
    on = null;
  }

  @override
  set onStop(VoidCallback? stop) => this.stop = stop;
}

class _Client implements MiscordClient {
  final log = <String>[];
  bool live = true;

  @override
  Future<void> startLiveLocation({required String roomId, required BigInt forMs, String? description}) async =>
      log.add('start $roomId ${forMs ~/ BigInt.from(60000)}m');

  @override
  Future<bool> sendLivePosition({
    required String roomId,
    required double latitude,
    required double longitude,
    double? accuracy,
  }) async {
    log.add('at $roomId ${latitude.toStringAsFixed(4)}');
    return live;
  }

  @override
  Future<void> stopLiveLocation({required String roomId}) async => log.add('stop $roomId');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('distances are near enough', () {
    const a = (latitude: 51.5, longitude: -0.12, accuracy: null);
    const b = (latitude: 51.5009, longitude: -0.12, accuracy: null);
    expect(metresBetween(a, b), closeTo(100, 1));
    expect(metresBetween(a, a), 0);
  });

  test('a live share sends where we are, not too often, and stops however it ends', () async {
    var now = DateTime(2026, 12, 28, 12);
    final previous = clock;
    clock = () => now;
    addTearDown(() => clock = previous);
    final source = _Source();
    final client = _Client();
    final shares = LiveLocations(source);

    await shares.start(client, '!r', const Duration(minutes: 15), text: 'Sharing in #meetup');
    expect(source.log, ['watch Sharing in #meetup']);
    expect(client.log, ['start !r 15m', 'at !r 51.5000']);
    expect(shares.sharing.keys, ['!r']);

    // Barely moved, a moment later: not sent.
    now = now.add(const Duration(seconds: 3));
    source.on!((latitude: 51.50001, longitude: -0.12, accuracy: 10));
    await pumpEventQueue();
    expect(client.log, hasLength(2));
    // Moved a street over: sent at once.
    source.on!((latitude: 51.5005, longitude: -0.12, accuracy: 10));
    await pumpEventQueue();
    expect(client.log.last, 'at !r 51.5005');
    // Standing still, but a while since: sent.
    now = now.add(const Duration(seconds: 20));
    source.on!((latitude: 51.5005, longitude: -0.12, accuracy: 10));
    await pumpEventQueue();
    expect(client.log, hasLength(4));

    // Stopped on another device: the next update finds it, and it ends here.
    client.live = false;
    now = now.add(const Duration(seconds: 20));
    source.on!((latitude: 51.5006, longitude: -0.12, accuracy: 10));
    await pumpEventQueue();
    expect(shares.sharing, isEmpty);
    expect(source.log.last, 'unwatch');
    expect(client.log.last, 'stop !r');

    // From the notification's Stop.
    client.live = true;
    await shares.start(client, '!s', const Duration(hours: 1), text: 'x');
    source.stop!();
    await pumpEventQueue();
    expect(shares.sharing, isEmpty);
    expect(client.log.last, 'stop !s');
  });

  test('without a location service, nothing starts', () async {
    final shares = LiveLocations(null);
    await expectLater(
      shares.start(_Client(), '!r', const Duration(minutes: 15), text: ''),
      throwsA(isA<PositionUnavailable>()),
    );
  });
}
