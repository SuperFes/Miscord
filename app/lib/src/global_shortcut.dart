import 'dart:async';
import 'dart:math';

import 'package:dbus/dbus.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n.dart';

/// A shortcut that works while Miscord isn't focused, for push-to-talk: the
/// desktop asks which keys, and says when they go down and up.
abstract interface class GlobalShortcut implements Listenable {
  /// The keys the desktop has for it, as it describes them ("Ctrl+`"); null
  /// before it's bound or when none are set.
  String? get trigger;

  /// Why there's none: no desktop support, or binding failed.
  String? get error;

  /// The desktop can open its own dialog to change the keys.
  bool get configurable;

  /// Starts listening, calling [onTalk] as the keys go down and up.
  Future<void> bind(ValueChanged<bool> onTalk);

  /// Stops listening.
  Future<void> unbind();

  /// Opens the desktop's dialog for the keys.
  Future<void> configure();

  /// Unbinds and lets go of the desktop.
  void dispose();
}

const _desktop = 'org.freedesktop.portal.Desktop';
const _shortcuts = 'org.freedesktop.portal.GlobalShortcuts';
const _id = 'push-to-talk';

/// The XDG desktop portal's GlobalShortcuts (KDE Plasma, GNOME 48 and
/// later, Hyprland).
class PortalGlobalShortcut extends ChangeNotifier implements GlobalShortcut {
  PortalGlobalShortcut({this.appId = 'app.miscord.miscord'});

  /// The desktop file the portal knows Miscord by.
  final String appId;

  DBusClient? _bus;
  DBusRemoteObject? _portal;
  DBusObjectPath? _session;
  final List<StreamSubscription<DBusSignal>> _subs = [];

  /// Every portal Request's answer, listened to before asking anything so
  /// none is missed.
  final _responses = StreamController<DBusSignal>.broadcast();
  StreamSubscription<DBusSignal>? _responsesSub;
  ValueChanged<bool>? _onTalk;
  int _version = 0;
  final _random = Random();

  /// Binding or unbinding, one at a time.
  Future<void> _busy = Future.value();

  /// Unbinding goes on after dispose, with nobody left to tell.
  bool _disposed = false;

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  String? trigger;

  @override
  String? error;

  @override
  bool get configurable => _session != null && _version >= 2;

  @override
  Future<void> bind(ValueChanged<bool> onTalk) {
    _onTalk = onTalk;
    return _busy = _busy.then((_) => _bind()).catchError((Object e) {
      error = words.yourDesktopDoesntOfferGlobalShortcuts;
      debugPrint('global shortcut: $e');
      _changed();
    });
  }

  @override
  Future<void> unbind() {
    _onTalk = null;
    return _busy = _busy.then((_) => _close()).catchError((Object e) => debugPrint('global shortcut: $e'));
  }

