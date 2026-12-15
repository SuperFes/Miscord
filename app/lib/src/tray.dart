import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dbus/dbus.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'flatpak.dart';
import 'l10n.dart';

/// Miscord's window, as the runner keeps it (linux/runner/my_application.cc).
abstract final class AppWindow {
  static const _window = MethodChannel('miscord/window');

  static Future<T?> _call<T>(String method, [Object? args]) async {
    try {
      return await _window.invokeMethod<T>(method, args);
    } on MissingPluginException {
      // Tests and other runners.
      return null;
    } catch (e) {
      debugPrint('window $method: $e');
      return null;
    }
  }

  /// Shows it, raised; `token` is an XDG activation token, letting it take
  /// the focus on Wayland.
  static Future<void> show([String? token]) async {
    await _call<void>('show', token);
    // Back from the tray, Flutter's asked for a frame for the window's new
    // surface (linux/runner/my_application.cc), but may still count the app
    // as hidden, which draws nothing until it hears otherwise: a frame now,
    // and once the window's caught up.
    _redraw();
    Timer(const Duration(milliseconds: 150), _redraw);
  }

  static void _redraw() {
    try {
      WidgetsBinding.instance.scheduleForcedFrame();
    } catch (e) {
      debugPrint('window redraw: $e');
    }
  }

  static Future<void> hide() => _call<void>('hide');
  static Future<bool> visible() async => await _call<bool>('visible') ?? true;

  /// Quits, once [beforeQuit] has run.
  static Future<void> quit() async {
    await runBeforeQuit();
    await _call<void>('quit');
  }

  /// Done before Miscord quits, however it's quit (the tray, closing the
  /// window, the system shutting down): leaving a call, so the others see
  /// us go at once rather than when the server notices. Each has
  /// [quitGrace] at most.
  static final beforeQuit = <Future<void> Function()>{};

  /// How long quitting waits for each of [beforeQuit]. The runner gives up
  /// waiting a little after.
  static const quitGrace = Duration(seconds: 2);

  static Future<void> runBeforeQuit() => Future.wait([
    for (final done in beforeQuit.toList())
      Future.sync(done).timeout(quitGrace, onTimeout: () {}).catchError((Object e) => debugPrint('before quit: $e')),
  ]);

  /// Answers the runner, which asks before it quits on its own (the window
  /// closed, or the system shutting down).
  static void listen() {
    _window.setMethodCallHandler((call) async {
      if (call.method == 'quitting') await runBeforeQuit();
      if (call.method == 'thumbButton' && call.arguments is int) onThumbButton?.call(call.arguments as int);
      return null;
    });
  }

  /// A button under the taskbar's preview was pressed (Windows): its
  /// place, as [TaskbarButtons] put them.
  static ValueChanged<int>? onThumbButton;

  /// Closing it hides it, rather than quitting.
  static Future<void> closeToTray(bool on) => _call<void>('setCloseToTray', on);

  /// Launched with `--hidden`, and not shown since.
  static Future<bool> startedHidden() async => await _call<bool>('startedHidden') ?? false;
}

/// One size of the tray's icon: ARGB32, in network byte order.
typedef TrayPixmap = ({int width, int height, Uint8List argb});

/// The sizes the tray's host picks from.
const traySizes = [22, 32, 44, 64];

/// [png] at each of [traySizes], with a red dot in the corner when
/// `dot`, as Discord's: something wants us.
Future<List<TrayPixmap>> trayPixmaps(Uint8List png, {required bool dot}) async {
  final codec = await ui.instantiateImageCodec(png);
  final source = (await codec.getNextFrame()).image;
  final out = <TrayPixmap>[];
  for (final size in traySizes) {
    final rgba = await _trayRgba(source, size, dot: dot);
    final argb = Uint8List(rgba.length);
    for (var i = 0; i < rgba.length; i += 4) {
      argb[i] = rgba[i + 3];
      argb[i + 1] = rgba[i];
      argb[i + 2] = rgba[i + 1];
      argb[i + 3] = rgba[i + 2];
    }
    out.add((width: size, height: size, argb: argb));
  }
  source.dispose();
  return out;
}

