import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/desktop.dart';
import 'package:miscord/src/rust/api/desktop.dart';
import 'package:miscord/src/rust/api/types.dart' show PresenceStatus;
import 'package:miscord/src/taskbar_buttons.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/desktop_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Backend implements DesktopBackend {
  StreamController<DesktopCommand>? commands;
  final states = <DesktopState>[];
  final told = <(String, Map<String, String>)>[];
  int stops = 0;

  final settings = <DesktopSettings>[];

  @override
  Stream<DesktopCommand> start(DesktopSettings settings) {
    this.settings.add(settings);
    return (commands = StreamController()).stream;
  }

  @override
  void setSettings(DesktopSettings settings) => this.settings.add(settings);

  @override
  void setMedia(DesktopMedia? media) {}

  final rooms = <List<DesktopRoom>>[];
  @override
  void setRooms(List<DesktopRoom> rooms) => this.rooms.add(rooms);

  @override
  void stop() => stops++;

  @override
  void setState(DesktopState state) => states.add(state);

  @override
  void tell(String kind, Map<String, String> details) => told.add((kind, details));
}

class _Controls implements DesktopControls {
  final done = <String>[];

  @override
  void mute(bool? on) => done.add('mute $on');
  @override
  void deafen(bool? on) => done.add('deafen $on');
  @override
  void talk(bool on) => done.add('talk $on');
  @override
  void leave() => done.add('leave');
  @override
  void status(String status) => done.add('status $status');
  @override
  void playing(String? name, String? details) => done.add('playing $name $details');
  @override
  void open(String room, {String? token}) => done.add('open $room ${token ?? ''}'.trim());
  @override
  void call(String room) => done.add('call $room');
  @override
  void show() => done.add('show');
  @override
  void phone(bool on, String caller) => done.add('phone $on $caller');
  @override
  void desktopQuiet(bool on) => done.add('quiet $on');
  @override
  void locked(bool on) => done.add('locked $on');
  @override
  void media(bool? play) => done.add('media $play');
}

