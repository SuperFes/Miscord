import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Push-to-talk's key heard in any app, as Discord's is: on Windows, the
/// runner watches the keyboard (a low-level hook, which never keeps the
/// key from the app it's typed in) and says as the key goes down and up
/// (windows/runner/flutter_window.cpp).
class AnyAppKey {
  AnyAppKey({this.channel = const MethodChannel('miscord/talk')});

  /// The runner's.
  final MethodChannel channel;
  int? _listening;

  /// Listens for [keyId] ([LogicalKeyboardKey.keyId]), calling [onTalk]
  /// as it goes down and up; null, or a key Windows has no code for,
  /// stops.
  Future<void> listen(int? keyId, ValueChanged<bool> onTalk) async {
    final vk = keyId == null ? null : virtualKey(LogicalKeyboardKey(keyId));
    channel.setMethodCallHandler((call) async {
      if (call.method == 'talk' && call.arguments is bool) onTalk(call.arguments as bool);
    });
    if (vk == _listening) return;
    _listening = vk;
    try {
      await (vk == null ? channel.invokeMethod<void>('stop') : channel.invokeMethod<void>('listen', vk));
    } on MissingPluginException {
      // Tests and older runners.
    } catch (e) {
      debugPrint('push to talk: $e');
    }
  }

  void dispose() {
    channel.setMethodCallHandler(null);
    if (_listening != null) unawaited(channel.invokeMethod<void>('stop').catchError((_) {}));
    _listening = null;
  }

  /// Windows' virtual-key code for [key]; null for one it hasn't, such as
  /// a letter only some layouts have.
  static int? virtualKey(LogicalKeyboardKey key) {
    final id = key.keyId;
    // Letters and digits are their own codes, as capitals.
    if (id >= 0x61 && id <= 0x7a) return id - 0x20;
    if (id >= 0x30 && id <= 0x39) return id;
    for (var n = 1; n <= 24; n++) {
      if (key == _functionKeys[n - 1]) return 0x6f + n;
    }
    for (var n = 0; n <= 9; n++) {
      if (key == _numpadDigits[n]) return 0x60 + n;
    }
    return _others[key];
  }

  static final _functionKeys = [
    LogicalKeyboardKey.f1, LogicalKeyboardKey.f2, LogicalKeyboardKey.f3, LogicalKeyboardKey.f4, //
    LogicalKeyboardKey.f5, LogicalKeyboardKey.f6, LogicalKeyboardKey.f7, LogicalKeyboardKey.f8,
    LogicalKeyboardKey.f9, LogicalKeyboardKey.f10, LogicalKeyboardKey.f11, LogicalKeyboardKey.f12,
    LogicalKeyboardKey.f13, LogicalKeyboardKey.f14, LogicalKeyboardKey.f15, LogicalKeyboardKey.f16,
    LogicalKeyboardKey.f17, LogicalKeyboardKey.f18, LogicalKeyboardKey.f19, LogicalKeyboardKey.f20,
    LogicalKeyboardKey.f21, LogicalKeyboardKey.f22, LogicalKeyboardKey.f23, LogicalKeyboardKey.f24,
  ];

  static final _numpadDigits = [
    LogicalKeyboardKey.numpad0, LogicalKeyboardKey.numpad1, LogicalKeyboardKey.numpad2, //
    LogicalKeyboardKey.numpad3, LogicalKeyboardKey.numpad4, LogicalKeyboardKey.numpad5,
    LogicalKeyboardKey.numpad6, LogicalKeyboardKey.numpad7, LogicalKeyboardKey.numpad8,
    LogicalKeyboardKey.numpad9,
  ];

  /// The rest, US layout for the punctuation (Windows' OEM codes follow
  /// the key's place, as Flutter's logical key does on a US keyboard).
  static final _others = {
    LogicalKeyboardKey.space: 0x20,
    LogicalKeyboardKey.tab: 0x09,
    LogicalKeyboardKey.capsLock: 0x14,
    LogicalKeyboardKey.backspace: 0x08,
    LogicalKeyboardKey.enter: 0x0d,
    LogicalKeyboardKey.pause: 0x13,
    LogicalKeyboardKey.scrollLock: 0x91,
    LogicalKeyboardKey.numLock: 0x90,
    LogicalKeyboardKey.printScreen: 0x2c,
    LogicalKeyboardKey.insert: 0x2d,
    LogicalKeyboardKey.delete: 0x2e,
    LogicalKeyboardKey.home: 0x24,
    LogicalKeyboardKey.end: 0x23,
    LogicalKeyboardKey.pageUp: 0x21,
    LogicalKeyboardKey.pageDown: 0x22,
    LogicalKeyboardKey.arrowLeft: 0x25,
    LogicalKeyboardKey.arrowUp: 0x26,
    LogicalKeyboardKey.arrowRight: 0x27,
    LogicalKeyboardKey.arrowDown: 0x28,
    LogicalKeyboardKey.shiftLeft: 0xa0,
    LogicalKeyboardKey.shiftRight: 0xa1,
    LogicalKeyboardKey.controlLeft: 0xa2,
    LogicalKeyboardKey.controlRight: 0xa3,
    LogicalKeyboardKey.altLeft: 0xa4,
    LogicalKeyboardKey.altRight: 0xa5,
    LogicalKeyboardKey.metaLeft: 0x5b,
    LogicalKeyboardKey.metaRight: 0x5c,
    LogicalKeyboardKey.contextMenu: 0x5d,
    LogicalKeyboardKey.numpadMultiply: 0x6a,
    LogicalKeyboardKey.numpadAdd: 0x6b,
    LogicalKeyboardKey.numpadSubtract: 0x6d,
    LogicalKeyboardKey.numpadDecimal: 0x6e,
    LogicalKeyboardKey.numpadDivide: 0x6f,
    LogicalKeyboardKey.numpadEnter: 0x0d,
    LogicalKeyboardKey.semicolon: 0xba,
    LogicalKeyboardKey.equal: 0xbb,
    LogicalKeyboardKey.comma: 0xbc,
    LogicalKeyboardKey.minus: 0xbd,
    LogicalKeyboardKey.period: 0xbe,
    LogicalKeyboardKey.slash: 0xbf,
    LogicalKeyboardKey.backquote: 0xc0,
    LogicalKeyboardKey.bracketLeft: 0xdb,
    LogicalKeyboardKey.backslash: 0xdc,
    LogicalKeyboardKey.bracketRight: 0xdd,
    LogicalKeyboardKey.quote: 0xde,
  };
}
