import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/rust/api/calls.dart';
import 'package:miscord/src/rust/api/screen.dart';
import 'package:miscord/src/voice.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Backend extends Fake implements VoiceBackend {
  @override
  void setGoLive(GoLive goLive) {}

  final calls = StreamController<List<RoomCall>>.broadcast();
  final joined = <String>[];
  StreamController<CallState>? state;
  int left = 0;
  bool elsewhere = false;
  final sent = <String>[];
  final screen = StreamController<ScreenEvent>.broadcast();

  @override
  Future<void> startCamera(String? id) async {}

  @override
  void stopCamera() {}

  @override
  Future<void> setCamera(bool on) async => sent.add('camera $on');

  @override
  Stream<ScreenEvent> captureScreen({ShareSource? source}) => screen.stream;

  @override
  void stopCapturingScreen() => sent.add('screen stopped');

  @override
  Future<void> setScreen(bool on) async => sent.add('screen $on');

  @override
  Stream<List<RoomCall>> watchCalls() => calls.stream;

  @override
  Stream<List<RoomCall>> watchSpeakers() => const Stream.empty();

  @override
  Stream<List<IncomingCall>> watchRings() => const Stream.empty();

  @override
  void setRinging(bool ringing) {}

  @override
  Future<void> listenTo(List<String> roomIds) async {}

  @override
  Stream<CallState> join(
    String roomId,
    VoiceSettings settings, {
    required bool muted,
    required bool deafened,
    required List<PersonVolume> people,
    bool video = false,
    bool alongside = false,
  }) {
    joined.add(roomId);
    return (state = StreamController<CallState>()).stream;
  }

  @override
  Future<void> leave() async => left++;

  @override
  Future<bool> inCallElsewhere(String roomId) async => elsewhere;
}

CallState _phase(CallPhase phase) => CallState(
  roomId: '!voice',
  phase: phase,
  encrypted: true,
  audio: true,
  muted: false,
  deafened: false,
  speaking: false,
  speakingOnly: false,
  participants: const [],
  videos: const [],
  camera: false,
  screen: false,
  hands: const [],
  reactions: const [],
  handRaised: false,
);

Map<String, Object> _remembered(Duration ago) => {
  'voice.call.@me:x': jsonEncode({
    'room': '!voice',
    'place': 'General',
    'at': DateTime.now().subtract(ago).millisecondsSinceEpoch,
  }),
};

