import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/screens/settings_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/timeline_controller.dart';
import 'package:miscord/src/timeline/uploads.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Records the options files are sent with.
class _Recorder implements RoomTimeline {
  final sent = <(String, bool)>[];

  /// Each send waits for this, when set.
  Future<void>? hold;
  var disposed = false;

  @override
  Stream<List<TimelineDiff>> watch() => const Stream.empty();

  @override
  Stream<List<String>> watchTyping() => const Stream.empty();

  @override
  Future<bool> previewsAllowed() async => false;

  @override
  Future<bool> bundledPreviewsAllowed() async => false;

  @override
  Future<void> sendBytes({
    required List<int> data,
    required String filename,
    Draft? caption,
    String? replyTo,
    required UploadOptions options,
  }) async {
    await hold;
    sent.add((filename, options.compress));
  }

  @override
  void dispose() => disposed = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the Uploads setting sends pictures smaller', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: const Scaffold(body: SingleChildScrollView(child: UploadSection())),
      ),
    );
    await tester.pump();
    final timeline = _Recorder();
    final controller = TimelineController(timeline);
    Future<void> send(String name) async {
      controller.attach([PendingUpload.bytes(Uint8List(4), name: name)]);
      await controller.submit('');
    }

    await send('before.png');
    await tester.tap(find.text('Send smaller pictures'));
    await tester.pump();
    await send('after.png');
    expect(timeline.sent, [('before.png', false), ('after.png', true)]);
    controller.dispose();
  });

  test('files being sent when the room\'s left are all sent, and only then is its timeline closed', () async {
    final timeline = _Recorder();
    final gate = Completer<void>();
    timeline.hold = gate.future;
    final controller = TimelineController(timeline);
    controller.attach([
      PendingUpload.bytes(Uint8List(4), name: 'a.png'),
      PendingUpload.bytes(Uint8List(4), name: 'b.png'),
    ]);
    final sending = controller.submit('');
    await Future<void>.delayed(Duration.zero);
    controller.dispose();
    expect(timeline.disposed, isFalse, reason: 'still sending');
    gate.complete();
    await sending;
    expect([for (final (name, _) in timeline.sent) name], ['a.png', 'b.png']);
    expect(timeline.disposed, isTrue);
  });
}