/// [png] at [size], RGBA, with the dot when `dot`: the Windows tray's icon.
Future<Uint8List> trayRgba(Uint8List png, int size, {required bool dot}) async {
  final codec = await ui.instantiateImageCodec(png);
  final source = (await codec.getNextFrame()).image;
  try {
    return await _trayRgba(source, size, dot: dot);
  } finally {
    source.dispose();
  }
}

Future<Uint8List> _trayRgba(ui.Image source, int size, {required bool dot}) async {
  {
    final s = size.toDouble();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final whole = Rect.fromLTWH(0, 0, s, s);
    canvas.saveLayer(whole, Paint());
    canvas.drawImageRect(
      source,
      Rect.fromLTWH(0, 0, source.width.toDouble(), source.height.toDouble()),
      whole,
      Paint()..filterQuality = FilterQuality.high,
    );
    if (dot) {
      final r = s * 0.22;
      final centre = Offset(s - r, s - r);
      // A gap around the dot, cut out of the icon.
      canvas.drawCircle(centre, r + s * 0.07, Paint()..blendMode = BlendMode.clear);
      canvas.drawCircle(centre, r, Paint()..color = const Color(0xFFF23F43));
    }
    canvas.restore();
    final image = await recorder.endRecording().toImage(size, size);
    final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!.buffer.asUint8List();
    image.dispose();
    return rgba;
  }
}

/// What the tray shows and offers.
@immutable
class TrayState {
  const TrayState({this.count = 0, this.busy, this.muted, this.deafened});

  /// What wants us, as the launcher's badge counts it (badgeCount).
  final int count;

  /// Do Not Disturb, while signed in; null otherwise, and it's not offered.
  final bool? busy;

  /// Our microphone and sound in a call, as Discord's tray offers them;
  /// null outside one.
  final bool? muted;
  final bool? deafened;

  String get tooltip => switch (count) {
    0 => '',
    1 => '1 unread mention or message',
    final n => '$n unread mentions or messages',
  };
}

/// Miscord's icon in a tray, wherever it is.
abstract interface class TrayItem {
  /// Shown in a tray.
  ValueListenable<bool> get live;

  Future<void> start();

  /// Shows `state`.
  Future<void> show(TrayState state);

  /// Draws the icon again: the panel went light or dark.
  Future<void> redraw();
}

/// Miscord in Windows' notification area: the runner's icon and menu
/// (windows/runner/tray_icon.cpp), told what to show over "miscord/tray".
class WindowsTray implements TrayItem {
  WindowsTray({
    required this.icon,
    required this.onBusy,
    this.onMute,
    this.onDeafen,
    this.channel = const MethodChannel('miscord/tray'),
  });

  /// The icon's pixels at a size, for a dot or none.
  final Future<Uint8List?> Function(int size, {required bool dot}) icon;
  final void Function(bool busy) onBusy;
  final void Function(bool muted)? onMute;
  final void Function(bool deafened)? onDeafen;

  /// The runner's side; a test's own in tests.
  final MethodChannel channel;

  /// Drawn big enough for a taskbar at 200%; Windows scales it down.
  static const size = 32;

  @override
  final ValueNotifier<bool> live = ValueNotifier(false);

  TrayState _state = const TrayState();
  Uint8List? _pixels;
  bool? _dotShown;

  @override
  Future<void> start() async {
    channel.setMethodCallHandler((call) async {
      if (call.method != 'menu') return;
      final args = (call.arguments as Map).cast<String, Object?>();
      final on = args['on'] == true;
      switch (args['item']) {
        case 'busy':
          onBusy(on);
        case 'mute':
          onMute?.call(on);
        case 'deafen':
          onDeafen?.call(on);
      }
    });
    await _send();
  }

