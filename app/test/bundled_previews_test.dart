import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';

import 'screenshots/fake_client.dart';

const _bundled = LinkPreview(url: 'https://example.org/post', title: 'Bundled by the sender', siteName: 'Example');

EventEntry _message(String id, {required bool own, List<LinkPreview>? bundled}) => EventEntry(
  id: ItemId.event(id),
  sender: own ? '@sam:example.org' : '@kai:example.org',
  senderName: own ? 'Sam' : 'Kai',
  timestampMs: BigInt.from(DateTime.now().millisecondsSinceEpoch),
  isOwn: own,
  viewOnce: false,
  editable: own,
  canReply: true,
  highlighted: false,
  content: EntryContent.text(
    body: 'read https://example.org/post ($id)',
    emote: false,
    notice: false,
    edited: false,
    emojiOnly: false,
  ),
  reactions: const [],
  sendState: const SendState.sent(),
  readBy: const [],
  playing: const [],
  bundledPreviews: bundled,
);

/// Notes previews taken off messages.
class _Timeline extends FakeTimeline {
  _Timeline(super.entries);

  final removed = <String>[];

  @override
  Future<void> removePreviews({required ItemId item}) async {
    if (item case ItemId_Event(:final field0)) removed.add(field0);
  }
}

class _Client extends FakeClient {
  _Client(this.timeline);

  final _Timeline timeline;

  @override
  Future<RoomTimeline> openTimeline({required String roomId, required TimelineKind kind, String? thread}) async =>
      timeline;
}

/// Never answers, so a fetched preview would show as nothing at all.
class _NoFetching extends FixtureMedia {
  final asked = <String>[];

  @override
  Future<LinkPreview?> linkPreview(String url) async {
    asked.add(url);
    return null;
  }
}

void main() {
  testWidgets('bundled previews show as sent, an empty bundle shows none, and ours can be removed', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final timeline = _Timeline([
      TimelineEntry.event(_message(r'$theirs', own: false, bundled: const [_bundled])),
      TimelineEntry.event(_message(r'$removed', own: false, bundled: const [])),
      TimelineEntry.event(_message(r'$mine', own: true, bundled: const [_bundled])),
    ]);
    final media = _NoFetching();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
        home: HomeScreen(
          client: _Client(timeline),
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
    expect(find.text('Bundled by the sender'), findsNWidgets(2));
    expect(media.asked, isEmpty, reason: 'the homeserver isn\'t asked about bundled links');
    // Only our own message's card has the ✕.
    expect(find.byTooltip('Remove embeds'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove embeds'));
    await tester.pump();
    expect(timeline.removed, [r'$mine']);
  });
}