  Future<void> _bind() async {
    if (_session != null) return;
    final bus = _bus ??= DBusClient.session();
    final portal = _portal ??= DBusRemoteObject(
      bus,
      name: _desktop,
      path: DBusObjectPath('/org/freedesktop/portal/desktop'),
    );
    // Outside Flatpak the portal knows apps by what they register as,
    // before anything else on the connection. Older portals don't have it.
    try {
      await bus.callMethod(
        destination: _desktop,
        path: DBusObjectPath('/org/freedesktop/portal/desktop'),
        interface: 'org.freedesktop.host.portal.Registry',
        name: 'Register',
        values: [DBusString(appId), DBusDict.stringVariant({})],
      );
    } catch (_) {}
    _responsesSub ??= DBusSignalStream(
      bus,
      sender: _desktop,
      interface: 'org.freedesktop.portal.Request',
      name: 'Response',
    ).listen(_responses.add);
    // A round trip, so the bus has that match before the first request.
    _version = (await portal.getProperty(_shortcuts, 'version', signature: DBusSignature('u'))).asUint32();

    final created = await _request(
      bus,
      (token) => portal.callMethod(_shortcuts, 'CreateSession', [
        DBusDict.stringVariant({
          'handle_token': DBusString(token),
          'session_handle_token': DBusString('miscord${_token()}'),
        }),
      ], replySignature: DBusSignature('o')),
    );
    final session = DBusObjectPath(created['session_handle']!.asString());
    _session = session;

    for (final (name, down) in [('Activated', true), ('Deactivated', false)]) {
      _subs.add(
        DBusSignalStream(bus, sender: _desktop, interface: _shortcuts, name: name).listen((signal) {
          if (signal.values[0] == session && signal.values[1].asString() == _id) _onTalk?.call(down);
        }),
      );
    }
    _subs.add(
      DBusSignalStream(bus, sender: _desktop, interface: _shortcuts, name: 'ShortcutsChanged').listen((signal) {
        if (signal.values[0] != session) return;
        _read(signal.values[1]);
        _changed();
      }),
    );

    final bound = await _request(
      bus,
      (token) => portal.callMethod(_shortcuts, 'BindShortcuts', [
        session,
        DBusArray(DBusSignature('(sa{sv})'), [
          DBusStruct([
            const DBusString(_id),
            DBusDict.stringVariant({'description': DBusString(words.pushToTalk)}),
          ]),
        ]),
        const DBusString(''),
        DBusDict.stringVariant({'handle_token': DBusString(token)}),
      ], replySignature: DBusSignature('o')),
    );
    if (bound['shortcuts'] case final shortcuts?) _read(shortcuts);
    error = null;
    _changed();
  }

  /// Takes the trigger out of a list of shortcuts, `a(sa{sv})`.
  void _read(DBusValue shortcuts) {
    for (final shortcut in shortcuts.asArray()) {
      final [id, properties] = shortcut.asStruct();
      if (id.asString() != _id) continue;
      final description = properties.asStringVariantDict()['trigger_description']?.asString();
      trigger = description == null || description.isEmpty ? null : description;
    }
  }

  Future<void> _close() async {
    for (final sub in _subs) {
      await sub.cancel();
    }
    _subs.clear();
    final session = _session;
    _session = null;
    trigger = null;
    if (session != null && _bus != null) {
      await DBusRemoteObject(
        _bus!,
        name: _desktop,
        path: session,
      ).callMethod('org.freedesktop.portal.Session', 'Close', [], replySignature: DBusSignature(''));
    }
    _changed();
  }

  @override
  Future<void> configure() async {
    final (bus, portal, session) = (_bus, _portal, _session);
    if (bus == null || portal == null || session == null || _version < 2) return;
    try {
      await portal.callMethod(_shortcuts, 'ConfigureShortcuts', [
        session,
        const DBusString(''),
        DBusDict.stringVariant({}),
      ], replySignature: DBusSignature(''));
    } catch (e) {
      debugPrint('global shortcut: $e');
    }
  }

  String _token() => _random.nextInt(1 << 31).toRadixString(36);

  /// Calls a portal method that answers through a Request object, and
  /// waits for the answer's results.
  Future<Map<String, DBusValue>> _request(
    DBusClient bus,
    Future<DBusMethodSuccessResponse> Function(String token) call,
  ) async {
    final token = 'miscord${_token()}';
    // The Request's path is known before the call, so its answer can't be
    // missed: the sender's name without the colon, dots made underscores.
    final sender = bus.uniqueName.substring(1).replaceAll('.', '_');
    final path = DBusObjectPath('/org/freedesktop/portal/desktop/request/$sender/$token');
    final answer = _responses.stream.firstWhere((signal) => signal.path == path);
    await call(token);
    final response = await answer.timeout(const Duration(minutes: 2));
    final code = response.values[0].asUint32();
    if (code != 0) throw StateError(code == 1 ? 'cancelled' : 'refused');
    return response.values[1].asStringVariantDict();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(
      unbind().whenComplete(() async {
        await _responsesSub?.cancel();
        await _responses.close();
        await _bus?.close();
      }),
    );
    super.dispose();
  }
}
