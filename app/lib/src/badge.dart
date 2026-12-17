import 'dart:io';
import 'dart:ui' as ui;

import 'package:dbus/dbus.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'rust/api/types.dart';
import 'l10n.dart';

/// What wants us, as Discord counts it for its badge: mentions, messages
/// in DMs, and invites; not message requests, which wait quietly.
int badgeCount(ServerList list) {
  var n = BigInt.from(list.invites.where((i) => !i.request).length);
  for (final s in list.servers) {
    n += s.unread.highlights;
  }
  for (final dm in list.directMessages) {
    // A muted DM shows no count in the list, so none here either.
    if (dm.notify == NotifyLevel.mute) continue;
    n += dm.unread.notifications > dm.unread.highlights ? dm.unread.notifications : dm.unread.highlights;
  }
  for (final r in list.orphans) {
    n += r.unread.highlights;
  }
  return n.toInt();
}

/// The count in the window title, "(3) Miscord", and on the launcher icon
/// of docks and taskbars that show one (Plasma, Dash to Dock, Plank and
/// others, through Unity's launcher API), or on Windows over the taskbar
/// button. Phones badge from notifications.
class UnreadBadge {
  static const _window = MethodChannel('miscord/window');
  static const _launcher = 'com.canonical.Unity.LauncherEntry';
  static const _desktopFile = 'application://app.miscord.miscord.desktop';

  DBusClient? _bus;
  int? _shown;
  String? _title;
  bool _off = !(Platform.isLinux || Platform.isWindows);

  /// [count] on the launcher or taskbar, and [title] as the window's (see
  /// window_title.dart), "(3) Miscord" if there's none.
  Future<void> show(int count, {String? title}) async {
    if (_off) return;
    title ??= count == 0 ? words.miscord : '($count) Miscord';
    if (count == _shown && title == _title) return;
    final counted = count != _shown;
    _shown = count;
    _title = title;
    try {
      await _window.invokeMethod('setTitle', title);
    } on MissingPluginException {
      // Not in Miscord's own window, as in tests: leave the desktop be.
      _off = true;
      return;
    } on PlatformException catch (e) {
      debugPrint('window title: $e');
    }
    if (!counted) return;
    if (Platform.isWindows) return _taskbar(count);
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

  /// The count over the taskbar button, as Discord's red dot with a number.
  Future<void> _taskbar(int count) async {
    try {
      await _window.invokeMethod('setBadge', switch (count) {
        0 => null,
        _ => {'rgba': await badgePixels(count, badgeSize), 'size': badgeSize, 'label': words.nUnreads(count)},
      });
    } on PlatformException catch (e) {
      debugPrint('taskbar badge: $e');
    }
  }

  Future<void> dispose() async {
    if (_shown case final n? when n > 0) await show(0);
    await _bus?.close();
  }
}

/// Drawn for a taskbar at 200%; Windows scales it down.
const badgeSize = 32;

/// A red circle with [count] in it ("9+" past nine), RGBA at [size].
Future<Uint8List> badgePixels(int count, int size) async {
  final s = size.toDouble();
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawCircle(Offset(s / 2, s / 2), s / 2, Paint()..color = const Color(0xFFF23F43));
  final text = TextPainter(
    text: TextSpan(
      text: count > 9 ? '9+' : '$count',
      style: TextStyle(color: Colors.white, fontSize: s * (count > 9 ? 0.5 : 0.62), fontWeight: FontWeight.w700),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  text.paint(canvas, Offset((s - text.width) / 2, (s - text.height) / 2));
  text.dispose();
  final image = await recorder.endRecording().toImage(size, size);
  final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  image.dispose();
  return data!.buffer.asUint8List();
}