  Future<void> _send() async {
    final dot = _state.count > 0;
    if (dot != _dotShown || _pixels == null) {
      _pixels = await icon(size, dot: dot);
      _dotShown = dot;
    }
    final pixels = _pixels;
    if (pixels == null) return;
    final tip = _state.tooltip;
    try {
      final shown = await channel.invokeMethod<bool>('show', {
        'rgba': pixels,
        'size': size,
        'tooltip': tip.isEmpty ? words.miscord : 'Miscord: $tip',
        'busy': _state.busy,
        'muted': _state.muted,
        'deafened': _state.deafened,
      });
      live.value = shown ?? false;
    } on MissingPluginException {
      live.value = false;
    } on PlatformException catch (e) {
      debugPrint('system tray: $e');
      live.value = false;
    }
  }

  @override
  Future<void> show(TrayState state) async {
    _state = state;
    await _send();
  }

  @override
  Future<void> redraw() async {
    _dotShown = null;
    await _send();
  }
}

/// Miscord in the system tray, as a [StatusNotifierItem]: Plasma, most
/// other panels, and GNOME with the AppIndicator extension show them. It
/// says what wants us, and its menu opens Miscord, sets Do Not Disturb,
/// mutes and deafens in a call, or quits. [live] says whether a tray is showing it.
///
/// [StatusNotifierItem]: https://www.freedesktop.org/wiki/Specifications/StatusNotifierItem/
class StatusNotifierTray implements TrayItem {
  StatusNotifierTray({
    required this.bus,
    required this.icon,
    required this.onOpen,
    required this.onQuit,
    required this.onBusy,
    this.onMute,
    this.onDeafen,
    int? processId,
    bool? sandboxed,
  }) : _name = 'org.kde.StatusNotifierItem-${processId ?? pid}-1',
       _sandboxed = sandboxed ?? inFlatpak;

  static const watcherName = 'org.kde.StatusNotifierWatcher';
  static const watcherPath = '/StatusNotifierWatcher';
  static const itemPath = '/StatusNotifierItem';
  static const menuPath = '/MenuBar';

  final DBusClient bus;

  /// The icon's sizes, for a dot or none, and a light or dark panel.
  final Future<List<TrayPixmap>> Function({required bool dot}) icon;

  /// Shows the window, with an activation token when the host gave one.
  final void Function(String? token) onOpen;
  final VoidCallback onQuit;
  final void Function(bool busy) onBusy;

  /// Mute or Deafen chosen from the menu during a call.
  final void Function(bool muted)? onMute;
  final void Function(bool deafened)? onDeafen;

  final String _name;

  /// In a Flatpak, which lets Miscord take only its own names on the bus
  /// (and whose process IDs other sandboxes share), the tray is told the
  /// connection's own name instead, as the specification allows.
  final bool _sandboxed;
  late final _item = _Item(this);
  late final _menu = _Menu(this);
  StreamSubscription<DBusNameOwnerChangedEvent>? _owners;

  /// Shown in a tray.
  @override
  final ValueNotifier<bool> live = ValueNotifier(false);

  TrayState _state = const TrayState();
  TrayState get state => _state;
  List<TrayPixmap> _pixmaps = const [];
  bool? _dotShown;

  /// The token the host gave for the next activation (Wayland).
  String? _token;

  @override
  Future<void> start() async {
    await _setIcon();
    await bus.registerObject(_item);
    await bus.registerObject(_menu);
    if (!_sandboxed) await bus.requestName(_name, flags: {DBusRequestNameFlag.doNotQueue});
    // The panel can restart, or come after us.
    _owners = bus.nameOwnerChanged.where((e) => e.name == watcherName).listen((e) {
      if (e.newOwner == null) {
        live.value = false;
      } else {
        unawaited(_register());
      }
    });
    await _register();
  }

  Future<void> _register() async {
    try {
      final watcher = DBusRemoteObject(bus, name: watcherName, path: DBusObjectPath(watcherPath));
      await watcher.callMethod(watcherName, 'RegisterStatusNotifierItem', [
        DBusString(_sandboxed ? bus.uniqueName : _name),
      ], replySignature: DBusSignature(''));
      final host = await watcher.getProperty(
        watcherName,
        'IsStatusNotifierHostRegistered',
        signature: DBusSignature('b'),
      );
      live.value = host.asBoolean();
    } catch (e) {
      // No tray: GNOME without the AppIndicator extension, and others.
      debugPrint('system tray: $e');
      live.value = false;
    }
  }

