import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' hide Brightness;
import 'package:flutter_rust_bridge/flutter_rust_bridge.dart' show AnyhowException;
import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/call_platform.dart';
import 'package:miscord/src/global_shortcut.dart';
import 'package:miscord/src/proxy.dart';
import 'package:miscord/src/rust/api/calls.dart';
import 'package:miscord/src/rust/api/camera.dart';
import 'package:miscord/src/rust/api/screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/soundboard.dart';
import 'package:miscord/src/l10n.dart';
import 'package:miscord/src/voice.dart';
import 'package:file_selector/file_selector.dart' show XFile;
import 'package:miscord/src/widgets/call_settings.dart' show AddSoundDialog;
import 'package:miscord/src/widgets/voice_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeBackend implements VoiceBackend {
  final goLives = <GoLive>[];

  @override
  void setGoLive(GoLive goLive) => goLives.add(goLive);

  final calls = StreamController<List<RoomCall>>();
  final states = <String, StreamController<CallState>>{};
  final log = <String>[];

  @override
  Stream<List<RoomCall>> watchCalls() => calls.stream;

  final ownSounds = StreamController<OwnSounds>();
  final wavs = <String, Uint8List>{};

  @override
  Stream<OwnSounds> watchOwnSounds() => ownSounds.stream;

  @override
  Future<void> addOwnSound(String name, String emoji, Uint8List data, String filename) async =>
      log.add('add sound $name $emoji $filename ${data.length}');

  @override
  Future<void> removeOwnSound(String id) async => log.add('remove sound $id');

  @override
  Future<void> setEntranceSound(String? entrance) async => log.add('entrance $entrance');

  @override
  Future<Uint8List> ownSoundWav(String url) async => wavs[url]!;

  final statuses = StreamController<List<VoiceStatus>>();
  final setStatuses = <(String, String?)>[];

  @override
  Stream<List<VoiceStatus>> watchVoiceStatuses() => statuses.stream;

  final hands = <bool>[];
  final sentReactions = <(String, String)>[];

  @override
  Future<void> setHand(bool raised) async => hands.add(raised);

  final stageChanges = <(String, bool)>[];
  @override
  Future<void> setSpeaker(String userId, bool speaking) async => stageChanges.add((userId, speaking));

  final clipped = <String>[];
  final posted = <(String, int, String)>[];

  @override
  Future<Uint8List> clipStream(String participant) async {
    clipped.add(participant);
    return Uint8List(3);
  }

  @override
  Future<void> postClip(String roomId, Uint8List clip, String name) async => posted.add((roomId, clip.length, name));

  @override
  Future<bool> react(String emoji, String name) async {
    sentReactions.add((emoji, name));
    return true;
  }

  @override
  Future<void> setVoiceStatus(String roomId, String? status) async => setStatuses.add((roomId, status));

  final clips = <(int, int)>[];

  @override
  bool playClip(Int16List samples, int rate, {bool entrance = false}) {
    clips.add((samples.length, rate));
    log.add(entrance ? 'entrance clip' : 'clip');
    return true;
  }

  @override
  void stopClips() => log.add('stop clips');

  final sounds = <int>[];

  @override
  void playSound(Int16List samples, int rate) => sounds.add(samples.length);

  final speakers = StreamController<List<RoomCall>>();

  @override
  Stream<VideoSize> showVideo(BigInt view, String trackSid) => const Stream.empty();

  @override
  void hideVideo(BigInt view) {}

  @override
  void videoShownAt(BigInt view, int height) {}

  /// Why the camera can't be started, when it can't.
  String? cameraFails;

  @override
  Future<List<CameraDevice>> cameras() async => const [CameraDevice(id: '/dev/video0', name: 'Webcam')];

  @override
  Future<void> startCamera(String? id) async {
    log.add('film $id');
    if (cameraFails case final why?) throw AnyhowException(why);
  }

  @override
  void stopCamera() => log.add('stop filming');

  @override
  Stream<VideoSize> showCamera(BigInt view) => const Stream.empty();

  @override
  Future<void> setCamera(bool on) async => log.add('send camera $on');

  /// The screen being captured's news, while it is.
  StreamController<ScreenEvent>? screen;

  @override
  Stream<ScreenEvent> captureScreen({ShareSource? source}) {
    log.add(source == null ? 'capture screen' : 'capture screen ${source.title}');
    return (screen = StreamController<ScreenEvent>()).stream;
  }

  @override
  Future<List<ShareSource>> shareSources() async => [
    ShareSource(window: false, id: BigInt.one, title: ''),
    ShareSource(window: true, id: BigInt.two, title: 'Editor'),
  ];

  @override
  Future<Uint8List?> shareSourcePicture(ShareSource source) async => null;

  @override
  Future<void> setCameraBackground(CameraBackground background) async => log.add('background $background');

  @override
  Future<Uint8List?> backgroundPreview(String name) async => null;

  @override
  void stopCapturingScreen() => log.add('stop capturing');

  @override
  Stream<VideoSize> showScreen(BigInt view) => const Stream.empty();

  @override
  Future<void> setScreen(bool on) async => log.add('share screen $on');

  @override
  Future<List<SoundApp>> soundApps() async => [SoundApp(name: 'Music player')];

  @override
  Future<void> setScreenSound(ScreenSound sound) async {
    log.add('screen sound $sound');
    if (soundFails case final reason?) throw AnyhowException(reason);
  }

  String? soundFails;

  @override
  Stream<List<RoomCall>> watchSpeakers() => speakers.stream;

  @override
  Future<void> listenTo(List<String> roomIds) async => log.add('listen ${(roomIds.toList()..sort()).join(',')}');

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
    log.add(
      'join $roomId muted=$muted deafened=$deafened people=${people.map((p) => p.userId).join(',')}'
      '${video ? ' video' : ''}${alongside ? ' alongside' : ''}',
    );
    return (states[roomId] = StreamController<CallState>()).stream;
  }

  @override
  Future<void> leave() async => log.add('leave');

  @override
  Future<bool> inCallElsewhere(String roomId) async => false;

  @override
  void setMuted(bool muted) => log.add('muted $muted');

  @override
  void setDeafened(bool deafened) => log.add('deafened $deafened');

  @override
  void setPerson(PersonVolume person) => log.add(
    'person ${person.userId} ${person.volume} ${person.muted}${person.screenVolume == 1 ? '' : ' screen ${person.screenVolume}'}',
  );

  @override
  Future<void> setSettings(VoiceSettings settings) async => log.add('settings ${settings.inputVolume}');

  @override
  void setTalking(bool talking) => log.add('talking $talking');

  final rings = StreamController<List<IncomingCall>>();

  @override
  Stream<List<IncomingCall>> watchRings() => rings.stream;

  @override
  Future<void> decline(String roomId) async => log.add('decline $roomId');

  @override
  void setRinging(bool ringing) => log.add('ringing $ringing');
}

