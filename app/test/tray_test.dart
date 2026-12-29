import 'dart:io';
import 'dart:ui' as ui;

import 'package:dbus/dbus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/screens/settings_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/tray.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A panel's StatusNotifierWatcher, with a host when `host`.
class _Watcher extends DBusObject {
  _Watcher({this.host = true}) : super(DBusObjectPath(StatusNotifierTray.watcherPath));

  final bool host;
  final registered = <String>[];

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.name == 'RegisterStatusNotifierItem') {
      registered.add(call.values.first.asString());
      return DBusMethodSuccessResponse();
    }
    return DBusMethodErrorResponse.unknownMethod();
  }

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async =>
      name == 'IsStatusNotifierHostRegistered'
      ? DBusGetPropertyResponse(DBusBoolean(host))
      : DBusMethodErrorResponse.unknownProperty();
}

/// The login entry, kept in memory.
class _MemoryAutostart extends Autostart {
  _MemoryAutostart() : super(environment: const {});

  ({bool atLogin, bool hidden}) state = (atLogin: false, hidden: false);

  @override
  Future<({bool atLogin, bool hidden})> read() async => state;

  @override
  Future<void> write({required bool atLogin, required bool hidden}) async =>
      state = (atLogin: atLogin, hidden: atLogin && hidden);
}

/// A white square, as the tray's own icons are white or black on nothing.
Future<Uint8List> _png() async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(const Rect.fromLTWH(0, 0, 64, 64), Paint()..color = const Color(0xFFFFFFFF));
  final image = await recorder.endRecording().toImage(64, 64);
  return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

