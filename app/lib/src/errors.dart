import 'package:flutter_rust_bridge/flutter_rust_bridge.dart' show AnyhowException;

/// What went wrong, to tell someone: the core's message without the
/// backtrace Rust appends to it.
String errorText(Object error) {
  final text = error is AnyhowException ? error.message : '$error';
  final at = text.indexOf('\n\nStack backtrace:');
  return (at < 0 ? text : text.substring(0, at)).trim();
}