class _FakePlatform implements CallPlatform {
  final log = <String>[];
  Completer<bool> asked = Completer();

  @override
  Future<bool> askMicrophone() {
    log.add('ask');
    return asked.future;
  }

  @override
  void started(String place) => log.add('started $place');

  @override
  void ended() => log.add('ended');

  @override
  void ring(bool on) => log.add('ring $on');

  final notices = <CallNotice>[];
  void Function(bool)? pressMute;
  void Function(bool)? pressDeafen;

  @override
  void show(CallNotice notice) => notices.add(notice);

  @override
  void onControls({required void Function(bool muted) muted, required void Function(bool deafened) deafened}) {
    pressMute = muted;
    pressDeafen = deafened;
  }

  @override
  void pictureInPicture(bool allowed) => log.add('picture in picture $allowed');
}

class _FakeShortcut extends ChangeNotifier implements GlobalShortcut {
  final log = <String>[];
  ValueChanged<bool>? onTalk;

  @override
  String? get trigger => onTalk == null ? null : 'Ctrl+`';

  @override
  String? get error => null;

  @override
  bool get configurable => true;

  @override
  Future<void> bind(ValueChanged<bool> onTalk) async {
    log.add('bind');
    this.onTalk = onTalk;
  }

  @override
  Future<void> unbind() async {
    log.add('unbind');
    onTalk = null;
  }

  @override
  Future<void> configure() async => log.add('configure');
}

