import 'dart:async' show TimeoutException;

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_rust_bridge/flutter_rust_bridge.dart' show AnyhowException, FrbException;

import 'core_errors.dart';
import 'l10n.dart';

/// Whether [error] came from using something of the core's after it was
/// let go, as a timeline closed while its room reopened: no one's fault,
/// and nothing to say beyond trying again. (Its type isn't exported.)
bool isClosedHandle(Object error) => error is FrbException && '$error'.startsWith('DroppableDisposedException');

/// What went wrong, to tell someone in a sentence: Matrix error codes,
/// network failures and the like put plainly, without the backtrace,
/// wrappers and codes the core's errors carry. Logs keep the error itself.
String errorText(Object error) {
  if (isClosedHandle(error)) return words.thatWasStillLoadingTryAgain;
  if (error is TimeoutException) return words.thatTookTooLongTryAgain;
  if (error is PlatformException) return _sentence(error.message ?? error.code);
  return friendlyText(error is AnyhowException ? error.message : '$error');
}

/// [text], which may hold a raw error after a prefix of our own ("Couldn't
/// send it: …"), with the raw part put plainly.
String friendlyText(String text) {
  text = _strip(text);
  // A prefix of ours, then the error.
  final colon = text.indexOf(': ');
  if (colon > 0 && colon < 60 && _ours(text.substring(0, colon))) {
    return '${text.substring(0, colon)}: ${_plain(text.substring(colon + 2))}';
  }
  return _plain(text);
}

/// The backtrace Rust appends, and the wrappers around the message.
String _strip(String text) {
  final at = text.indexOf('\n\nStack backtrace:');
  if (at >= 0) text = text.substring(0, at);
  text = text.replaceAll('AnyhowException(', '').replaceAll(RegExp(r'^Exception: '), '').trim();
  if (text.endsWith(')') && !text.contains('(')) text = text.substring(0, text.length - 1);
  return text;
}

/// Starts as our own messages do, not as an error's text.
bool _ours(String prefix) => RegExp(r"^(Couldn't|Can't|Could not|Failed to|Unable to)\b").hasMatch(prefix);

final _matrix = RegExp(r'\[(\d{3}) / (M_[A-Z_]+)\]\s*(.*)', dotAll: true);

String _plain(String text) {
  // One of the core's own, in the app's words.
  if (coreErrors[text.trim()] case final say?) return say(words);
  final lower = text.toLowerCase();
  if (_network.any(lower.contains)) return words.couldntReachYourServerCheckYour;

  final m = _matrix.firstMatch(text);
  if (m == null) {
    if (lower.contains('timed out') || lower.contains('timeout')) return words.thatTookTooLongTryAgain;
    if (_unsupportedWords(lower)) return unsupported;
    return _sentence(_firstLine(text));
  }
  final status = int.parse(m.group(1)!);
  final code = m.group(2)!;
  final said = _firstLine(m.group(3)!);
  final saidLower = said.toLowerCase();
  if (_unsupportedWords(saidLower)) return unsupported;
  return switch (code) {
    'M_UNRECOGNIZED' || 'M_UNSUPPORTED_ROOM_VERSION' || 'M_INCOMPATIBLE_ROOM_VERSION' => unsupported,
    'M_LIMIT_EXCEEDED' => words.youreDoingThatTooFastWait,
    'M_TOO_LARGE' => words.thatsTooLargeForThisServer,
    'M_NOT_FOUND' => words.thatCouldntBeFoundItMay,
    'M_UNKNOWN_TOKEN' || 'M_MISSING_TOKEN' => words.youveBeenSignedOutSignIn,
    'M_USER_DEACTIVATED' => words.thisAccountHasBeenDeactivated,
    'M_RESOURCE_LIMIT_EXCEEDED' => words.yourServerHasReachedALimit,
    'M_USER_IN_USE' => words.thatUsernameIsTaken,
    'M_INVALID_USERNAME' => words.thatUsernameIsntAllowed,
    'M_ROOM_IN_USE' => words.thatAddressIsTaken,
    'M_THREEPID_IN_USE' => words.thatEmailAddressIsAlreadyIn,
    'M_WEAK_PASSWORD' => words.thatPasswordIsTooWeak,
    'M_EXCLUSIVE' => words.thatNameIsReservedOnThis,
    'M_GUEST_ACCESS_FORBIDDEN' => words.guestsCantDoThatHere,
    'M_FORBIDDEN' => _readable(said) ?? words.youArentAllowedToDoThat,
    _ when status >= 500 => words.yourServerHadAProblemTry,
    _ => _readable(said) ?? words.yourServerRefusedThat,
  };
}

/// What to say when the homeserver doesn't do something.
String get unsupported => words.thisServerDoesntSupportThat;

bool _unsupportedWords(String lower) =>
    lower.contains('is disabled') ||
    lower.contains('are disabled') ||
    lower.contains('not enabled') ||
    lower.contains('not supported') ||
    lower.contains('unsupported') ||
    lower.contains('unrecognized request') ||
    lower.contains('unrecognised request');

const _network = [
  'error sending request',
  'connection refused',
  'connection reset',
  'connection closed',
  'dns error',
  'failed to lookup',
  'no address associated',
  'network is unreachable',
  'host is unreachable',
  'socketexception',
  'clientexception',
  'handshakeexception',
  'connection error',
];

String _firstLine(String text) {
  final nl = text.indexOf('\n');
  return (nl < 0 ? text : text.substring(0, nl)).trim();
}

/// A server's own message, when it reads as a sentence and not as a dump.
String? _readable(String said) {
  if (said.isEmpty || said.length > 140 || RegExp(r'[{}<>_]|\(\d').hasMatch(said)) return null;
  return _sentence(said);
}

/// Capitalised and ending in a full stop.
String _sentence(String text) {
  text = text.trim();
  if (text.isEmpty) return words.somethingWentWrong;
  text = text[0].toUpperCase() + text.substring(1);
  return RegExp(r'[.!?]$').hasMatch(text) ? text : '$text.';
}

/// A message on its way to the screen, put plainly if a raw error slipped
/// into it; anything else as it is.
String shownText(String message) =>
    message.contains('Stack backtrace') || message.contains('AnyhowException') || _matrix.hasMatch(message)
    ? friendlyText(message)
    : message;
