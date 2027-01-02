/// A picture put on the clipboard, as a picture (not its file): the
/// clipboard package on Android, iOS, macOS and Windows; our runners on
/// Linux (GTK's clipboard) and Sailfish (Qt's).
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pasteboard/pasteboard.dart';
import 'package:path_provider/path_provider.dart';

import 'sailfish.dart';

/// Writes [png] where the runner reads it, or null.
typedef CopyPicture = Future<bool> Function(Uint8List png);

Future<bool> _copy(Uint8List png) async {
  if (kIsWeb) return false;
  if (Platform.isAndroid || Platform.isIOS || Platform.isMacOS || Platform.isWindows) {
    await Pasteboard.writeImage(png);
    return true;
  }
  if (!Platform.isLinux) return false;
  // The runners read it from a file: big pictures stay off the channel.
  Directory dir;
  try {
    dir = await getTemporaryDirectory();
  } catch (_) {
    dir = Directory.systemTemp;
  }
  final file = File('${dir.path}/miscord-copied.png');
  await file.writeAsBytes(png, flush: true);
  if (isSailfish) return await sailfishChannel.invokeMethod<bool>('copyImage', file.path) ?? false;
  return await const MethodChannel('miscord/window').invokeMethod<bool>('copyImage', file.path) ?? false;
}

/// How pictures are copied: the system's, or a test's.
@visibleForTesting
CopyPicture pictureCopier = _copy;

/// [bytes] (any picture Flutter draws) copied as a PNG. False where it
/// can't be.
Future<bool> copyPicture(Uint8List bytes) async {
  final Uint8List png;
  try {
    final codec = await ui.instantiateImageCodec(bytes);
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (data == null) return false;
    png = data.buffer.asUint8List();
  } catch (e) {
    debugPrint('copy picture: $e');
    return false;
  }
  try {
    return await pictureCopier(png);
  } catch (e) {
    debugPrint('copy picture: $e');
    return false;
  }
}
