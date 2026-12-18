import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';

import 'screenshots/fake_client.dart';

/// Notes which attachments are fetched, and at what size.
class _RecordingMedia extends FixtureMedia {
  final asked = <String>[];

  @override
  Future<Uint8List> attachment(String sourceJson, int? maxSize) {
    asked.add('$sourceJson ${maxSize ?? 'whole'}');
    return super.attachment(sourceJson, maxSize);
  }
}

/// A channel with one encrypted picture that came with its own thumbnail.
class _PictureClient extends FakeClient {
  @override
  Future<RoomTimeline> openTimeline({required String roomId, required TimelineKind kind, String? thread}) async =>
      FakeTimeline([
        TimelineEntry.event(
          EventEntry(
            id: const ItemId.event(r'$photo'),
            sender: '@kai:example.org',
            senderName: 'Kai',
            timestampMs: BigInt.from(DateTime.now().millisecondsSinceEpoch),
            isOwn: false,
            viewOnce: false,
            editable: false,
            canReply: true,
            highlighted: false,
            content: const EntryContent.media(
              kind: MediaKind.image,
              filename: 'photo.jpg',
              sourceJson: '"mxc://example.org/landscape"',
              thumbnailJson: '"mxc://example.org/avatar0"',
              width: 3000,
              height: 2000,
              animated: false,
              voice: false,
            ),
            reactions: const [],
            sendState: const SendState.sent(),
            readBy: const [],
            playing: const [],
          ),
        ),
      ]);
}

void main() {
  testWidgets('a picture with its own thumbnail shows that, not the whole picture', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final media = _RecordingMedia();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
        home: HomeScreen(
          client: _PictureClient(),
          media: media,
          onSessionChanged: () {},
          onLogout: () {},
          initialServer: '!haven',
          initialRoom: '!miscord',
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(media.asked, ['"mxc://example.org/avatar0" whole']);
  });
}
