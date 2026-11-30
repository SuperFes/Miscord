import 'dart:io';

import 'package:dbus/dbus.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart' show debugPrint;

import 'rust/api/types.dart';

/// What wants us, as Discord counts it for its badge: mentions, messages
/// in DMs, and invites.
int badgeCount(ServerList list) {
  var n = BigInt.from(list.invites.length);
  for (final s in list.servers) {
    n += s.unread.highlights;
  }
  for (final dm in list.directMessages) {
    n += dm.unread.notifications > dm.unread.highlights ? dm.unread.notifications : dm.unread.highlights;
  }
  for (final r in list.orphans) {
    n += r.unread.highlights;
  }
  return n.toInt();
}

/// The count in the window title, "(3) Miscord", and on the launcher icon
/// of docks and taskbars that show one (Plasma, Dash to Dock, Plank and
/// others, through Unity's launcher API). Phones badge from notifications.
class UnreadBadge {
  static const _window = MethodChannel('miscord/window');
  static const _launcher = 'com.canonical.Unity.LauncherEntry';
  static const _desktopFile = 'application://app.miscord.miscord.desktop';

  DBusClient? _bus;
  int? _shown;
  bool _off = !Platform.isLinux;

  Future<void> show(int count) async {
    if (count == _shown || _off) return;
    _shown = count;
    try {
      await _window.invokeMethod('setTitle', count == 0 ? 'Miscord' : '($count) Miscord');
    } on MissingPluginException {
      // Not in Miscord's own window, as in tests: leave the desktop be.
      _off = true;
      return;
    } on PlatformException catch (e) {
      debugPrint('window title: $e');
    }
    try {
      await (_bus ??= DBusClient.session()).emitSignal(
        path: DBusObjectPath('/app/miscord/miscord'),
        interface: _launcher,
        name: 'Update',
        values: [
          const DBusString(_desktopFile),
          DBusDict.stringVariant({'count': DBusInt64(count), 'count-visible': DBusBoolean(count > 0)}),
        ],
      );
    } catch (e) {
      debugPrint('launcher badge: $e');
    }
  }

  Future<void> dispose() async {
    if (_shown case final n? when n > 0) await show(0);
    await _bus?.close();
  }
}
