import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/message_tile.dart' show welcomeLine;

import 'screenshots/fake_client.dart';

final _joinedAt = DateTime(2026, 11, 30, 9).millisecondsSinceEpoch;

EventEntry _joined(String id, String sender, String name, {bool own = false}) => EventEntry(
  id: ItemId.event(id),
  sender: sender,
  senderName: name,
  timestampMs: BigInt.from(_joinedAt),
  isOwn: own,
  viewOnce: false,
  editable: false,
  canReply: false,
  highlighted: false,
  content: const EntryContent.joined(),
  reactions: const [],
  sendState: const SendState.sent(),
  readBy: const [],
  playing: const [],
);

/// Notes what's sent, and which kind of timeline was opened.
class _Timeline extends FakeTimeline {
  _Timeline(super.entries);

  final sent = <Draft>[];

  @override
  Future<void> send({required Draft draft, String? replyTo}) async => sent.add(draft);
}

class _Client extends FakeClient {
  _Client(this.timeline);

  final _Timeline timeline;
  final kinds = <String, TimelineKind>{};

  @override
  Future<RoomTimeline> openTimeline({required String roomId, required TimelineKind kind, String? thread}) async {
    kinds[roomId] = kind;
    return timeline;
  }
}

void main() {
  testWidgets('the welcome channel greets who joined, and a wave says hi', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final timeline = _Timeline([
      TimelineEntry.event(_joined(r'$kai', '@kai:example.org', 'Kai')),
      TimelineEntry.event(_joined(r'$me', '@sam:example.org', 'Sam', own: true)),
    ]);
    final client = _Client(timeline);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
        home: HomeScreen(
          client: client,
          media: FixtureMedia(),
          onSessionChanged: () {},
          onLogout: () {},
          initialServer: '!haven',
          initialRoom: '!welcome',
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(client.kinds['!welcome'], TimelineKind.welcomeChannel);
    expect(find.textContaining(welcomeLine('Kai', _joinedAt), findRichText: true), findsOneWidget);
    // Nobody waves at themselves.
    expect(find.text('Wave to say hi'), findsOneWidget);
    await tester.tap(find.text('Wave to say hi'));
    await tester.pump();
    expect(timeline.sent.single.text, '👋 @Kai');
    expect(timeline.sent.single.mentions, {'@Kai': 'https://matrix.to/#/@kai:example.org'});
  });
}
