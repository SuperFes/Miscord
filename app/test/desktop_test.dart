import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/desktop.dart';
import 'package:miscord/src/rust/api/desktop.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/desktop_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Backend implements DesktopBackend {
  StreamController<DesktopCommand>? commands;
  final states = <DesktopState>[];
  final told = <(String, Map<String, String>)>[];
  int stops = 0;

  @override
  Stream<DesktopCommand> start() => (commands = StreamController()).stream;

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
  void open(String room) => done.add('open $room');
  @override
  void call(String room) => done.add('call $room');
  @override
  void show() => done.add('show');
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
    ]);
    api.dispose();
    expect(backend.stops, 1);
  });

  test('how things stand is told once, and again once switched back on', () async {
    final backend = _Backend();
    final api = DesktopApi(_Controls(), backend: backend);
    await pumpEventQueue();
    api
      ..tell(_state)
      ..tell(_state);
    expect(backend.states, [_state]);
    api.event('mention', {'room': '!a'});
    expect(backend.told.single.$1, 'mention');

    await DesktopPrefs.api.set(false);
    expect(backend.stops, 1);
    api.event('dm', const {});
    expect(backend.told, hasLength(1));
    await DesktopPrefs.api.set(true);
    // The state as it stood, for the new listener.
    expect(backend.states, [_state, _state]);
    api.dispose();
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
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    expect(find.textContaining('miscord-ctl mute toggle'), findsNothing);
  });
}
