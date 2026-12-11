/// The app's own lines in Miscord's log, beside the core's: everything
/// debugPrint says (errors Flutter reports included) also goes to the log
/// file a tester sends, with the app's version and system first. Before,
/// only the core's lines were there, so nothing on the app's side (the
/// sites' players, cards, settings) could be seen in one.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'about.dart';
import 'rust/api/client.dart' as rust;

bool _started = false;

/// From now on, debugPrint's lines go to the log too; call once the core is
/// up and knows where its log is.
void startAppLog() {
  if (_started) return;
  _started = true;
  final console = debugPrint;
  debugPrint = (String? message, {int? wrapWidth}) {
    console(message, wrapWidth: wrapWidth);
    if (message != null) toLog(message);
  };
  unawaited(AppVersion.current().then((v) => toLog(v.report), onError: (Object _) {}));
}

/// [line] in the log only.
void toLog(String line) {
  try {
    rust.logApp(line: line);
  } catch (_) {
    // The core isn't there (tests): the console has it.
  }
}