  Future<void> _setIcon() async {
    final dot = _state.count > 0;
    if (dot == _dotShown) return;
    _dotShown = dot;
    _pixmaps = await icon(dot: dot);
  }

  @override
  Future<void> show(TrayState state) async {
    final before = _state;
    _state = state;
    if (before.count != state.count) {
      await _setIcon();
      await _item.changed('NewIcon');
      await _item.changed('NewToolTip');
    }
    if (before.busy != state.busy || before.muted != state.muted || before.deafened != state.deafened) {
      await _menu.update();
    }
  }

  @override
  Future<void> redraw() async {
    _dotShown = null;
    await _setIcon();
    await _item.changed('NewIcon');
  }

  Future<void> dispose() async {
    await _owners?.cancel();
    live.dispose();
    await bus.unregisterObject(_item);
    await bus.unregisterObject(_menu);
    await bus.releaseName(_name);
  }

  void _open() {
    final token = _token;
    _token = null;
    onOpen(token);
  }
}

class _Item extends DBusObject {
  _Item(this.tray) : super(DBusObjectPath(StatusNotifierTray.itemPath));

  final StatusNotifierTray tray;
  static const _interface = 'org.kde.StatusNotifierItem';

  Future<void> changed(String signal) => emitSignal(_interface, signal);

  DBusValue get _pixmaps => DBusArray(DBusSignature('(iiay)'), [
    for (final p in tray._pixmaps) DBusStruct([DBusInt32(p.width), DBusInt32(p.height), DBusArray.byte(p.argb)]),
  ]);

  Map<String, DBusValue> get _properties => {
    'Category': const DBusString('Communications'),
    'Id': const DBusString('app.miscord.miscord'),
    'Title': const DBusString('Miscord'),
    'Status': const DBusString('Active'),
    'WindowId': const DBusInt32(0),
    'IconName': const DBusString(''),
    'IconPixmap': _pixmaps,
    'OverlayIconName': const DBusString(''),
    'AttentionIconName': const DBusString(''),
    'ToolTip': DBusStruct([
      const DBusString(''),
      DBusArray(DBusSignature('(iiay)')),
      const DBusString('Miscord'),
      DBusString(tray._state.tooltip),
    ]),
    'ItemIsMenu': const DBusBoolean(false),
    'Menu': DBusObjectPath(StatusNotifierTray.menuPath),
  };

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface != _interface) return DBusMethodErrorResponse.unknownInterface();
    switch (call.name) {
      case 'Activate' || 'SecondaryActivate':
        tray._open();
      case 'ProvideXdgActivationToken' when call.values.isNotEmpty:
        tray._token = call.values.first.asString();
      case 'ContextMenu' || 'Scroll':
        // The host shows the menu itself, from Menu.
        break;
      default:
        return DBusMethodErrorResponse.unknownMethod();
    }
    return DBusMethodSuccessResponse();
  }

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    final value = interface == _interface ? _properties[name] : null;
    if (value == null) return DBusMethodErrorResponse.unknownProperty();
    return DBusGetPropertyResponse(value);
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async =>
      DBusGetAllPropertiesResponse(interface == _interface ? _properties : {});
}

/// The tray's menu, over com.canonical.dbusmenu.
class _Menu extends DBusObject {
  _Menu(this.tray) : super(DBusObjectPath(StatusNotifierTray.menuPath));

  final StatusNotifierTray tray;
  static const _interface = 'com.canonical.dbusmenu';
  static const open = 1, busy = 2, separator = 3, quit = 4, callSeparator = 5, mute = 6, deafen = 7;

  var _revision = 1;

  Future<void> update() async {
    _revision++;
    await emitSignal(_interface, 'LayoutUpdated', [DBusUint32(_revision), const DBusInt32(0)]);
  }