/// The ARGB of the pixel at (x, y).
List<int> _at(TrayPixmap p, int x, int y) {
  final i = (y * p.width + x) * 4;
  return p.argb.sublist(i, i + 4);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the icon comes in every size, as ARGB, with a red dot when something wants us', () async {
    final png = await _png();
    final plain = await trayPixmaps(png, dot: false);
    expect([for (final p in plain) p.width], traySizes);
    for (final p in plain) {
      expect(p.argb.length, p.width * p.height * 4);
    }
    final p22 = plain.first;
    expect(_at(p22, 21, 21), [255, 255, 255, 255], reason: 'white, opaque: alpha first');

    final dotted = (await trayPixmaps(png, dot: true)).last;
    final s = dotted.width;
    final red = _at(dotted, s - (s * 0.22).round(), s - (s * 0.22).round());
    expect(red[0], 255);
    expect(red[1], greaterThan(200), reason: 'red');
    expect(red[2], lessThan(100));
    // The gap between the dot and the icon is cut out.
    final centre = s - s * 0.22;
    expect(_at(dotted, (centre - s * 0.22 - s * 0.035).round(), centre.round())[0], 0);
    expect(_at(dotted, 2, 2), [255, 255, 255, 255], reason: 'the rest of the icon');
  });

  group('over D-Bus', () {
    late Directory dir;
    late DBusServer server;
    late DBusAddress address;
    late DBusClient panel;

    /// Once a signal stream's match rule is in the bus: a call made after
    /// it is answered after it, so a signal sent from then on arrives.
    Future<void> subscribed() async {
      await pumpEventQueue();
      await panel.callMethod(
        destination: 'org.freedesktop.DBus',
        path: DBusObjectPath('/org/freedesktop/DBus'),
        interface: 'org.freedesktop.DBus',
        name: 'GetId',
        replySignature: DBusSignature('s'),
      );
    }

    late DBusClient app;
    late StatusNotifierTray tray;
    late List<String?> opened;
    late List<bool> busy;
    late List<String> call;
    late int quit;
    late int drawn;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('miscord-tray');
      server = DBusServer();
      address = await server.listenAddress(DBusAddress.unix(dir: dir));
      panel = DBusClient(address);
      app = DBusClient(address);
      opened = [];
      busy = [];
      call = [];
      quit = 0;
      drawn = 0;
      tray = StatusNotifierTray(
        bus: app,
        processId: 42,
        icon: ({required dot}) async {
          drawn++;
          return [
            (width: 1, height: 1, argb: Uint8List.fromList(dot ? [255, 242, 63, 67] : [255, 255, 255, 255])),
          ];
        },
        onOpen: opened.add,
        onQuit: () => quit++,
        onBusy: busy.add,
        onMute: (m) => call.add('mute $m'),
        onDeafen: (d) => call.add('deafen $d'),
      );
    });

    tearDown(() async {
      await tray.dispose();
      await app.close();
      await panel.close();
      await server.close();
      await dir.delete(recursive: true);
    });

    Future<_Watcher> watch({bool host = true}) async {
      final watcher = _Watcher(host: host);
      await panel.registerObject(watcher);
      await panel.requestName(StatusNotifierTray.watcherName);
      return watcher;
    }

    DBusRemoteObject item() => DBusRemoteObject(
      panel,
      name: 'org.kde.StatusNotifierItem-42-1',
      path: DBusObjectPath(StatusNotifierTray.itemPath),
    );

    DBusRemoteObject menu() => DBusRemoteObject(
      panel,
      name: 'org.kde.StatusNotifierItem-42-1',
      path: DBusObjectPath(StatusNotifierTray.menuPath),
    );

    const sni = 'org.kde.StatusNotifierItem';
    const dbusmenu = 'com.canonical.dbusmenu';

    /// The menu's items' labels, or "-" for a separator, with a check when ticked.
    Future<List<String>> labels() async {
      final reply = await menu().callMethod(dbusmenu, 'GetLayout', [
        const DBusInt32(0),
        const DBusInt32(-1),
        DBusArray.string([]),
      ]);
      final root = reply.values[1].asStruct();
      return [
        for (final child in root[2].asVariantArray())
          switch (child.asStruct()[1].asStringVariantDict()) {
            final p when p['type']?.asString() == 'separator' => '-',
            final p => '${p['label']!.asString()}${p['toggle-state']?.asInt32() == 1 ? ' ✓' : ''}',
          },
      ];
    }

    test('registers with the panel, and is live while it has a host', () async {
      final watcher = await watch();
      await tray.start();
      expect(watcher.registered, ['org.kde.StatusNotifierItem-42-1']);
      expect(tray.live.value, isTrue);

      final props = await item().getAllProperties(sni);
      expect(props['Id']!.asString(), 'app.miscord.miscord');
      expect(props['Menu']!.asObjectPath().value, StatusNotifierTray.menuPath);
      expect(props['IconPixmap']!.asArray(), hasLength(1));
    });

    test('in a Flatpak it takes no name, and the panel knows it by its connection\'s', () async {
      final watcher = await watch();
      // In place of setUp's, which tearDown disposes.
      final sandboxed = tray = StatusNotifierTray(
        bus: app,
        processId: 42,
        sandboxed: true,
        icon: ({required dot}) async => [
          (width: 1, height: 1, argb: Uint8List.fromList([255, 255, 255, 255])),
        ],
        onOpen: opened.add,
        onQuit: () => quit++,
        onBusy: busy.add,
      );
      await sandboxed.start();
      expect(app.uniqueName, startsWith(':'));
      expect(watcher.registered, [app.uniqueName]);
      expect(sandboxed.live.value, isTrue);
      expect(await panel.getNameOwner('org.kde.StatusNotifierItem-42-1'), isNull);
      final props = await DBusRemoteObject(
        panel,
        name: app.uniqueName,
        path: DBusObjectPath(StatusNotifierTray.itemPath),
      ).getAllProperties(sni);
      expect(props['Id']!.asString(), 'app.miscord.miscord');
    });

    test('a watcher without a host is no tray', () async {
      await watch(host: false);
      await tray.start();
      expect(tray.live.value, isFalse);
    });

    test('a panel that comes later, or goes, is noticed', () async {
      await tray.start();
      expect(tray.live.value, isFalse, reason: 'nothing to register with');
      final watcher = await watch();
      await pumpEventQueue(times: 50);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(watcher.registered, hasLength(1));
      expect(tray.live.value, isTrue);

      await panel.releaseName(StatusNotifierTray.watcherName);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(tray.live.value, isFalse);
    });

    test('clicking it opens Miscord, with the activation token the host gave', () async {
      await watch();
      await tray.start();
      await item().callMethod(sni, 'Activate', [const DBusInt32(0), const DBusInt32(0)]);
      await item().callMethod(sni, 'ProvideXdgActivationToken', [const DBusString('token-1')]);
      await item().callMethod(sni, 'Activate', [const DBusInt32(0), const DBusInt32(0)]);
      await item().callMethod(sni, 'SecondaryActivate', [const DBusInt32(0), const DBusInt32(0)]);
      expect(opened, [null, 'token-1', null], reason: 'each token once');
    });

    test('what wants us dots the icon and fills the tooltip', () async {
      await watch();
      await tray.start();
      final signals = <String>[];
      final sub = DBusSignalStream(panel, interface: sni).listen((s) => signals.add(s.name));
      await subscribed();
      expect(drawn, 1);

      await tray.show(const TrayState(count: 3));
      for (var i = 0; i < 100 && !(signals.contains('NewIcon') && signals.contains('NewToolTip')); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(signals, containsAll(['NewIcon', 'NewToolTip']));
      final props = await item().getAllProperties(sni);
      expect(props['IconPixmap']!.asArray().first.asStruct()[2].asByteArray(), [255, 242, 63, 67]);
      expect(props['ToolTip']!.asStruct()[3].asString(), '3 unread mentions or messages');

      await tray.show(const TrayState(count: 4));
      expect(drawn, 2, reason: 'still a dot: not drawn again');
      await tray.show(const TrayState());
      expect(drawn, 3);
      expect((await item().getAllProperties(sni))['ToolTip']!.asStruct()[3].asString(), '');
      await sub.cancel();
    });

    test('the menu opens, quits and sets Do Not Disturb while signed in', () async {
      await watch();
      await tray.start();
      expect(await labels(), ['Open Miscord', '-', 'Quit Miscord'], reason: 'signed out');

      final updates = <int>[];
      final sub = DBusSignalStream(
        panel,
        interface: dbusmenu,
        name: 'LayoutUpdated',
      ).listen((s) => updates.add(s.values.first.asUint32()));
      await subscribed();
      await tray.show(const TrayState(busy: false));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(updates, hasLength(1));
      expect(await labels(), ['Open Miscord', 'Do Not Disturb', '-', 'Quit Miscord']);
      await tray.show(const TrayState(busy: true));
      expect(await labels(), contains('Do Not Disturb ✓'));

      Future<void> click(int id) => menu().callMethod(dbusmenu, 'Event', [
        DBusInt32(id),
        const DBusString('clicked'),
        const DBusVariant(DBusInt32(0)),
        const DBusUint32(0),
      ]);
      final ids = [
        for (final child in (await menu().callMethod(dbusmenu, 'GetLayout', [
          const DBusInt32(0),
          const DBusInt32(-1),
          DBusArray.string([]),
        ])).values[1].asStruct()[2].asVariantArray())
          child.asStruct()[0].asInt32(),
      ];
      await click(ids[0]);
      await click(ids[1]);
      await click(ids[3]);
      expect(opened, [null]);
      expect(busy, [false], reason: 'ticked: turns it off');
      expect(quit, 1);
      await sub.cancel();
    });

    test('in a call, the menu mutes and deafens', () async {
      await watch();
      await tray.start();
      await tray.show(const TrayState(busy: false, muted: false, deafened: true));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(await labels(), ['Open Miscord', 'Do Not Disturb', '-', 'Mute', 'Deafen ✓', '-', 'Quit Miscord']);
      Future<void> click(int id) => menu().callMethod(dbusmenu, 'Event', [
        DBusInt32(id),
        const DBusString('clicked'),
        const DBusVariant(DBusInt32(0)),
        const DBusUint32(0),
      ]);
      final ids = [
        for (final child in (await menu().callMethod(dbusmenu, 'GetLayout', [
          const DBusInt32(0),
          const DBusInt32(-1),
          DBusArray.string([]),
        ])).values[1].asStruct()[2].asVariantArray())
          child.asStruct()[0].asInt32(),
      ];
      await click(ids[3]);
      await click(ids[4]);
      expect(call, ['mute true', 'deafen false']);

      // Out of the call, they go.
      await tray.show(const TrayState(busy: false));
      expect(await labels(), ['Open Miscord', 'Do Not Disturb', '-', 'Quit Miscord']);
    });
  });

  group('autostart', () {
    late Directory home;
    late Autostart autostart;

    setUp(() async {
      home = await Directory.systemTemp.createTemp('miscord-autostart');
      autostart = Autostart(environment: {'HOME': home.path}, executable: '/opt/miscord/miscord');
    });
    tearDown(() => home.delete(recursive: true));

    test('starts at login, hidden or not, and stops', () async {
      expect(await autostart.read(), (atLogin: false, hidden: false));
      await autostart.write(atLogin: true, hidden: false);
      expect(autostart.file.path, '${home.path}/.config/autostart/app.miscord.miscord.desktop');
      expect(await autostart.file.readAsString(), contains('Exec="/opt/miscord/miscord"\n'));
      expect(await autostart.read(), (atLogin: true, hidden: false));
      await autostart.write(atLogin: true, hidden: true);
      expect(await autostart.file.readAsString(), contains('Exec="/opt/miscord/miscord" --hidden\n'));
      expect(await autostart.read(), (atLogin: true, hidden: true));
      await autostart.write(atLogin: false, hidden: true);
      expect(await autostart.file.exists(), isFalse);
    });

    test('an AppImage starts the image, not where it ran from', () async {
      final image = Autostart(
        environment: {'XDG_CONFIG_HOME': '${home.path}/cfg', 'APPIMAGE': '/home/me/Miscord.AppImage'},
        executable: '/tmp/.mount_x/miscord',
      );
      await image.write(atLogin: true, hidden: false);
      expect(image.file.path, '${home.path}/cfg/autostart/app.miscord.miscord.desktop');
      expect(await image.file.readAsString(), contains('Exec="/home/me/Miscord.AppImage"\n'));
    });

    test('a Flatpak is started by Flatpak, from the desktop\'s own autostart folder', () async {
      final flatpak = Autostart(
        environment: {
          'HOME': home.path,
          'XDG_CONFIG_HOME': '${home.path}/.var/app/app.miscord.miscord/config',
          'FLATPAK_ID': 'app.miscord.miscord',
        },
        executable: '/app/lib/miscord/bin/miscord',
      );
      await flatpak.write(atLogin: true, hidden: true);
      expect(flatpak.file.path, '${home.path}/.config/autostart/app.miscord.miscord.desktop');
      final entry = await flatpak.file.readAsString();
      expect(entry, contains('Exec=flatpak run app.miscord.miscord --hidden\n'));
      expect(entry, contains('X-Flatpak=app.miscord.miscord\n'));
      expect(await flatpak.read(), (atLogin: true, hidden: true));
    });

    test('one turned off in the desktop\'s settings is off', () async {
      await autostart.write(atLogin: true, hidden: false);
      await autostart.file.writeAsString('${await autostart.file.readAsString()}Hidden=true\n');
      expect((await autostart.read()).atLogin, isFalse);
    });
  });

  group('settings', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      closeToTray.value = true;
    });

    Future<void> pump(WidgetTester tester, Autostart autostart, ValueNotifier<bool> live) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: SettingsPage(
            title: 'Startup & tray',
            children: [TraySection(autostart: autostart, live: live)],
          ),
        ),
      );
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }

    SwitchListTile tile(WidgetTester tester, String title) =>
        tester.widget<SwitchListTile>(find.ancestor(of: find.text(title), matching: find.byType(SwitchListTile)));

    testWidgets('opening at login writes the entry, and starting in the tray waits for it', (tester) async {
      final autostart = _MemoryAutostart();
      await pump(tester, autostart, ValueNotifier(true));
      expect(tile(tester, 'Start in the tray').onChanged, isNull, reason: 'not opening at login');

      await tester.tap(find.text('Open Miscord when you log in'));
      await tester.pump();
      expect(autostart.state, (atLogin: true, hidden: false));
      await tester.tap(find.text('Start in the tray'));
      await tester.pump();
      expect(autostart.state, (atLogin: true, hidden: true));
      expect(find.textContaining('no system tray'), findsNothing);
    });

    testWidgets('closing to the tray is on, and says when there is no tray', (tester) async {
      final live = ValueNotifier(false);
      await pump(tester, _MemoryAutostart(), live);
      expect(tile(tester, 'Close to the tray').value, isTrue);
      expect(find.textContaining('no system tray'), findsOneWidget);

      await tester.tap(find.text('Close to the tray'));
      await tester.pump();
      expect(closeToTray.value, isFalse);
      live.value = true;
      await tester.pump();
      expect(find.textContaining('no system tray'), findsNothing);
    });
  });

  group('Windows', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('miscord/tray');

    test('the tray sends its icon, tooltip and menu state, and hears the menu', () async {
      final sent = <Map<Object?, Object?>>[];
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'show') sent.add(call.arguments as Map<Object?, Object?>);
        return true;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final dots = <bool>[];
      final told = <String>[];
      final tray = WindowsTray(
        icon: (size, {required dot}) async {
          dots.add(dot);
          return Uint8List(size * size * 4);
        },
        onBusy: (on) => told.add('busy $on'),
        onMute: (on) => told.add('mute $on'),
        onDeafen: (on) => told.add('deafen $on'),
      );
      await tray.start();
      expect(tray.live.value, isTrue);
      expect(sent.single['tooltip'], 'Miscord');
      expect(sent.single['size'], WindowsTray.size);
      expect((sent.single['rgba'] as Uint8List).length, WindowsTray.size * WindowsTray.size * 4);

      await tray.show(const TrayState(count: 2, busy: false, muted: true, deafened: false));
      expect(sent.last['tooltip'], 'Miscord: 2 unread mentions or messages');
      expect((sent.last['busy'], sent.last['muted'], sent.last['deafened']), (false, true, false));
      expect(dots, [false, true], reason: 'drawn again only when the dot comes or goes');
      await tray.show(const TrayState(count: 3, busy: true));
      expect(dots, [false, true]);
      expect(sent.last['muted'], isNull, reason: 'out of a call, not offered');

      Future<void> choose(String item, bool on) => messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(MethodCall('menu', {'item': item, 'on': on})),
        (_) {},
      );
      await choose('busy', false);
      await choose('mute', false);
      await choose('deafen', true);
      expect(told, ['busy false', 'mute false', 'deafen true']);
    });

    test('starting at login is a value under the Run key, launched hidden when asked', () async {
      final ran = <List<String>>[];
      String? value;
      Future<ProcessResult> reg(String program, List<String> args) async {
        expect(program, 'reg');
        ran.add(args);
        switch (args.first) {
          case 'add':
            value = args[args.indexOf('/d') + 1];
          case 'delete':
            value = null;
          case 'query':
            return ProcessResult(
              0,
              value == null ? 1 : 0,
              value == null ? '' : '\r\n${Autostart.runKey}\r\n    Miscord    REG_SZ    $value\r\n',
              '',
            );
        }
        return ProcessResult(0, 0, '', '');
      }

      final autostart = Autostart(windows: true, executable: r'C:\Miscord\miscord.exe', run: reg);
      expect(await autostart.read(), (atLogin: false, hidden: false));
      await autostart.write(atLogin: true, hidden: true);
      expect(value, r'"C:\Miscord\miscord.exe" --hidden');
      expect(ran.last.take(4), ['add', Autostart.runKey, '/v', 'Miscord']);
      expect(await autostart.read(), (atLogin: true, hidden: true));
      await autostart.write(atLogin: true, hidden: false);
      expect(await autostart.read(), (atLogin: true, hidden: false));
      await autostart.write(atLogin: false, hidden: false);
      expect(await autostart.read(), (atLogin: false, hidden: false));
    });
  });
}
