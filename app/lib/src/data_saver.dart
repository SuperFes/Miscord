import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n.dart';
import 'rust/api/net.dart' as net;

/// When data saver is on.
enum DataSaverWhen {
  off,

  /// On mobile data, a hotspot or a capped plan, as the system says.
  metered,
  always;

  String get label => switch (this) {
    DataSaverWhen.off => words.off,
    DataSaverWhen.metered => words.onMobileData,
    DataSaverWhen.always => words.always,
  };
}

/// Data saver: on mobile data (or always), GIFs and videos don't play by
/// themselves, pictures come smaller and the big ones wait for a tap, link
/// cards go without pictures, and calls' video is lighter. Kept on this
/// device.
class DataSaver extends ChangeNotifier {
  DataSaver._();

  static final instance = DataSaver._();

  static const _key = 'data_saver.when';
  static const _desktop = MethodChannel('miscord/desktop');

  /// How often the network is looked at, while that matters.
  static const every = Duration(seconds: 30);

  DataSaverWhen _when = DataSaverWhen.metered;
  bool? _metered;
  Timer? _poll;
  bool _started = false;

  /// Looks again as the app comes back, as the network may have changed.
  AppLifecycleListener? _lifecycle;

  DataSaverWhen get when => _when;

  /// Whether the network is metered, where the system says.
  bool? get metered => _metered;

  /// Whether it's saving now.
  bool get on => _when == DataSaverWhen.always || (_when == DataSaverWhen.metered && _metered == true);

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _when = DataSaverWhen.values.asNameMap()[prefs.getString(_key)] ?? DataSaverWhen.metered;
    } catch (e) {
      debugPrint('data saver: $e');
    }
    _started = true;
    _lifecycle ??= AppLifecycleListener(onResume: () => unawaited(look()));
    _follow();
    _changed();
  }

  void set(DataSaverWhen when) {
    if (when == _when) return;
    _when = when;
    _follow();
    _changed();
    SharedPreferences.getInstance()
        .then<void>((p) => p.setString(_key, when.name))
        .catchError((Object e) => debugPrint('data saver: $e'));
  }

  /// The network found metered or not, from the next look or a test.
  @visibleForTesting
  void networkFound(bool? metered) {
    if (metered == _metered) return;
    _metered = metered;
    _changed();
  }

  bool _was = false;

  void _changed() {
    final now = on;
    if (_started && now != _was) {
      try {
        net.setDataSaver(saving: now);
      } catch (e) {
        debugPrint('data saver: $e');
      }
    }
    _was = now;
    notifyListeners();
  }

  /// Looks at the network while it decides.
  void _follow() {
    if (!_started || _when != DataSaverWhen.metered) {
      _poll?.cancel();
      _poll = null;
      return;
    }
    if (_poll != null) return;
    unawaited(_look());
    _poll = Timer.periodic(every, (_) => _look());
  }

  /// Looks again now, as when the app comes back.
  Future<void> look() => _started && _when == DataSaverWhen.metered ? _look() : Future.value();

  Future<void> _look() async {
    try {
      final metered = Platform.isAndroid
          ? await _desktop.invokeMethod<bool>('metered')
          : Platform.isLinux || Platform.isWindows
          ? await net.networkMetered()
          : null;
      networkFound(metered);
    } catch (e) {
      debugPrint('data saver: $e');
    }
  }

  /// For tests: back to how a fresh install starts.
  @visibleForTesting
  void reset() {
    _poll?.cancel();
    _poll = null;
    _started = false;
    _when = DataSaverWhen.metered;
    _metered = null;
    _was = false;
    notifyListeners();
  }
}

/// Data saver for the widgets under it, which build again as it changes.
class DataSaverScope extends InheritedNotifier<DataSaver> {
  DataSaverScope({super.key, required super.child}) : super(notifier: DataSaver.instance);

  /// Whether it's saving now, building [context] again as that changes.
  static bool saving(BuildContext context) =>
      (context.dependOnInheritedWidgetOfExactType<DataSaverScope>()?.notifier ?? DataSaver.instance).on;
}