  Map<int, Map<String, DBusValue>> get _items => {
    open: {'label': DBusString(words.openMiscord)},
    if (tray._state.busy case final on?)
      busy: {
        'label': DBusString(words.doNotDisturb),
        'toggle-type': const DBusString('checkmark'),
        'toggle-state': DBusInt32(on ? 1 : 0),
      },
    if (tray._state.muted != null || tray._state.deafened != null)
      callSeparator: {'type': const DBusString('separator')},
    if (tray._state.muted case final on?)
      mute: {
        'label': const DBusString('Mute'),
        'toggle-type': const DBusString('checkmark'),
        'toggle-state': DBusInt32(on ? 1 : 0),
      },
    if (tray._state.deafened case final on?)
      deafen: {
        'label': const DBusString('Deafen'),
        'toggle-type': const DBusString('checkmark'),
        'toggle-state': DBusInt32(on ? 1 : 0),
      },
    separator: {'type': const DBusString('separator')},
    quit: {'label': DBusString(words.quitMiscord)},
  };

  DBusStruct _layout(int id, Map<String, DBusValue> props, List<DBusValue> children) =>
      DBusStruct([DBusInt32(id), DBusDict.stringVariant(props), DBusArray(DBusSignature('v'), children)]);

  DBusStruct get _root => _layout(
    0,
    {'children-display': const DBusString('submenu')},
    [for (final MapEntry(:key, :value) in _items.entries) DBusVariant(_layout(key, value, []))],
  );

  Map<String, DBusValue>? _props(int id) => id == 0 ? {'children-display': const DBusString('submenu')} : _items[id];

  void _event(int id, String event) {
    if (event != 'clicked') return;
    switch (id) {
      case open:
        tray._open();
      case busy:
        if (tray._state.busy case final on?) tray.onBusy(!on);
      case mute:
        if (tray._state.muted case final on?) tray.onMute?.call(!on);
      case deafen:
        if (tray._state.deafened case final on?) tray.onDeafen?.call(!on);
      case quit:
        tray.onQuit();
    }
  }

  @override
  Future<DBusMethodResponse> handleMethodCall(DBusMethodCall call) async {
    if (call.interface != _interface) return DBusMethodErrorResponse.unknownInterface();
    final v = call.values;
    switch (call.name) {
      case 'GetLayout':
        return DBusMethodSuccessResponse([DBusUint32(_revision), _root]);
      case 'GetGroupProperties':
        final ids = v.first.asInt32Array();
        return DBusMethodSuccessResponse([
          DBusArray(DBusSignature('(ia{sv})'), [
            for (final id in ids.isEmpty ? [0, ..._items.keys] : ids)
              if (_props(id) case final props?) DBusStruct([DBusInt32(id), DBusDict.stringVariant(props)]),
          ]),
        ]);
      case 'GetProperty':
        final value = _props(v[0].asInt32())?[v[1].asString()];
        if (value == null) return DBusMethodErrorResponse.invalidArgs();
        return DBusMethodSuccessResponse([DBusVariant(value)]);
      case 'Event':
        _event(v[0].asInt32(), v[1].asString());
        return DBusMethodSuccessResponse();
      case 'EventGroup':
        for (final e in v.first.asArray()) {
          final fields = e.asStruct();
          _event(fields[0].asInt32(), fields[1].asString());
        }
        return DBusMethodSuccessResponse([DBusArray.int32([])]);
      case 'AboutToShow':
        return DBusMethodSuccessResponse([const DBusBoolean(false)]);
      case 'AboutToShowGroup':
        return DBusMethodSuccessResponse([DBusArray.int32([]), DBusArray.int32([])]);
      default:
        return DBusMethodErrorResponse.unknownMethod();
    }
  }

  Map<String, DBusValue> get _properties => {
    'Version': const DBusUint32(3),
    'TextDirection': const DBusString('ltr'),
    'Status': const DBusString('normal'),
    'IconThemePath': DBusArray.string([]),
  };

  @override
  Future<DBusMethodResponse> getProperty(String interface, String name) async {
    final value = interface == _interface ? _properties[name] : null;
    if (value == null) return DBusMethodErrorResponse.unknownProperty();
    return DBusGetPropertyResponse(value);
  }

  @override
  Future<DBusMethodResponse> getAllProperties(String interface) async =>
      DBusGetAllPropertiesResponse(interface == _interface ? _properties : {});
}

