// Flutter's windowing is experimental and marked internal; see call_window.dart.
// ignore_for_file: invalid_use_of_internal_member, implementation_imports

import 'dart:convert';

import 'package:flutter/src/widgets/_window.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'call_window.dart';
import 'l10n.dart';

/// Channels and DMs in windows of their own, beside Miscord's: opened from
/// a room's menu or with Shift+click, each with its own composer, threads
/// and members. Closing one puts nothing away; which are open, and their
/// sizes, are kept for the next start.
class RoomWindows extends ChangeNotifier {
  RoomWindows._();

  static final instance = RoomWindows._();

  /// Whether rooms can open in windows of their own here: where the call
  /// can pop out (Wayland, Windows), until one fails to open.
  bool get supported => CallWindow.instance.supported && !_failed;
  bool _failed = false;

  /// Opens no real windows, for tests: [open] alone changes.
  @visibleForTesting
  bool fake = false;

  /// The open windows by room, in the order they were opened; a fake one
  /// has no controller.
  final Map<String, WindowController?> _windows = {};

  /// Sizes they were last left at, by room.
  final Map<String, Size> _sizes = {};

  /// The rooms whose windows were open when Miscord last closed, to open
  /// again once they're known.
  List<String> _toRestore = const [];

  String? error;

  /// Opens a room in its window, with the title Miscord gives it: set by
  /// the home screen, for rooms' menus to call.
  bool Function(String roomId)? opener;

  /// The menu item for [roomId]'s menu, where rooms can have windows.
  bool get canOpenFromMenu => supported && opener != null;

  static const _key = 'room_windows';
  static const _defaultSize = Size(900, 700);

  /// The rooms in windows now.
  List<String> get open => _windows.keys.toList();

  bool isOpen(String roomId) => _windows.containsKey(roomId);

  /// The native window of [roomId]'s, while there's a real one.
  WindowController? controller(String roomId) => _windows[roomId];

  /// Whether one of the room windows has the keyboard.
  bool get focused => _windows.values.any((c) {
    try {
      return c?.isActivated ?? false;
    } catch (_) {
      return false;
    }
  });

  /// Looks up which were open last time, and their sizes; at startup.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final json = prefs.getString(_key);
      if (json == null) return;
      final kept = jsonDecode(json) as Map<String, Object?>;
      for (final MapEntry(:key, :value) in ((kept['sizes'] as Map<String, Object?>?) ?? const {}).entries) {
        if (value case [final num w, final num h] when w >= 320 && h >= 240) {
          _sizes[key] = Size(w.toDouble(), h.toDouble());
        }
      }
      _toRestore = [for (final id in (kept['open'] as List<Object?>?) ?? const []) id as String];
    } catch (e) {
      debugPrint('room windows: $e');
    }
  }

  /// The rooms to open again, once: those [canOpen] says are still ours.
  List<String> takeRestore(bool Function(String roomId) canOpen) {
    if (!supported) return const [];
    final rooms = [
      for (final id in _toRestore)
        if (canOpen(id)) id,
    ];
    _toRestore = const [];
    return rooms;
  }

  /// Opens [roomId] in a window of its own titled [title], or brings its
  /// window forward if it has one; false when it can't open here.
  bool openRoom(String roomId, String title) {
    if (_windows[roomId] case final controller?) {
      controller.activate();
      return true;
    }
    if (_windows.containsKey(roomId)) return true;
    if (!supported) return false;
    error = null;
    WindowController? controller;
    if (!fake) {
      try {
        controller = WindowController(
          size: _sizes[roomId] ?? _defaultSize,
          constraints: const BoxConstraints(minWidth: 360, minHeight: 300),
          title: title,
          delegate: _Delegate(this, roomId),
        );
      } catch (e) {
        // Not here after all: the button goes, rather than failing again.
        error = '$e';
        _failed = true;
        debugPrint('room window: $e');
        notifyListeners();
        return false;
      }
    }
    _windows[roomId] = controller;
    _save();
    notifyListeners();
    return true;
  }

  /// Closes [roomId]'s window.
  void close(String roomId) {
    if (!_windows.containsKey(roomId)) return;
    final controller = _windows.remove(roomId);
    if (controller != null) {
      try {
        if (!controller.isDestroyed) {
          _keepSize(roomId, controller.contentSize);
          controller.destroy();
        }
      } catch (e) {
        debugPrint('room window: $e');
      }
    }
    _save();
    notifyListeners();
  }

  /// Closes every window, as when signing out or switching accounts;
  /// they're still kept to open next time unless [forget].
  void closeAll({bool forget = false}) {
    final keep = open;
    for (final id in keep) {
      close(id);
    }
    if (!forget) _save(open: keep);
  }

  void _destroyed(String roomId) {
    if (_windows.remove(roomId) == null && !fake) return;
    _save();
    notifyListeners();
  }

  void setTitle(String roomId, String title) {
    try {
      if (_windows[roomId] case final c? when !c.isDestroyed && c.title != title) c.setTitle(title);
    } catch (_) {
      // A title is a nicety.
    }
  }

  void _keepSize(String roomId, Size size) {
    if (size.width < 320 || size.height < 240) return;
    _sizes[roomId] = size;
  }

  void _save({List<String>? open}) {
    final json = jsonEncode({
      'open': open ?? this.open,
      'sizes': {
        for (final MapEntry(:key, :value) in _sizes.entries) key: [value.width.round(), value.height.round()],
      },
    });
    SharedPreferences.getInstance().then((prefs) => prefs.setString(_key, json), onError: (Object _) => false);
  }
}

class _Delegate with WindowControllerDelegate {
  _Delegate(this.owner, this.roomId);

  final RoomWindows owner;
  final String roomId;

  @override
  void onWindowCloseRequested(WindowController controller) => owner.close(roomId);

  @override
  void onWindowDestroyed() => owner._destroyed(roomId);
}

/// Puts each room's window beside [child], while it's open: [builder]
/// shows the room. Ancestors' scopes (profiles, media, voice) reach into
/// them, so a room there works as it does in Miscord's own window.
class RoomWindowsAnchor extends StatelessWidget {
  const RoomWindowsAnchor({super.key, required this.builder, required this.child});

  final Widget Function(BuildContext context, String roomId) builder;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final windows = RoomWindows.instance;
    return ListenableBuilder(
      listenable: windows,
      builder: (context, child) {
        final views = [
          for (final roomId in windows.open)
            if (windows.controller(roomId) case final controller?)
              Window(
                key: ValueKey(roomId),
                controller: controller,
                child: Builder(builder: (context) => builder(context, roomId)),
              ),
        ];
        return ViewAnchor(
          view: views.isEmpty ? null : ViewCollection(views: views),
          child: child!,
        );
      },
      child: child,
    );
  }
}

/// A room's window's own app: the theme and language Miscord's has, and
/// its own navigator for the room's menus and dialogs.
class RoomWindowApp extends StatelessWidget {
  const RoomWindowApp({super.key, required this.title, required this.theme, required this.child});

  final String title;
  final ThemeData theme;
  final Widget child;

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: title,
    theme: theme,
    locale: Localizations.maybeLocaleOf(context),
    supportedLocales: appLocales,
    localizationsDelegates: appLocalizations,
    home: child,
  );
}
