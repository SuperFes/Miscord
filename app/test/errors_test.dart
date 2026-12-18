import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge.dart';
// ignore: implementation_imports
import 'package:flutter_rust_bridge/src/droppable/droppable.dart' show DroppableDisposedException;
import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/errors.dart';

void main() {
  test('using a timeline closed as its room reopened asks for another go, not about RustArc', () {
    const gone = DroppableDisposedException('RustArc<dynamic>');
    expect(isClosedHandle(gone), isTrue);
    expect(errorText(gone), 'That was still loading. Try again.');
    expect(isClosedHandle(AnyhowException('DroppableDisposedException')), isFalse);
  });

  test('a feature the server has turned off says so, without the backtrace', () {
    const raw =
        'the server returned an error: [403 / M_FORBIDDEN] Sending delayed events is disabled on this homeserver'
        '\n\nStack backtrace:\n   0: <unknown>\n  17: _ZL15__pthread_startPv\n  18: __start_thread';
    expect(errorText(AnyhowException(raw)), "This server doesn't support that.");
    expect(
      shownText("Couldn't schedule it: AnyhowException($raw)"),
      "Couldn't schedule it: This server doesn't support that.",
    );
  });

  test('a refused sign-in says so plainly, without the backtrace', () {
    const raw =
        'the server returned an error: [403 / M_FORBIDDEN] Invalid username/password\n\n'
        'Stack backtrace:\n   0: <unknown>\n  17: _ZL15__pthread_startPv\n  18: __start_thread';
    final shown = errorText(AnyhowException(raw));
    expect(shown, isNot(contains('backtrace')));
    expect(shown, isNot(contains('M_FORBIDDEN')));
    expect(shown, contains('username'));
  });

  test('Matrix error codes put plainly', () {
    String of(String code, [String said = '', int status = 400]) =>
        errorText(AnyhowException('the server returned an error: [$status / $code] $said'));
    expect(of('M_UNRECOGNIZED', 'Unrecognized request', 404), "This server doesn't support that.");
    expect(
      of('M_LIMIT_EXCEEDED', 'Too Many Requests', 429),
      "You're doing that too fast. Wait a moment and try again.",
    );
    expect(of('M_TOO_LARGE', 'Upload request body is too large', 413), "That's too large for this server.");
    expect(of('M_UNKNOWN_TOKEN', 'Invalid access token passed.', 401), "You've been signed out. Sign in again.");
    expect(of('M_UNKNOWN', 'Internal server error', 500), 'Your server had a problem. Try again in a moment.');
    expect(of('M_FORBIDDEN', 'You are not invited to this room.', 403), 'You are not invited to this room.');
    expect(
      of('M_FORBIDDEN', "You don't have permission to post that to the room. user_level (0) < send_level (50)", 403),
      "You aren't allowed to do that.",
      reason: 'the server\'s own words, unless they read as a dump',
    );
  });

  test('network failures and timeouts', () {
    expect(
      errorText(AnyhowException('error sending request for url (https://example.org/_matrix/client/v3/sync)')),
      "Couldn't reach your server. Check your connection and try again.",
    );
    expect(errorText(TimeoutException('x')), 'That took too long. Try again.');
    expect(
      errorText(PlatformException(code: 'denied', message: 'camera permission denied')),
      'Camera permission denied.',
    );
  });

  test('our own messages pass through as they are', () {
    const own = "Your homeserver can't send it later, so this device will, tomorrow at 9:00: keep Miscord running.";
    expect(shownText(own), own);
    expect(errorText(Exception('the file is empty')), 'The file is empty.');
  });
}