/// Runs a program and gives back what it did; a test's own in tests.
typedef RunProcess = Future<ProcessResult> Function(String program, List<String> arguments);

/// Starting Miscord at login, launching it `--hidden` when it should start
/// in the tray: on Linux an XDG autostart entry, in `~/.config/autostart`;
/// on Windows a value under the user's Run key, as Discord's.
class Autostart {
  Autostart({Map<String, String>? environment, String? executable, bool? windows, RunProcess? run})
    : _env = environment ?? Platform.environment,
      _executable = executable ?? Platform.resolvedExecutable,
      _windows = windows ?? Platform.isWindows,
      _run = run ?? Process.run;

  final Map<String, String> _env;
  final String _executable;
  final bool _windows;
  final RunProcess _run;

  /// The Run key and the value that's ours in it.
  static const runKey = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
  static const runValue = 'Miscord';

  /// Marks the entry as ours.
  static const marker = 'X-Miscord-Autostart';

  /// In a Flatpak, the desktop's own folder (which it may write to), not
  /// the sandbox's config, where XDG_CONFIG_HOME points.
  String get _configHome => (isFlatpak(_env) ? null : _env['XDG_CONFIG_HOME']) ?? '${_env['HOME']}/.config';
  File get file => File('$_configHome/autostart/app.miscord.miscord.desktop');

  /// Whether it starts at login, and hidden.
  Future<({bool atLogin, bool hidden})> read() async {
    if (_windows) {
      final found = await _run('reg', ['query', runKey, '/v', runValue]);
      if (found.exitCode != 0) return (atLogin: false, hidden: false);
      final line = '${found.stdout}'.split('\n').firstWhere((l) => l.contains(runValue), orElse: () => '');
      return (atLogin: line.isNotEmpty, hidden: line.contains(' --hidden'));
    }
    if (!await file.exists()) return (atLogin: false, hidden: false);
    final text = await file.readAsString();
    final exec = text.split('\n').firstWhere((l) => l.startsWith('Exec='), orElse: () => '');
    final on = !text.contains('\nHidden=true') && !text.contains('\nX-GNOME-Autostart-enabled=false');
    return (atLogin: on, hidden: exec.contains(' --hidden'));
  }

  Future<void> write({required bool atLogin, required bool hidden}) async {
    if (_windows) return _writeWindows(atLogin: atLogin, hidden: hidden);
    if (!atLogin) {
      if (await file.exists()) await file.delete();
      return;
    }
    // An AppImage runs from a new place each time; the image stays put. A
    // Flatpak is started by Flatpak.
    final flatpak = _env['FLATPAK_ID'];
    final exec = flatpak != null ? 'flatpak run $flatpak' : '"${_env['APPIMAGE'] ?? _executable}"';
    await file.parent.create(recursive: true);
    await file.writeAsString(
      '[Desktop Entry]\n'
      'Type=Application\n'
      'Name=Miscord\n'
      'Comment=Chat on Matrix with Discord-style servers\n'
      'Exec=$exec${hidden ? ' --hidden' : ''}\n'
      '${flatpak != null ? 'X-Flatpak=$flatpak\n' : ''}'
      'Icon=app.miscord.miscord\n'
      'Terminal=false\n'
      'X-GNOME-Autostart-enabled=true\n'
      '$marker=true\n',
    );
  }

  Future<void> _writeWindows({required bool atLogin, required bool hidden}) async {
    if (!atLogin) {
      // Gone already is as good.
      await _run('reg', ['delete', runKey, '/v', runValue, '/f']);
      return;
    }
    final command = '"$_executable"${hidden ? ' --hidden' : ''}';
    final done = await _run('reg', ['add', runKey, '/v', runValue, '/t', 'REG_SZ', '/d', command, '/f']);
    if (done.exitCode != 0) throw ProcessException('reg', const [], '${done.stderr}'.trim(), done.exitCode);
  }
}

/// Closing the window leaves Miscord in the tray, when there is one; on
/// unless turned off, as Discord's "Minimize to tray".
final closeToTray = ValueNotifier(true);
const _closeToTrayKey = 'tray.closeToTray';