const _state = DesktopState(
  ready: true,
  unread: 2,
  mentions: 1,
  inCall: false,
  callRoom: '',
  callName: '',
  muted: false,
  deafened: false,
  talking: false,
  status: 'online',
);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DesktopPrefs.load();
    DesktopPrefs.api.value = true;
    DesktopPrefs.awake.value = true;
    DesktopPrefs.phone.value = PhoneAction.mute;
  });

  test('what programs ask is done as the controls would', () async {
    final backend = _Backend();
    final controls = _Controls();
    final api = DesktopApi(controls, backend: backend);
    await pumpEventQueue();
    for (final c in const [
      DesktopCommand.mute(),
      DesktopCommand.deafen(on_: false),
      DesktopCommand.talk(on_: true),
      DesktopCommand.status(status: 'dnd'),
      DesktopCommand.playing(name: 'Celeste', details: 'Chapter 3'),
      DesktopCommand.stopPlaying(),
      DesktopCommand.call(room: '#general:example.org'),
      DesktopCommand.phone(on_: true, caller: 'Mum'),
      DesktopCommand.desktopQuiet(on_: false),
      DesktopCommand.locked(on_: true),
      DesktopCommand.media(),
      DesktopCommand.found(room: '!a:x', token: 'tok'),
    ]) {
      backend.commands!.add(c);
    }
    await pumpEventQueue();
    expect(controls.done, [
      'mute null',
      'deafen false',
      'talk true',
      'status dnd',
      'playing Celeste Chapter 3',
      'playing null null',
      'call #general:example.org',
      'phone true Mum',
      'quiet false',
      'locked true',
      'media null',
      'open !a:x tok',
    ]);
    api.dispose();
    expect(backend.stops, 1);
  });

  test('how things stand is told once, and settings as they change', () async {
    final backend = _Backend();
    final api = DesktopApi(_Controls(), backend: backend);
    await pumpEventQueue();
    api
      ..tell(_state)
      ..tell(_state);
    expect(backend.states, [_state]);
    api.event('mention', {'room': '!a'});
    expect(backend.told.single.$1, 'mention');
    const room = DesktopRoom(id: '!a', name: '#general', place: 'Games', direct: false);
    api
      ..rooms(const [room])
      ..rooms(const [room]);
    expect(backend.rooms, hasLength(1));

    expect(backend.settings.single.api, isTrue);
    expect(backend.settings.single.phone, isTrue);
    await DesktopPrefs.api.set(false);
    await DesktopPrefs.phone.set(PhoneAction.nothing);
    expect(backend.settings.last.api, isFalse);
    expect(backend.settings.last.phone, isFalse);
    expect(backend.settings.last.awake, isTrue);
    api.dispose();
    expect(backend.stops, 1);
    // Gone, it hears no more.
    await DesktopPrefs.awake.set(false);
    expect(backend.settings, hasLength(3));
  });

  group('the phone', () {
    late bool inCall, muted, deafened;
    late List<String> done;
    late PhoneCalls calls;
    setUp(() {
      (inCall, muted, deafened) = (true, false, false);
      done = [];
      calls = PhoneCalls(
        inCall: () => inCall,
        muted: () => muted,
        deafened: () => deafened,
        setMuted: (on) {
          muted = on;
          done.add('muted $on');
        },
        setDeafened: (on) {
          deafened = on;
          done.add('deafened $on');
        },
        setStatus: (on) => done.add('status $on'),
      );
    });

    test('mutes in a call, and unmutes after', () {
      calls
        ..phone(true, PhoneAction.mute)
        // It rings again, or is answered: once is enough.
        ..phone(true, PhoneAction.mute)
        ..phone(false, PhoneAction.mute);
      expect(done, ['muted true', 'muted false']);
    });

    test('leaves be what was so already, or changed meanwhile', () {
      muted = true;
      calls
        ..phone(true, PhoneAction.muteAndDeafen)
        ..phone(false, PhoneAction.muteAndDeafen);
      expect(done, ['deafened true', 'deafened false']);
      done.clear();
      muted = false;
      calls.phone(true, PhoneAction.mute);
      muted = false; // unmuted by hand during the call
      calls.phone(false, PhoneAction.mute);
      expect(done, ['muted true']);
    });

    test('out of a call, only the status', () {
      inCall = false;
      calls
        ..phone(true, PhoneAction.mute)
        ..phone(false, PhoneAction.mute)
        ..phone(true, PhoneAction.status)
        ..phone(false, PhoneAction.status);
      expect(done, ['status true', 'status false']);
    });
  });

  test("ours follows the desktop's Do Not Disturb, and goes back after", () async {
    var status = PresenceStatus.idle;
    final quiet = QuietFollower(status: () => status, setStatus: (s) async => status = s);
    quiet.desktop(true);
    expect(status, PresenceStatus.busy);
    quiet.desktop(false);
    expect(status, PresenceStatus.idle);
    // On already: left on after.
    status = PresenceStatus.busy;
    quiet
      ..desktop(true)
      ..desktop(false);
    expect(status, PresenceStatus.busy);
    // Changed by hand meanwhile: left as it is.
    status = PresenceStatus.online;
    quiet.desktop(true);
    status = PresenceStatus.invisible;
    quiet.desktop(false);
    expect(status, PresenceStatus.invisible);
  });

  testWidgets('the settings show how to use it, and hide it when off', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Scaffold(
          body: SingleChildScrollView(child: DesktopSection(ctl: 'miscord-ctl')),
        ),
      ),
    );
    expect(find.text('Let programs here control Miscord'), findsOneWidget);
    expect(find.textContaining('miscord-ctl mute toggle'), findsOneWidget);
    expect(find.text('Stay awake during calls'), findsOneWidget);
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    expect(find.textContaining('miscord-ctl mute toggle'), findsNothing);
    expect(DesktopPrefs.api.value, isFalse);
  });

  test("the taskbar preview's buttons are drawn at the size the runner takes", () async {
    final rgba = await iconPixels(Icons.mic_off_rounded, 32, const Color(0xFFF23F43));
    expect(rgba, hasLength(32 * 32 * 4));
    expect(rgba.any((b) => b != 0), isTrue, reason: 'something was drawn');
  });
}
