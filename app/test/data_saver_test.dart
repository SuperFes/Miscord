import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/data_saver.dart';
import 'package:miscord/src/rust/api/timeline.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/data_saver_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

TimelineEntry _picture(String id, String sourceJson, {String sender = 'kai'}) => TimelineEntry.event(
  EventEntry(
    id: ItemId.event(id),
    sender: '@$sender:example.org',
    senderName: sender,
    timestampMs: BigInt.from(DateTime.now().millisecondsSinceEpoch),
    isOwn: false,
    viewOnce: false,
    editable: false,
    canReply: true,
    highlighted: false,
    content: EntryContent.media(
      kind: MediaKind.image,
      filename: 'photo.jpg',
      sourceJson: sourceJson,
      size: BigInt.from(2400000),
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
);

/// A channel with a picture the homeserver can make a small one of, and an
/// encrypted one with no thumbnail of its own: from two people, or from one
/// (a mosaic).
class _PicturesClient extends FakeClient {
  _PicturesClient({this.together = false});

  final bool together;

  @override
  Future<RoomTimeline> openTimeline({required String roomId, required TimelineKind kind, String? thread}) async =>
      FakeTimeline([
        _picture(r'$plain', '{"url":"mxc://example.org/landscape"}'),
        _picture(r'$locked', '{"file":{"url":"mxc://example.org/avatar0","v":"v2"}}', sender: together ? 'kai' : 'ana'),
      ]);
}

Future<_RecordingMedia> _open(WidgetTester tester, {bool together = false}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final media = _RecordingMedia();
  await tester.pumpWidget(
    _app(
      HomeScreen(
        client: _PicturesClient(together: together),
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
  return media;
}

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
  home: DataSaverScope(child: child),
);

void main() {
  final saver = DataSaver.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    saver.reset();
  });

  test('it saves always, or on a metered network, and never when off', () {
    expect(saver.on, isFalse, reason: 'not known to be metered');
    saver.networkFound(true);
    expect(saver.on, isTrue);
    saver.networkFound(false);
    expect(saver.on, isFalse);
    saver.set(DataSaverWhen.always);
    expect(saver.on, isTrue);
    saver.set(DataSaverWhen.off);
    saver.networkFound(true);
    expect(saver.on, isFalse);
  });

  testWidgets('pictures come small, and an encrypted one waits for a tap', (tester) async {
    saver.set(DataSaverWhen.always);
    final media = await _open(tester);
    expect(media.asked, ['{"url":"mxc://example.org/landscape"} 320']);
    expect(find.text('Tap to load (2.4 MB)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tap-to-load')));
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(media.asked.last, '{"file":{"url":"mxc://example.org/avatar0","v":"v2"}} 800');
    expect(find.text('Tap to load (2.4 MB)'), findsNothing);
  });

  testWidgets('the settings pick when, and say whether it\'s saving now', (tester) async {
    await tester.pumpWidget(_app(Material(child: DataSaverSettings())));
    expect(find.text('This device doesn\'t say whether its network is metered, so only Always saves here'), findsOne);
    saver.networkFound(true);
    await tester.pump();
    expect(find.text('Saving now: this network is metered'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('data-saver-off')));
    await tester.pump();
    expect(saver.when, DataSaverWhen.off);
    expect(saver.on, isFalse);
    expect((await SharedPreferences.getInstance()).getString('data_saver.when'), 'off');
    expect(find.byKey(const ValueKey('data-saver-now')), findsNothing);
  });

  testWidgets('posted together, the mosaic comes small too, an encrypted one waiting to be opened', (tester) async {
    saver.set(DataSaverWhen.always);
    final media = await _open(tester, together: true);
    expect(media.asked, ['{"url":"mxc://example.org/landscape"} 320']);
  });

  testWidgets('with data saver off, pictures come as before', (tester) async {
    saver.set(DataSaverWhen.off);
    final media = await _open(tester);
    expect(
      media.asked,
      unorderedEquals([
        '{"url":"mxc://example.org/landscape"} 800',
        '{"file":{"url":"mxc://example.org/avatar0","v":"v2"}} 800',
      ]),
    );
  });
}