CallState _connected(
  String roomId, {
  List<CallParticipant> participants = const [],
  bool speaking = false,
  bool speakingOnly = false,
  List<RaisedHand> hands = const [],
  List<CallReaction> reactions = const [],
  List<CallVideo> videos = const [],
}) => CallState(
  roomId: roomId,
  phase: CallPhase.connected,
  encrypted: true,
  audio: true,
  muted: false,
  deafened: false,
  speaking: speaking,
  speakingOnly: speakingOnly,
  participants: participants,
  videos: videos,
  camera: false,
  screen: false,
  hands: hands,
  reactions: reactions,
  handRaised: false,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('who is in each call comes from the core', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    backend.calls.add(const [
      RoomCall(roomId: '!a', userIds: ['@kai:x']),
    ]);
    await pumpEventQueue();
    expect(voice.calls, {
      '!a': ['@kai:x'],
    });
  });

  test('a voice channel\'s status shows while someone\'s in its call, and is set trimmed, blank clearing it', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    backend.statuses.add(const [VoiceStatus(roomId: '!a', status: 'ranked grind')]);
    await pumpEventQueue();
    expect(voice.statusOf('!a'), isNull, reason: 'nobody in its call: the last call\'s');
    backend.calls.add(const [
      RoomCall(roomId: '!a', userIds: ['@kai:x']),
    ]);
    await pumpEventQueue();
    expect(voice.statusOf('!a'), 'ranked grind');
    expect(voice.statusOf('!b'), isNull);

    await voice.setStatus('!a', '  watching Dune ');
    await voice.setStatus('!a', '   ');
    expect(backend.setStatuses, [('!a', 'watching Dune'), ('!a', null)]);
  });

  test('the app knows it\'s in a call, so switching accounts can ask first', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    await pumpEventQueue();
    expect(callInProgress.value, isFalse);
    voice.join('!a');
    expect(callInProgress.value, isTrue);
    await voice.leave();
    await pumpEventQueue();
    expect(callInProgress.value, isFalse);
    voice.join('!a');
    voice.dispose();
    expect(callInProgress.value, isFalse, reason: 'its screen gone, the call went with it');
  });

  test('joining, speaking and leaving', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    await pumpEventQueue();
    voice.join('!a');
    expect(voice.roomId, '!a');
    expect(voice.state!.phase, CallPhase.connecting);
    backend.states['!a']!.add(
      _connected(
        '!a',
        speaking: true,
        participants: const [CallParticipant(userId: '@kai:x', participant: '@kai:x:D', speaking: true, muted: true)],
      ),
    );
    await pumpEventQueue();
    expect(voice.speaking('@kai:x'), isTrue);
    expect(voice.speaking('@me:x'), isTrue);
    expect(voice.micOff('@kai:x'), isTrue);
    expect(voice.speaking('@lena:x'), isFalse);

    // Joining again where we are does nothing; elsewhere moves us.
    voice.join('!a');
    voice.join('!b');
    expect(backend.log.where((l) => l.startsWith('join')), hasLength(2));
    expect(voice.roomId, '!b');

    await voice.leave();
    expect(voice.roomId, isNull);
    expect(voice.state, isNull);
    expect(backend.log.last, 'leave');
  });

  test('joining alongside our other device in the call keeps it in, this one muted and not hearing', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    await pumpEventQueue();
    voice.join('!a', alongside: true);
    await pumpEventQueue();
    expect(backend.log.last, 'join !a muted=true deafened=true people= alongside');
    expect(voice.muted, isTrue);
    expect(voice.deafened, isTrue);
  });

  test('someone only starting to speak tells the speaking listeners, not every listener', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    await pumpEventQueue();
    voice.join('!a');
    const kai = CallParticipant(userId: '@kai:x', participant: '@kai:x:D', speaking: false, muted: false);
    backend.states['!a']!.add(_connected('!a', participants: const [kai]));
    await pumpEventQueue();
    var all = 0, spoke = 0;
    voice.addListener(() => all++);
    voice.speakingChanged.addListener(() => spoke++);
    backend.states['!a']!.add(
      _connected(
        '!a',
        speakingOnly: true,
        participants: const [CallParticipant(userId: '@kai:x', participant: '@kai:x:D', speaking: true, muted: false)],
      ),
    );
    await pumpEventQueue();
    expect(voice.speaking('@kai:x'), isTrue);
    expect((all, spoke), (0, 1));
    // Anything more goes to everyone.
    backend.states['!a']!.add(_connected('!a', participants: const [kai], hands: const []));
    backend.states['!a']!.add(_connected('!a', participants: const []));
    await pumpEventQueue();
    expect(all, greaterThan(0));
    expect(voice.speaking('@kai:x'), isFalse);
    await voice.leave();
    voice.dispose();
  });

  test('behind a proxy, calls wait for a yes: they\'d go around it', () async {
    addTearDown(() => proxyInUse = const ProxySettings());
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    await pumpEventQueue();
    proxyInUse = const ProxySettings(mode: ProxyMode.tor);
    voice.join('!a');
    expect(backend.log.where((l) => l.startsWith('join')), isEmpty);
    expect(voice.roomId, isNull);
    expect(voice.state!.phase, CallPhase.failed);
    expect(voice.state!.message, callsBlockedByProxy);

    proxyInUse = const ProxySettings(mode: ProxyMode.tor, callsDirect: true);
    voice.join('!a');
    expect(backend.log.where((l) => l.startsWith('join')), hasLength(1));
    expect(voice.roomId, '!a');
  });

  test('the screen stays on while the call has video, and goes back to normal after', () async {
    final awake = <bool>[];
    final before = Voice.keepScreenAwake;
    Voice.keepScreenAwake = (on) async => awake.add(on);
    addTearDown(() => Voice.keepScreenAwake = before);
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    await pumpEventQueue();
    voice.join('!a');
    await pumpEventQueue();
    expect(awake, isEmpty, reason: 'a voice call alone lets the screen go off');
    await voice.setCamera(true);
    expect(awake, [true]);
    await voice.leave();
    expect(awake, [true, false]);
    voice.dispose();
  });

  test('soundboard clips play while connected and heard, never muted or deafened', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    await pumpEventQueue();
    expect(await voice.playClip(soundClips.first), isFalse, reason: 'not in a call');
    voice.join('!a');
    backend.states['!a']!.add(_connected('!a'));
    await pumpEventQueue();
    expect(voice.canPlayClips, isTrue);
    expect(await voice.playClip(soundClips.first), isTrue);
    expect(backend.clips.single.$2, 24000);
    expect(backend.clips.single.$1, greaterThan(24000), reason: 'the whole clip, over a second of it');

    voice.setMuted(true);
    expect(await voice.playClip(soundClips.first), isFalse);
    voice.setMuted(false);
    voice.setDeafened(true);
    expect(await voice.playClip(soundClips.first), isFalse);
    expect(backend.clips, hasLength(1));
    voice.stopClips();
    expect(backend.log.last, 'stop clips');
  });

  test('every clip is a WAV Miscord can read, and nothing else is', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final clip in soundClips) {
      final sound = await loadClip(clip);
      expect(sound, isNotNull, reason: clip.id);
      expect(sound!.samples.length, greaterThan(sound.rate ~/ 2), reason: clip.id);
    }
    expect(soundClips.map((c) => c.id).toSet(), hasLength(soundClips.length));
    expect(readWav(ByteData.sublistView(Uint8List.fromList('RIFF....WAVEjunk'.codeUnits))), isNull);
    expect(readWav(ByteData(4)), isNull);
  });

  test('a failed join says why, and can be dismissed', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    voice.join('!a');
    backend.states['!a']!.add(
      const CallState(
        roomId: '!a',
        phase: CallPhase.failed,
        message: 'this homeserver has no LiveKit server for calls',
        encrypted: false,
        audio: false,
        muted: false,
        deafened: false,
        speaking: false,
        speakingOnly: false,
        participants: [],
        videos: [],
        camera: false,
        screen: false,
        hands: [],
        reactions: [],
        handRaised: false,
      ),
    );
    await pumpEventQueue();
    expect(voice.roomId, isNull);
    expect(voice.state!.message, contains('LiveKit'));
    voice.dismiss();
    expect(voice.state, isNull);
  });

  test('unmuting while deafened undeafens, and both are remembered', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    await pumpEventQueue();
    voice.setDeafened(true);
    voice.setMuted(false);
    expect(voice.deafened, isFalse);
    expect(backend.log, ['deafened true', 'deafened false', 'muted false']);
    voice.setMuted(true);
    await pumpEventQueue();

    final again = Voice(_FakeBackend(), ownId: '@me:x');
    await pumpEventQueue();
    expect(again.muted, isTrue);
    expect(again.deafened, isFalse);
  });

  test('someone\'s volume is remembered and goes into the next call', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    await pumpEventQueue();
    voice.setPerson('@kai:x', volume: 1.5);
    voice.setPerson('@kai:x', muted: true);
    expect(backend.log, ['person @kai:x 1.5 false', 'person @kai:x 1.5 true']);
    await pumpEventQueue();

    final next = _FakeBackend();
    final again = Voice(next, ownId: '@me:x');
    await pumpEventQueue();
    expect(again.person('@kai:x').volume, 1.5);
    expect(again.person('@kai:x').muted, isTrue);
    expect(again.person('@lena:x').volume, 1);
    again.setPerson('@lena:x', screenVolume: 0.5);
    expect(next.log.single, 'person @lena:x 1.0 false screen 0.5');
    next.log.clear();
    await pumpEventQueue();
    again.join('!a');
    expect(next.log.single, 'join !a muted=false deafened=false people=@kai:x,@lena:x');
    final third = Voice(_FakeBackend(), ownId: '@me:x');
    await pumpEventQueue();
    expect(third.person('@lena:x').screenVolume, 0.5, reason: 'a stream volume is remembered too');
  });

  test('our entrance sound plays as we\'re in, once, not on getting back in', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    backend.wavs['mxc://x/bonk'] = _wav(4800);
    backend.ownSounds.add(
      const OwnSounds(
        sounds: [OwnSound(id: 'bonk', name: 'Bonk', emoji: '🔨', url: 'mxc://x/bonk', durationMs: 100)],
        entrance: 'bonk',
      ),
    );
    await pumpEventQueue();
    expect(voice.ownClips.single.own, isTrue);
    expect(voice.entrance?.name, 'Bonk');
    voice.join('!a');
    await pumpEventQueue();
    backend.states['!a']!.add(_connected('!a'));
    await Future<void>.delayed(const Duration(milliseconds: 800));
    expect(backend.clips, [(4800, 48000)]);

    backend.states['!a']!.add(_connected('!a').copyWithPhase(CallPhase.reconnecting));
    backend.states['!a']!.add(_connected('!a'));
    await Future<void>.delayed(const Duration(milliseconds: 800));
    expect(backend.clips, hasLength(1), reason: 'only on joining');

    expect(backend.log, contains('entrance clip'));
    expect(backend.log, isNot(contains('clip')));

    // Joining muted, it's still played, as Discord's is: the others hear
    // it while our microphone stays shut.
    voice.leave();
    await pumpEventQueue();
    voice.setMuted(true);
    voice.join('!b');
    await pumpEventQueue();
    backend.states['!b']!.add(_connected('!b'));
    await Future<void>.delayed(const Duration(milliseconds: 800));
    expect(backend.clips, hasLength(2));
    expect(await voice.playClip(voice.ownClips.single), isFalse, reason: 'other clips still wait for the mute');

    // One of Miscord's, by name.
    backend.ownSounds.add(const OwnSounds(sounds: [], entrance: 'air-horn'));
    await pumpEventQueue();
    expect(voice.entrance?.id, 'air-horn');
    await voice.setEntrance(null);
    expect(backend.log.last, 'entrance null');
  });

  test('a hand going up and reactions play their sounds, as Element Call\'s do', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    await pumpEventQueue();
    const kai = RaisedHand(userId: '@kai:x', participant: '@kai:x:A');
    const mine = RaisedHand(userId: '@me:x', participant: '@me:x:A');
    CallReaction react(int id, String name) =>
        CallReaction(id: id, userId: '@kai:x', participant: '@kai:x:A', emoji: '👏', name: name);
    voice.join('!a');
    await pumpEventQueue();
    // Up before we came in: no sound.
    backend.states['!a']!.add(_connected('!a', hands: [kai]));
    await pumpEventQueue();
    backend.states['!a']!.add(_connected('!a', hands: [kai, mine]));
    await pumpEventQueue();
    expect(backend.sounds, isEmpty, reason: 'neither one already up nor our own');

    backend.states['!a']!.add(_connected('!a', hands: [mine]));
    backend.states['!a']!.add(_connected('!a', hands: [mine, kai]));
    await pumpEventQueue();
    final hand = (await loadCallSound(null))!.samples.length;
    expect(backend.sounds, [hand]);

    backend.states['!a']!.add(_connected('!a', reactions: [react(1, 'clapping')]));
    await pumpEventQueue();
    backend.states['!a']!.add(_connected('!a', reactions: [react(1, 'clapping')]));
    backend.states['!a']!.add(_connected('!a', reactions: [react(2, 'dog')]));
    await pumpEventQueue();
    expect(backend.sounds.skip(1), [
      (await loadCallSound('clapping'))!.samples.length,
      (await loadCallSound('dog'))!.samples.length,
    ], reason: 'each once, the applause clip and the pop');
    expect(callSoundAsset('dog'), 'assets/call_sounds/pop.wav');

    await voice.setPrefs(voice.prefs.copyWith(sounds: false));
    backend.states['!a']!.add(_connected('!a', reactions: [react(3, 'party')]));
    await pumpEventQueue();
    expect(backend.sounds, hasLength(3), reason: 'not with the chimes off');
  });

  testWidgets('a sound of our own is made from a file, named after it', (tester) async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: AddSoundDialog(
            voice: voice,
            pick: () async => XFile.fromData(Uint8List(300), name: 'bonk_sound.mp3', path: 'bonk_sound.mp3'),
          ),
        ),
      ),
    );
    ButtonStyleButton save() => tester.widget<ButtonStyleButton>(
      find.ancestor(of: find.text('Save'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)),
    );
    expect(save().onPressed, isNull, reason: 'nothing picked yet');
    await tester.tap(find.text('Pick a sound file'));
    await tester.pumpAndSettle();
    expect(find.text('bonk_sound.mp3'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'bonk sound'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, '🔊'), '🔨');
    await tester.tap(find.text('Save'));
    await tester.runAsync(pumpEventQueue);
    await tester.pump();
    expect(backend.log, contains('add sound bonk sound 🔨 bonk_sound.mp3 300'));
  });

  test('someone\'s soundboard can be turned off for us, and everyone\'s, and that\'s kept', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    await pumpEventQueue();
    voice.setPerson('@kai:x', boardMuted: true);
    await voice.setPrefs(voice.prefs.copyWith(soundboards: false));
    await pumpEventQueue();
    expect(voice.prefs.settings.soundboards, isFalse);

    final again = Voice(_FakeBackend(), ownId: '@me:x');
    await pumpEventQueue();
    expect(again.person('@kai:x').boardMuted, isTrue);
    expect(again.person('@kai:x').volume, 1);
    expect(again.prefs.soundboards, isFalse);
  });

  test('speaking shows in calls on screen we\'re not in, while Miscord is in sight', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    backend.calls.add([
      RoomCall(roomId: '!a', userIds: ['@ann:x']),
      RoomCall(roomId: '!b', userIds: ['@bo:x']),
    ]);
    await pumpEventQueue();
    voice.watchCall('!a');
    voice.watchCall('!b');
    voice.watchCall('!empty');
    voice.watchCall('!b');
    expect(backend.log, ['listen !a', 'listen !a,!b'], reason: 'calls with someone in them');

    backend.speakers.add([
      RoomCall(roomId: '!b', userIds: ['@bo:x']),
    ]);
    await pumpEventQueue();
    expect(voice.speakingIn('!b', '@bo:x'), isTrue);
    expect(voice.speakingIn('!a', '@ann:x'), isFalse);

    // Ours speaks for itself.
    List<String> listens() => [...backend.log.where((l) => l.startsWith('listen'))];
    voice.join('!a');
    expect(listens().last, 'listen !b');

    // Shown twice, gone once: still watched.
    final before = listens().length;
    voice.unwatchCall('!b');
    expect(listens().length, before);
    voice.unwatchCall('!b');
    expect(backend.log.last, 'listen ');
    expect(voice.speakingIn('!b', '@bo:x'), isFalse);
  });

  test('settings are kept and reach a call in progress', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    await pumpEventQueue();
    await voice.setPrefs(voice.prefs.copyWith(inputVolume: 1.2));
    expect(backend.log, isEmpty, reason: 'no call to tell');
    voice.join('!a');
    await voice.setPrefs(voice.prefs.copyWith(inputVolume: 0.8, inputDevice: () => 'usb-mic'));
    expect(backend.log.last, 'settings 0.8');
    await pumpEventQueue();

    final again = Voice(_FakeBackend(), ownId: '@me:x');
    await pumpEventQueue();
    expect(again.prefs.inputVolume, 0.8);
    expect(again.prefs.inputDevice, 'usb-mic');
  });

  test('attenuation is kept and reaches the core, off to begin with', () async {
    expect(const VoicePrefs().settings.attenuation, 0);
    final prefs = const VoicePrefs().copyWith(attenuation: 0.6, attenuateMe: true, attenuateOthers: false);
    final back = VoicePrefs.fromJson(prefs.toJson());
    expect(back, prefs);
    expect((back.settings.attenuation, back.settings.attenuateOthers, back.settings.attenuateMe), (0.6, false, true));
  });

  test('music mode is kept and goes to the call', () {
    expect(const VoicePrefs().settings.musicMode, isFalse);
    final prefs = const VoicePrefs().copyWith(musicMode: true);
    final back = VoicePrefs.fromJson(prefs.toJson());
    expect(back.musicMode, isTrue);
    expect(back.settings.musicMode, isTrue);
  });

  test('opening a voice channel joins it only when asked to, and that is kept', () {
    expect(const VoicePrefs().joinOnOpen, isFalse, reason: 'its Join button joins');
    expect(VoicePrefs.fromJson(const {}).joinOnOpen, isFalse, reason: 'settings kept before it was a setting');
    expect(VoicePrefs.fromJson(const VoicePrefs(joinOnOpen: true).toJson()).joinOnOpen, isTrue);
  });

  test('on a phone, the microphone is asked for first and the notification follows the call', () async {
    final backend = _FakeBackend();
    final platform = _FakePlatform();
    final voice = Voice(backend, ownId: '@me:x', platform: platform);
    await pumpEventQueue();
    voice.join('!a', place: 'General / Club');
    expect(voice.state!.phase, CallPhase.connecting);
    expect(platform.log, ['ask']);
    expect(backend.log, isEmpty, reason: 'still asking');

    // Refused: the call goes on, to listen.
    platform.asked.complete(false);
    await pumpEventQueue();
    expect(platform.log, ['ask', 'started General / Club']);
    expect(backend.log.single, startsWith('join !a'));

    await voice.leave();
    expect(platform.log.last, 'ended');
  });

  test('the call shrinks into picture-in-picture while there\'s something to watch', () async {
    final backend = _FakeBackend();
    final platform = _FakePlatform()..asked.complete(true);
    final voice = Voice(backend, ownId: '@me:x', platform: platform);
    addTearDown(voice.dispose);
    await pumpEventQueue();
    voice.join('!a');
    await pumpEventQueue();
    backend.states['!a']!.add(_connected('!a'));
    await pumpEventQueue();
    expect(
      platform.log.where((l) => l.startsWith('picture')),
      isEmpty,
      reason: 'voices alone keep to the notification',
    );
    const screen = CallVideo(
      userId: '@kai:x',
      participant: '@kai:x:D',
      trackSid: 'TR_1',
      screen: true,
      unencrypted: false,
    );
    backend.states['!a']!.add(_connected('!a', videos: [screen]));
    await pumpEventQueue();
    backend.states['!a']!.add(_connected('!a', videos: [screen], speaking: true));
    await pumpEventQueue();
    expect(platform.log.where((l) => l.startsWith('picture')), ['picture in picture true']);
    backend.states['!a']!.add(_connected('!a'));
    await pumpEventQueue();
    expect(platform.log.last, 'picture in picture false');
  });

  test('the call\'s notification shows who\'s in it and for how long, and its Mute and Deafen work', () async {
    final backend = _FakeBackend();
    final platform = _FakePlatform()..asked.complete(true);
    final voice = Voice(backend, ownId: '@me:x', platform: platform);
    await pumpEventQueue();
    voice.join('!a', place: 'General / Club');
    await pumpEventQueue();
    expect(platform.notices.last.connectedAtMs, isNull, reason: 'no timer while connecting');

    const kai = CallParticipant(userId: '@kai:x', participant: '@kai:x:D', speaking: false, muted: false);
    const kaiPhone = CallParticipant(userId: '@kai:x', participant: '@kai:x:P', speaking: false, muted: false);
    const guest = CallParticipant(
      userId: '@guests:x',
      participant: 'g1',
      speaking: false,
      muted: false,
      guestName: 'Lou',
    );
    const guest2 = CallParticipant(
      userId: '@guests:x',
      participant: 'g2',
      speaking: false,
      muted: false,
      guestName: 'Ash',
    );
    backend.states['!a']!.add(_connected('!a', participants: [kai, kaiPhone, guest, guest2]));
    await pumpEventQueue();
    final notice = platform.notices.last;
    expect(notice.others, 3, reason: 'Kai once, on two devices; each guest');
    expect(notice.connectedAtMs, isNotNull);
    final shown = platform.notices.length;

    // Speaking changes nothing the notification shows: it isn't posted again.
    backend.states['!a']!.add(_connected('!a', participants: [kai, kaiPhone, guest, guest2], speaking: true));
    await pumpEventQueue();
    expect(platform.notices, hasLength(shown));

    platform.pressMute!(true);
    expect(voice.muted, isTrue);
    expect(backend.log.last, 'muted true');
    expect(platform.notices.last.muted, isTrue);
    expect(platform.notices.last.connectedAtMs, notice.connectedAtMs, reason: 'the timer runs on');
    expect(platform.notices.last.toMap(words)['text'], 'You and 3 others · Muted');

    platform.pressDeafen!(true);
    expect(voice.deafened, isTrue);
    expect(platform.notices.last.toMap(words)['text'], 'You and 3 others · Deafened');
    platform.pressMute!(false);
    expect(voice.deafened, isFalse, reason: 'unmuting undeafens, as in the app');

    await voice.leave();
    final last = platform.notices.length;
    voice.join('!b');
    await pumpEventQueue();
    expect(platform.notices.length, greaterThan(last), reason: 'a new call is shown afresh');
    expect(platform.notices.last.connectedAtMs, isNull);
  });

  test('leaving while the microphone is asked for joins nothing', () async {
    final backend = _FakeBackend();
    final platform = _FakePlatform();
    final voice = Voice(backend, ownId: '@me:x', platform: platform);
    await pumpEventQueue();
    voice.join('!a');
    await voice.leave();
    platform.asked.complete(true);
    await pumpEventQueue();
    expect(backend.log.where((l) => l.startsWith('join')), isEmpty);
    expect(platform.log.where((l) => l.startsWith('started')), isEmpty);
    expect(voice.state, isNull);
  });

  test('a call that ends by itself takes the notification away', () async {
    final backend = _FakeBackend();
    final platform = _FakePlatform()..asked.complete(true);
    final voice = Voice(backend, ownId: '@me:x', platform: platform);
    await pumpEventQueue();
    voice.join('!a');
    await pumpEventQueue();
    backend.states['!a']!.add(
      const CallState(
        roomId: '!a',
        phase: CallPhase.ended,
        encrypted: false,
        audio: false,
        muted: false,
        deafened: false,
        speaking: false,
        speakingOnly: false,
        participants: [],
        videos: [],
        camera: false,
        screen: false,
        hands: [],
        reactions: [],
        handRaised: false,
      ),
    );
    await pumpEventQueue();
    expect(platform.log, ['ask', 'started ', 'ended']);
  });

  testWidgets('push-to-talk: the key in the window, and the desktop\'s shortcut anywhere', (tester) async {
    final backend = _FakeBackend();
    final shortcut = _FakeShortcut();
    final voice = Voice(backend, ownId: '@me:x', shortcut: shortcut);
    addTearDown(voice.dispose);
    await tester.runAsync(pumpEventQueue);

    // Off: the key types as ever, and nothing is bound.
    await tester.sendKeyDownEvent(LogicalKeyboardKey.backquote);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.backquote);
    expect(backend.log.where((l) => l.startsWith('talking')), isEmpty);
    expect(shortcut.log, isEmpty);

    await tester.runAsync(
      () => voice.setPrefs(voice.prefs.copyWith(pushToTalk: true, talkKey: () => LogicalKeyboardKey.backquote.keyId)),
    );
    expect(voice.prefs.settings.pushToTalk, isTrue);
    expect(shortcut.log, ['bind']);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.backquote);
    expect(voice.talking, isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.backquote);
    expect(voice.talking, isFalse);

    shortcut.onTalk!(true);
    expect(voice.talking, isTrue);
    shortcut.onTalk!(false);
    expect(backend.log.where((l) => l.startsWith('talking')), [
      'talking true',
      'talking false',
      'talking true',
      'talking false',
    ]);

    // Turned off while held: let go, and the shortcut too.
    voice.talk(true);
    await tester.runAsync(() => voice.setPrefs(voice.prefs.copyWith(pushToTalk: false)));
    expect(voice.talking, isFalse);
    expect(shortcut.log, ['bind', 'unbind']);
  });

  test('a call ringing us rings until declined, answered, or over, but not over a call', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    const ring = IncomingCall(roomId: '!dm', caller: '@kai:x', vip: false, untilMs: 0, video: false);
    backend.rings.add(const [ring]);
    await pumpEventQueue();
    expect(voice.rings, [ring]);
    expect(backend.log.last, 'ringing true');

    await voice.decline('!dm');
    expect(voice.rings, isEmpty);
    expect(backend.log.sublist(backend.log.length - 2), ['ringing false', 'decline !dm']);

    // Answered: joining stops it.
    backend.rings.add(const [ring]);
    await pumpEventQueue();
    voice.join('!dm');
    expect(voice.rings, isEmpty, reason: 'not the call we\'re in');
    expect(backend.log.where((l) => l.startsWith('ringing')).last, 'ringing false');

    // In a call, another rings quietly: the card, no ringtone.
    backend.rings.add(const [
      ring,
      IncomingCall(roomId: '!other', caller: '@lena:x', vip: false, untilMs: 0, video: false),
    ]);
    await pumpEventQueue();
    expect(voice.rings.map((r) => r.roomId), ['!other']);
    expect(backend.log.where((l) => l.startsWith('ringing')).last, 'ringing false');
    await voice.leave();
    expect(backend.log.where((l) => l.startsWith('ringing')).last, 'ringing true');
    backend.rings.add(const []);
    await pumpEventQueue();
    expect(backend.log.last, 'ringing false');
  });

  test('a phone rings with its own ringtone', () async {
    final backend = _FakeBackend();
    final platform = _FakePlatform();
    final voice = Voice(backend, ownId: '@me:x', platform: platform);
    backend.rings.add(const [IncomingCall(roomId: '!dm', caller: '@kai:x', vip: false, untilMs: 0, video: false)]);
    await pumpEventQueue();
    expect(platform.log, ['ring true']);
    voice.dispose();
    expect(platform.log, ['ring true', 'ring false']);
    expect(backend.log.where((l) => l.startsWith('ringing')), isEmpty);
  });

  test('the camera films while the call or the video test uses it, and the call takes it along', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    await voice.setCamera(true);
    expect(backend.log, isEmpty, reason: 'not in a call');

    voice.join('!a');
    backend.states['!a']!.add(_connected('!a'));
    await pumpEventQueue();
    backend.log.clear();
    await voice.setCamera(true);
    expect(voice.cameraOn, isTrue);
    expect(backend.log, ['film null', 'send camera true']);

    // The video test too: the camera's already filming.
    expect(await voice.useCamera(#test), isTrue);
    await voice.setCamera(false);
    expect(voice.cameraOn, isFalse);
    expect(backend.log, ['film null', 'send camera true', 'send camera false'], reason: 'still filming for the test');
    voice.releaseCamera(#test);
    expect(backend.log.last, 'stop filming');

    // Another camera picked while filming: that one instead.
    await voice.setCamera(true);
    await voice.setPrefs(voice.prefs.copyWith(camera: () => '/dev/video2'));
    expect(backend.log, contains('film /dev/video2'));

    // Leaving takes the camera along.
    backend.log.clear();
    await voice.leave();
    expect(voice.cameraOn, isFalse);
    expect(backend.log, ['stop filming', 'leave']);
  });

  test('a video call films from the start and sends the camera once it\'s in', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    voice.join('!dm', video: true);
    await pumpEventQueue();
    expect(backend.log, contains('join !dm muted=false deafened=false people= video'));
    expect(backend.log, contains('film null'), reason: 'the picture ready for when we are in');
    expect(backend.log, isNot(contains('send camera true')), reason: 'not in yet');
    backend.states['!dm']!.add(_connected('!dm'));
    await pumpEventQueue();
    expect(voice.cameraOn, isTrue);
    expect(backend.log.where((l) => l == 'send camera true'), hasLength(1));
    expect(backend.log, isNot(contains('stop filming')), reason: 'the camera handed on, never stopped between');

    // A call to talk leaves the camera off.
    backend.log.clear();
    await voice.leave();
    voice.join('!other');
    backend.states['!other']!.add(_connected('!other'));
    await pumpEventQueue();
    expect(voice.cameraOn, isFalse);
    expect(backend.log, isNot(contains('send camera true')));
  });

  test('a video call left before it connects lets the camera go', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    voice.join('!dm', video: true);
    await pumpEventQueue();
    await voice.leave();
    expect(backend.log, contains('stop filming'));
    expect(voice.cameraOn, isFalse);
  });

  test('a camera that can\'t be used says why, and stays off', () async {
    final backend = _FakeBackend()..cameraFails = 'can\'t use the camera: Device or resource busy';
    final voice = Voice(backend, ownId: '@me:x');
    voice.join('!a');
    backend.states['!a']!.add(_connected('!a'));
    await pumpEventQueue();
    await voice.setCamera(true);
    expect(voice.cameraOn, isFalse);
    expect(voice.cameraError, 'Can\'t use the camera: Device or resource busy.');
    expect(backend.log, isNot(contains('send camera true')));
    expect(backend.log, isNot(contains('stop filming')), reason: 'it never started');

    backend.cameraFails = null;
    await voice.setCamera(true);
    expect(voice.cameraOn, isTrue);
    expect(voice.cameraError, isNull);
  });

  test('an app\'s sound goes with the screen once it\'s shared; without it, the screen still is', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    voice.join('!a');
    backend.states['!a']!.add(_connected('!a'));
    await pumpEventQueue();
    expect(await voice.soundApps(), [SoundApp(name: 'Music player')]);
    backend.log.clear();

    const music = ScreenSound.app(name: 'Music player');
    await voice.setScreen(true, sound: music);
    expect(backend.log, ['capture screen'], reason: 'nothing to send it with yet');
    backend.screen!.add(const ScreenEvent.started());
    await pumpEventQueue();
    expect(backend.log, ['capture screen', 'share screen true', 'screen sound $music']);
    expect(voice.screenSound, music);

    // Stopping takes the sound along with the screen.
    await voice.setScreen(false);
    expect(backend.log.last, 'share screen false');

    // Its sound can't be had: the screen is shared regardless, and says why.
    backend
      ..soundFails = 'audio: no sound server'
      ..log.clear();
    await voice.setScreen(true, sound: const ScreenSound.everything());
    backend.screen!.add(const ScreenEvent.started());
    await pumpEventQueue();
    expect(voice.screenOn, isTrue);
    expect(voice.screenSoundError, 'Audio: no sound server.');
    expect(backend.log, isNot(contains('share screen false')));

    // Without sound: none is asked for.
    await voice.setScreen(false);
    backend.log.clear();
    await voice.setScreen(true);
    backend.screen!.add(const ScreenEvent.started());
    await pumpEventQueue();
    expect(backend.log, ['capture screen', 'share screen true']);
    expect(voice.screenSoundError, isNull);
  });

  test('a screen or window picked in Miscord, as on X11 and Windows, is the one captured', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    voice.join('!a');
    backend.states['!a']!.add(_connected('!a'));
    await pumpEventQueue();
    final sources = await voice.shareSources();
    expect([for (final s in sources) s.window], [false, true]);
    backend.log.clear();

    await voice.setScreen(true, source: sources.last);
    backend.screen!.add(const ScreenEvent.started());
    await pumpEventQueue();
    expect(backend.log, ['capture screen Editor', 'share screen true']);
    expect(voice.screenShared, isTrue);

    // Closed before it was picked: said so, and nothing's shared.
    await voice.setScreen(false);
    await voice.setScreen(true, source: sources.last);
    backend.screen!.add(const ScreenEvent.failed(reason: "That window isn't there any more"));
    await pumpEventQueue();
    expect(voice.screenOn, isFalse);
    expect(voice.screenError, "That window isn't there any more");
  });

  test('a screen is shared at the quality picked, and at that again next time', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    voice.join('!a');
    backend.states['!a']!.add(_connected('!a'));
    await pumpEventQueue();
    expect(voice.prefs.goLive, (height: 1080, fps: 30));

    await voice.setScreen(true, goLive: (height: 1440, fps: 60));
    await voice.setScreen(false);
    await voice.setScreen(true);
    expect(backend.goLives, [(height: 1440, fps: 60), (height: 1440, fps: 60)]);
    expect(VoicePrefs.fromJson(voice.prefs.toJson()).goLive, (height: 1440, fps: 60));
  });

  test('the screen is shared once picked, and stops when the desktop stops it or the call ends', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    await voice.setScreen(true);
    expect(backend.log, isEmpty, reason: 'not in a call');

    voice.join('!a');
    backend.states['!a']!.add(_connected('!a'));
    await pumpEventQueue();
    backend.log.clear();
    await voice.setScreen(true);
    expect(voice.screenOn, isTrue);
    expect(voice.screenShared, isFalse, reason: 'the desktop is asking what');
    expect(backend.log, ['capture screen']);

    backend.screen!.add(const ScreenEvent.started());
    await pumpEventQueue();
    expect(voice.screenShared, isTrue);
    expect(backend.log, ['capture screen', 'share screen true']);

    // Stopped from the desktop's own controls.
    backend.screen!.add(const ScreenEvent.ended());
    await pumpEventQueue();
    expect(voice.screenOn, isFalse);
    expect(voice.screenShared, isFalse);
    expect(backend.log, ['capture screen', 'share screen true', 'stop capturing', 'share screen false']);

    // Nothing picked: simply not shared, with nothing to say.
    backend.log.clear();
    await voice.setScreen(true);
    backend.screen!.add(const ScreenEvent.ended());
    await pumpEventQueue();
    expect(voice.screenOn, isFalse);
    expect(voice.screenError, isNull);

    // Can't: says why.
    await voice.setScreen(true);
    backend.screen!.add(const ScreenEvent.failed(reason: 'the screen can\'t be shared here'));
    await pumpEventQueue();
    expect(voice.screenOn, isFalse);
    expect(voice.screenError, 'the screen can\'t be shared here');

    // Leaving takes it along.
    await voice.setScreen(true);
    backend.screen!.add(const ScreenEvent.started());
    await pumpEventQueue();
    backend.log.clear();
    await voice.leave();
    expect(voice.screenOn, isFalse);
    expect(backend.log, ['stop capturing', 'leave']);
  });

  test('a screen stopped while it\'s being picked isn\'t shared once picked', () async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    voice.join('!a');
    backend.states['!a']!.add(_connected('!a'));
    await pumpEventQueue();
    await voice.setScreen(true);
    final picking = backend.screen!;
    await voice.setScreen(false);
    picking.add(const ScreenEvent.started());
    await pumpEventQueue();
    expect(voice.screenShared, isFalse);
    expect(backend.log, isNot(contains('share screen true')));
  });

  testWidgets('a voice channel\'s status is under it, and those in its call can set it', (tester) async {
    final backend = _FakeBackend();
    final voice = Voice(backend, ownId: '@me:x');
    addTearDown(voice.dispose);
    backend.calls.add(const [
      RoomCall(roomId: '!vox', userIds: ['@kai:x']),
    ]);
    backend.statuses.add(const [VoiceStatus(roomId: '!vox', status: 'ranked grind')]);
    await tester.runAsync(pumpEventQueue);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: VoiceScope(
            voice: voice,
            child: const VoiceChannelMembers(roomId: '!vox'),
          ),
        ),
      ),
    );
    expect(find.text('ranked grind'), findsOneWidget);
    expect(find.byIcon(Icons.edit_rounded), findsNothing, reason: "we're not in its call");
    await tester.tap(find.text('ranked grind'));
    await tester.pump();
    expect(find.byType(AlertDialog), findsNothing);

    voice.join('!vox');
    await tester.runAsync(pumpEventQueue);
    backend.states['!vox']!.add(_connected('!vox'));
    await tester.runAsync(pumpEventQueue);
    await tester.pump();
    await tester.tap(find.text('ranked grind'));
    await tester.pumpAndSettle();
    expect(find.text('Set a channel status'), findsWidgets);
    await tester.enterText(find.byType(TextField), 'watching Dune');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(backend.setStatuses, [('!vox', 'watching Dune')]);

    // Cleared from the same dialog.
    await tester.tap(find.text('ranked grind'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear status'));
    await tester.pumpAndSettle();
    expect(backend.setStatuses.last, ('!vox', null));

    // None set: those in the call are asked for one.
    backend.statuses.add(const []);
    await tester.runAsync(pumpEventQueue);
    await tester.pump();
    expect(find.text('Set a channel status'), findsOneWidget);
    await tester.runAsync(voice.leave);
  });

  testWidgets('a voice channel says what joining needs, rather than failing to', (tester) async {
    final voice = Voice(_FakeBackend(), ownId: '@me:x');
    addTearDown(voice.dispose);
    Future<void> card({required bool canConnect}) => tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: VoiceScope(
            voice: voice,
            child: VoiceChannelCard(roomId: '!vox', name: 'Vox', canConnect: canConnect),
          ),
        ),
      ),
    );
    ButtonStyleButton join() => tester.widget<ButtonStyleButton>(
      find.ancestor(of: find.text('Join voice'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)),
    );
    await card(canConnect: false);
    expect(find.textContaining('Connect permission'), findsOneWidget);
    expect(join().onPressed, isNull);

    await card(canConnect: true);
    expect(find.textContaining('Connect permission'), findsNothing);
    expect(join().onPressed, isNotNull);
  });

  testWidgets(
    'in a call on another device: the card says so and offers to move it here; moved away, this one says where',
    (tester) async {
      final backend = _FakeBackend();
      final platform = _FakePlatform()..asked.complete(true);
      final voice = Voice(backend, ownId: '@me:x', platform: platform);
      addTearDown(voice.dispose);
      backend.calls.add(const [
        RoomCall(roomId: '!vox', userIds: ['@kai:x', '@me:x']),
      ]);
      await tester.runAsync(pumpEventQueue);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: Scaffold(
            body: VoiceScope(
              voice: voice,
              child: Column(
                children: [
                  const VoiceChannelCard(roomId: '!vox', name: 'Vox'),
                  ListenableBuilder(
                    listenable: voice,
                    builder: (_, _) => VoicePanel(voice: voice, channelName: 'Vox'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.text("You're in this call on another device"), findsOneWidget);
      await tester.tap(find.text('Move here'));
      await tester.runAsync(pumpEventQueue);
      backend.states['!vox']!.add(_connected('!vox'));
      await tester.runAsync(pumpEventQueue);
      await tester.pump();
      expect(voice.roomId, '!vox');
      expect(find.text('Leave'), findsOneWidget);

      // Then answered on the phone: this one's out, quietly, and says why.
      backend.states['!vox']!.add(
        const CallState(
          roomId: '!vox',
          phase: CallPhase.moved,
          encrypted: false,
          audio: false,
          muted: false,
          deafened: false,
          speaking: false,
          speakingOnly: false,
          participants: [],
          videos: [],
          camera: false,
          screen: false,
          hands: [],
          reactions: [],
          handRaised: false,
        ),
      );
      await tester.runAsync(pumpEventQueue);
      await tester.pump();
      expect(voice.roomId, isNull);
      expect(platform.log.last, 'ended');
      expect(find.text('Moved to your other device'), findsOneWidget);
    },
  );
}

/// A mono 16-bit WAV of [samples] at the call's rate, as our sounds are kept.
Uint8List _wav(int samples) {
  final data = ByteData(44 + samples * 2);
  void tag(int at, String t) {
    for (var i = 0; i < 4; i++) {
      data.setUint8(at + i, t.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  data.setUint32(4, 36 + samples * 2, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little);
  data.setUint16(22, 1, Endian.little);
  data.setUint32(24, 48000, Endian.little);
  data.setUint32(28, 96000, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  data.setUint32(40, samples * 2, Endian.little);
  return data.buffer.asUint8List();
}

extension on CallState {
  CallState copyWithPhase(CallPhase phase) => CallState(
    roomId: roomId,
    phase: phase,
    encrypted: encrypted,
    audio: audio,
    muted: muted,
    deafened: deafened,
    speaking: speaking,
    speakingOnly: false,
    participants: participants,
    videos: videos,
    camera: camera,
    screen: screen,
    hands: hands,
    reactions: reactions,
    handRaised: handRaised,
  );
}
