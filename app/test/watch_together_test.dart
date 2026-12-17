import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/rust/api/call_watch.dart';
import 'package:miscord/src/watch_together.dart';

class _Backend implements WatchBackend {
  _Backend(this.me);

  final String me;
  final heard = StreamController<WatchHeard>();
  final sent = <(int, WatchState?, String?)>[];
  int asked = 0;

  @override
  String? identity() => me;

  @override
  Future<void> send(int seq, WatchState? state, {String? to}) async => sent.add((seq, state, to));

  @override
  Future<void> ask() async => asked++;

  @override
  Stream<WatchHeard> watch() => heard.stream;

  @override
  Future<WatchLink> resolve(String link) async => WatchLink(url: '$link#resolved', title: 'Film');
}

class _Player implements WatchPlayer {
  final log = <String>[];
  WatchState? opened;
  Duration at = Duration.zero;
  @override
  bool playing = false;
  @override
  bool buffering = false;
  @override
  Duration duration = const Duration(minutes: 90);

  @override
  Future<void> open(WatchState state) async {
    opened = state;
    log.add('open ${state.url ?? state.roomSource}');
  }

  @override
  Future<void> play() async {
    playing = true;
    log.add('play');
  }

  @override
  Future<void> pause() async {
    playing = false;
    log.add('pause');
  }

  @override
  Future<void> seek(Duration to) async {
    at = to;
    log.add('seek ${to.inSeconds}');
  }

  @override
  Duration get position => at;

  @override
  Future<void> dispose() async => log.add('dispose');
}

WatchState _state(String url, {bool playing = true, int seconds = 0}) =>
    WatchState(url: url, title: url, playing: playing, positionMs: BigInt.from(seconds * 1000));

void main() {
  late _Backend backend;
  late List<_Player> players;
  late Duration now;
  late WatchTogether watch;

  setUp(() {
    backend = _Backend('@me:x:A');
    players = [];
    now = Duration.zero;
    watch = WatchTogether(
      backend,
      player: () {
        final p = _Player();
        players.add(p);
        return p;
      },
      clock: () => now,
    );
  });
  tearDown(() => watch.dispose());

  test('coming into the call, it asks what\'s on, and plays it from where everyone is', () async {
    expect(backend.asked, 1);
    backend.heard.add(
      WatchHeard.state(from: '@kai:x:B', seq: BigInt.from(4), state: _state('https://f/a.mp4', seconds: 600)),
    );
    await pumpEventQueue();
    final player = players.single;
    expect(player.log, ['open https://f/a.mp4', 'seek 600', 'play']);

    // Ten seconds on, it's where everyone's got to.
    now += const Duration(seconds: 10);
    expect(watch.position, const Duration(seconds: 610));
  });

  test('anyone\'s pause, play and skip is everyone\'s, as the next change', () async {
    await watch.startLink('https://f/a.mp4');
    await pumpEventQueue();
    expect(backend.sent.single.$1, 1);
    expect(backend.sent.single.$2!.url, 'https://f/a.mp4#resolved');
    expect(backend.sent.single.$2!.title, 'Film');
    expect(players.single.log, ['open https://f/a.mp4#resolved', 'play']);

    now += const Duration(seconds: 30);
    watch.pause();
    await pumpEventQueue();
    expect(backend.sent.last.$1, 2);
    expect(backend.sent.last.$2!.playing, isFalse);
    expect(backend.sent.last.$2!.positionMs.toInt(), 30000);
    expect(players.single.log.skip(2), ['pause', 'seek 30'], reason: 'paused where everyone is');

    watch.seek(const Duration(minutes: 5));
    await pumpEventQueue();
    expect(backend.sent.last.$1, 3);
    expect(players.single.log.last, 'seek 300');

    // Someone else's later change wins; an older one doesn't.
    backend.heard.add(WatchHeard.state(from: '@kai:x:B', seq: BigInt.from(2), state: _state('https://f/old.mp4')));
    await pumpEventQueue();
    expect(watch.state!.url, 'https://f/a.mp4#resolved');
    backend.heard.add(WatchHeard.state(from: '@kai:x:B', seq: BigInt.from(4), state: _state('https://f/b.mp4')));
    await pumpEventQueue();
    expect(watch.state!.url, 'https://f/b.mp4');
    expect(players.first.log.last, 'dispose');
    expect(players.last.log.first, 'open https://f/b.mp4');

    // Stopped by them: gone here too.
    backend.heard.add(WatchHeard.state(from: '@kai:x:B', seq: BigInt.from(5)));
    await pumpEventQueue();
    expect(watch.state, isNull);
    expect(watch.player, isNull);
    expect(players.last.log.last, 'dispose');
  });

  test('whoever changed it last says where it\'s got to, and those behind catch up', () async {
    watch.startRoomVideo('{"url":"mxc://x/v"}', 'v.mp4');
    await pumpEventQueue();
    expect(players.single.log.first, 'open {"url":"mxc://x/v"}');
    final sent = backend.sent.length;
    now += const Duration(seconds: 6);
    players.single.at = const Duration(seconds: 6);
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    expect(backend.sent.length, sent + 1, reason: 'where it\'s got to, every five seconds');
    expect(backend.sent.last.$1, 1, reason: 'the same change, told again');

    // Someone just come is told, and only them.
    backend.heard.add(const WatchHeard.joined(identity: '@lou:x:C'));
    await pumpEventQueue();
    expect(backend.sent.last.$3, '@lou:x:C');
    expect(backend.sent.last.$2!.roomSource, '{"url":"mxc://x/v"}');

    // Our player fell behind (buffering): it's moved back into step.
    players.single.at = const Duration(seconds: 1);
    now += const Duration(seconds: 1);
    await Future<void>.delayed(const Duration(milliseconds: 1100));
    expect(players.single.log, contains('seek 7'));
  });
}