Future<void> loadTraySettings() async {
  try {
    closeToTray.value = (await SharedPreferences.getInstance()).getBool(_closeToTrayKey) ?? true;
  } catch (e) {
    debugPrint('tray settings: $e');
  }
}

Future<void> setCloseToTray(bool on) async {
  closeToTray.value = on;
  try {
    await (await SharedPreferences.getInstance()).setBool(_closeToTrayKey, on);
  } catch (e) {
    debugPrint('tray settings: $e');
  }
}

/// Miscord's tray on Linux and Windows, for the app to tell what to show,
/// and the window the tray hides and shows. None elsewhere, or until started.
class Tray with WidgetsBindingObserver {
  Tray._(this._item);

  static Tray? instance;

  final TrayItem _item;

  /// Shown in a tray.
  ValueListenable<bool> get live => _item.live;

  /// Do Not Disturb chosen from the tray's menu; set while signed in.
  void Function(bool busy)? onBusy;

  /// Mute and Deafen chosen from the tray's menu during a call.
  void Function(bool muted)? onMute;
  void Function(bool deafened)? onDeafen;

  /// Starts the tray, and shows the window where Miscord started hidden
  /// with no tray to come back from.
  static Future<void> start() async {
    if (Platform.isWindows) return _startWindows();
    if (!Platform.isLinux) return;
    await loadTraySettings();
    DBusClient bus;
    try {
      bus = DBusClient.session();
    } catch (e) {
      debugPrint('system tray: $e');
      await AppWindow.show();
      return;
    }
    late final Tray tray;
    final item = StatusNotifierTray(
      bus: bus,
      icon: ({required dot}) => _icon(dot: dot),
      onOpen: AppWindow.show,
      onQuit: AppWindow.quit,
      onBusy: (busy) => tray.onBusy?.call(busy),
      onMute: (muted) => tray.onMute?.call(muted),
      onDeafen: (deafened) => tray.onDeafen?.call(deafened),
    );
    tray = Tray._(item);
    instance = tray;
    WidgetsBinding.instance.addObserver(tray);
    item.live.addListener(tray._apply);
    closeToTray.addListener(tray._apply);
    try {
      await item.start();
    } catch (e) {
      debugPrint('system tray: $e');
    }
    await tray._apply();
  }

  static Future<void> _startWindows() async {
    await loadTraySettings();
    late final Tray tray;
    final item = WindowsTray(
      icon: (size, {required dot}) async {
        final file = _iconFile();
        try {
          return await trayRgba(await file.readAsBytes(), size, dot: dot);
        } catch (e) {
          debugPrint('tray icon: $e');
          return null;
        }
      },
      onBusy: (busy) => tray.onBusy?.call(busy),
      onMute: (muted) => tray.onMute?.call(muted),
      onDeafen: (deafened) => tray.onDeafen?.call(deafened),
    );
    tray = Tray._(item);
    instance = tray;
    WidgetsBinding.instance.addObserver(tray);
    item.live.addListener(tray._apply);
    closeToTray.addListener(tray._apply);
    await item.start();
    await tray._apply();
  }

  /// Hidden only while a tray can bring it back.
  Future<void> _apply() async {
    final live = _item.live.value;
    await AppWindow.closeToTray(live && closeToTray.value);
    if (!live && await AppWindow.startedHidden()) await AppWindow.show();
  }

  /// White on a dark panel, black on a light one.
  static File _iconFile() {
    final dark = WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;
    final dir = File(Platform.resolvedExecutable).parent.path;
    return File('$dir/data/icons/${dark ? 'task-dark' : 'task-light'}.png');
  }

  static Future<List<TrayPixmap>> _icon({required bool dot}) async {
    final file = _iconFile();
    try {
      return await trayPixmaps(await file.readAsBytes(), dot: dot);
    } catch (e) {
      debugPrint('tray icon: $e');
      return const [];
    }
  }

  @override
  void didChangePlatformBrightness() => unawaited(_item.redraw());

  /// Shows `state`: what wants us, Do Not Disturb, and mute and deafen in a call.
  void show(TrayState state) => unawaited(_item.show(state));
}