Future<String?> _saved() async => (await SharedPreferences.getInstance()).getString('voice.call.@me:x');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('starting again soon after being in a call joins it again once someone is in it', () async {
    SharedPreferences.setMockInitialValues(_remembered(const Duration(minutes: 1)));
    final backend = _Backend();
    final voice = Voice(backend, ownId: '@me:x');
    await pumpEventQueue();
    expect(backend.joined, isEmpty, reason: "sync hasn't said who's in it yet");

    // Our own membership, left over from before, isn't someone to talk to.
    backend.calls.add(const [
      RoomCall(roomId: '!voice', userIds: ['@me:x']),
    ]);
    await pumpEventQueue();
    expect(backend.joined, isEmpty);

    backend.calls.add(const [
      RoomCall(roomId: '!voice', userIds: ['@me:x', '@ann:x']),
    ]);
    await pumpEventQueue();
    expect(backend.joined, ['!voice']);
    expect(voice.roomId, '!voice');

    // Only once.
    backend.calls.add(const [
      RoomCall(roomId: '!voice', userIds: ['@ann:x']),
    ]);
    await pumpEventQueue();
    expect(backend.joined, ['!voice']);
    voice.dispose();
  });

  test('a call we are in on another device now is left to it, and forgotten', () async {
    SharedPreferences.setMockInitialValues(_remembered(const Duration(minutes: 1)));
    final backend = _Backend()..elsewhere = true;
    final voice = Voice(backend, ownId: '@me:x');
    await pumpEventQueue();
    backend.calls.add(const [
      RoomCall(roomId: '!voice', userIds: ['@me:x', '@ann:x']),
    ]);
    await pumpEventQueue();
    expect(backend.joined, isEmpty);
    expect(voice.roomId, isNull);
    expect(await _saved(), isNull);
    voice.dispose();
  });

  test('a call from long ago is forgotten, not joined', () async {
    SharedPreferences.setMockInitialValues(_remembered(const Duration(minutes: 30)));
    final backend = _Backend();
    final voice = Voice(backend, ownId: '@me:x');
    await pumpEventQueue();
    backend.calls.add(const [
      RoomCall(roomId: '!voice', userIds: ['@ann:x']),
    ]);
    await pumpEventQueue();
    expect(backend.joined, isEmpty);
    expect(await _saved(), isNull);
    voice.dispose();
  });

  test('hanging up forgets the call; quitting remembers it', () async {
    final backend = _Backend();
    final voice = Voice(backend, ownId: '@me:x');
    await pumpEventQueue();

    voice.join('!voice', place: 'General');
    await pumpEventQueue();
    expect(jsonDecode((await _saved())!), containsPair('room', '!voice'));

    await voice.leave(remember: true);
    await pumpEventQueue();
    expect(await _saved(), isNotNull);

    voice.join('!voice');
    await pumpEventQueue();
    await voice.leave();
    await pumpEventQueue();
    expect(await _saved(), isNull);
    voice.dispose();
  });

  test('the camera and screen we shared go back into the call once we are back in', () async {
    final backend = _Backend();
    final voice = Voice(backend, ownId: '@me:x');
    await pumpEventQueue();
    voice.join('!voice');
    await pumpEventQueue();
    backend.state!.add(_phase(CallPhase.connected));
    await pumpEventQueue();
    await voice.setCamera(true);
    await voice.setScreen(true);
    backend.screen.add(const ScreenEvent.started());
    await pumpEventQueue();
    expect(backend.sent, ['camera true', 'screen true']);

    backend.state!.add(_phase(CallPhase.reconnecting));
    await pumpEventQueue();
    expect((voice.cameraOn, voice.screenOn), (true, true), reason: 'still captured while getting back in');
    expect(backend.sent, isNot(contains('screen stopped')), reason: 'not picked again');

    backend.state!.add(_phase(CallPhase.connected));
    await pumpEventQueue();
    expect(backend.sent, ['camera true', 'screen true', 'camera true', 'screen true']);
    voice.dispose();
  });

  test('a call whose connection came back goes on; one that never did says so and is forgotten', () async {
    final backend = _Backend();
    final voice = Voice(backend, ownId: '@me:x');
    await pumpEventQueue();
    voice.join('!voice');
    await pumpEventQueue();

    backend.state!.add(_phase(CallPhase.connected));
    backend.state!.add(_phase(CallPhase.reconnecting));
    await pumpEventQueue();
    expect(voice.state!.phase, CallPhase.reconnecting);
    expect(voice.roomId, '!voice', reason: 'still in the call while getting back in');

    backend.state!.add(_phase(CallPhase.connected));
    await pumpEventQueue();
    expect(voice.state!.phase, CallPhase.connected);
    expect(await _saved(), isNotNull);

    backend.state!.add(_phase(CallPhase.reconnecting));
    backend.state!.add(
      CallState(
        roomId: '!voice',
        phase: CallPhase.ended,
        encrypted: false,
        audio: false,
        muted: false,
        deafened: false,
        speaking: false,
        speakingOnly: false,
        participants: const [],
        videos: const [],
        camera: false,
        screen: false,
        hands: const [],
        reactions: const [],
        handRaised: false,
      ),
    );
    await pumpEventQueue();
    expect(voice.state!.phase, CallPhase.ended);
    expect(voice.state!.message, 'Lost the connection to the call');
    expect(voice.roomId, isNull);
    expect(await _saved(), isNull);
    voice.dispose();
  });
}
