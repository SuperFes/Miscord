import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'rust/api/desktop.dart';

/// Miscord on the desktop: our own API for scripts and shortcuts, and the
/// desktop's goings-on followed. Linux and Windows.
bool get desktopSupported => Platform.isLinux || Platform.isWindows;

/// A setting of this device's, kept as it's changed.
class DevicePref<T> extends ValueNotifier<T> {
  DevicePref(this.key, super.value, {required this.read, required this.write});

  final String key;
  final T? Function(SharedPreferences prefs, String key) read;
  final Future<void> Function(SharedPreferences prefs, String key, T value) write;

  Future<void> load(SharedPreferences prefs) async {
    try {
      if (read(prefs, key) case final saved?) value = saved;
    } catch (e) {
      debugPrint('$key: $e');
    }
  }

  Future<void> set(T next) async {
    value = next;
    try {
      await write(await SharedPreferences.getInstance(), key, next);
    } catch (e) {
      debugPrint('$key: $e');
    }
  }
}

DevicePref<bool> _flag(String key, bool on) =>
    DevicePref(key, on, read: (p, k) => p.getBool(k), write: (p, k, v) => p.setBool(k, v));

/// Settings → Desktop.
abstract final class DesktopPrefs {
  /// Programs here may use our API (`miscord-ctl`, D-Bus, the pipe).
  static final api = _flag('desktop.api', true);

  static Future<void>? _loaded;

  /// Reads them once.
  static Future<void> load() => _loaded ??= () async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final pref in [api]) {
        await pref.load(prefs);
      }
    } catch (e) {
      debugPrint('desktop settings: $e');
    }
  }();
}

/// What a home screen does with what the API asks, as its own controls
/// would.
abstract interface class DesktopControls {
  void mute(bool? on);
  void deafen(bool? on);
  void talk(bool on);
  void leave();
  void status(String status);
  void playing(String? name, String? details);
  void open(String room);
  void call(String room);
  void show();
}

/// The API, while a home screen is up and it's on: what's asked goes to
/// [controls], and [tell] says how things stand.
class DesktopApi {
  DesktopApi(this.controls, {this.backend = const RustDesktopBackend()}) {
    DesktopPrefs.api.addListener(_onOff);
    unawaited(DesktopPrefs.load().then((_) => _onOff()));
  }

  final DesktopControls controls;
  final DesktopBackend backend;
  StreamSubscription<DesktopCommand>? _sub;
  DesktopState? _told;
  bool _disposed = false;

  void _onOff() {
    if (_disposed) return;
    final on = DesktopPrefs.api.value;
    if (on && _sub == null) {
      try {
        _sub = backend.start().listen(answer, onError: (Object e) => debugPrint('desktop api: $e'));
      } catch (e) {
        // Without the core, as in tests.
        debugPrint('desktop api: $e');
        return;
      }
      if (_told case final told?) backend.setState(told);
    } else if (!on && _sub != null) {
      unawaited(_sub?.cancel());
      _sub = null;
      backend.stop();
    }
  }

  /// Does what was asked.
  @visibleForTesting
  void answer(DesktopCommand c) {
    switch (c) {
      case DesktopCommand_Mute(:final on_):
        controls.mute(on_);
      case DesktopCommand_Deafen(:final on_):
        controls.deafen(on_);
      case DesktopCommand_Talk(:final on_):
        controls.talk(on_);
      case DesktopCommand_Leave():
        controls.leave();
      case DesktopCommand_Status(:final status):
        controls.status(status);
      case DesktopCommand_Playing(:final name, :final details):
        controls.playing(name, details);
      case DesktopCommand_StopPlaying():
        controls.playing(null, null);
      case DesktopCommand_Open(:final room):
        controls.open(room);
      case DesktopCommand_Call(:final room):
        controls.call(room);
      case DesktopCommand_Show():
        controls.show();
    }
  }

  /// How things stand now.
  void tell(DesktopState state) {
    if (state == _told) return;
    _told = state;
    if (_sub != null) backend.setState(state);
  }

  /// Something that happened: a mention, a DM, a ring.
  void event(String kind, Map<String, String> details) {
    if (_sub == null) return;
    backend.tell(kind, details);
  }

  void dispose() {
    _disposed = true;
    DesktopPrefs.api.removeListener(_onOff);
    if (_sub != null) {
      unawaited(_sub?.cancel());
      _sub = null;
      backend.stop();
    }
  }
}

/// The core's side of the API; a fake in tests.
abstract interface class DesktopBackend {
  Stream<DesktopCommand> start();
  void stop();
  void setState(DesktopState state);
  void tell(String kind, Map<String, String> details);
}

class RustDesktopBackend implements DesktopBackend {
  const RustDesktopBackend();

  @override
  Stream<DesktopCommand> start() => startDesktopApi();

  @override
  void stop() => stopDesktopApi();

  @override
  void setState(DesktopState state) => setDesktopState(state: state);

  @override
  void tell(String kind, Map<String, String> details) => tellDesktop(
    kind: kind,
    details: [for (final MapEntry(:key, :value) in details.entries) DesktopDetail(key: key, value: value)],
  );
}
