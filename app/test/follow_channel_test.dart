import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/follow_channel.dart';

final _none = Unread(notifications: BigInt.zero, highlights: BigInt.zero, hasUnread: false);

Channel _ch(String id, {bool announcement = false, bool voice = false, bool joined = true}) => Channel(
  roomId: id,
  name: id.substring(1),
  kind: voice ? ChannelKind.voice : ChannelKind.text,
  joined: joined,
  suggested: false,
  via: const [],
  unread: _none,
  notify: NotifyLevel.all,
  private: false,
  announcement: announcement,
  nsfw: false,
  stage: false,
);

Server _server(String id, List<Channel> channels) => Server(
  spaceId: id,
  name: id.substring(1),
  channels: channels,
  categories: const [],
  unread: _none,
  muted: false,
  canManage: true,
  canInvite: true,
  shareable: true,
  joinRequests: 0,
);

void main() {
  final cafe = _server('!cafe', [_ch('!general'), _ch('!news', announcement: true), _ch('!lounge', voice: true)]);
  final club = _server('!club', [_ch('!chat'), _ch('!away', joined: false)]);

  Future<List<(String, String)>> open(WidgetTester tester, {Object? fails}) async {
    final asked = <(String, String)>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: FollowChannelDialog(
            source: 'Game Night #news',
            servers: [cafe, club],
            onFollow: (server, room) async {
              asked.add((server, room));
              if (fails != null) throw fails;
            },
          ),
        ),
      ),
    );
    return asked;
  }

  test('only text channels we are in can take the reposts', () {
    expect(followTargets(cafe).map((c) => c.roomId), ['!general', '!news']);
    expect(followTargets(club).map((c) => c.roomId), ['!chat']);
  });

  testWidgets('our own announcements channel is picked first, and follows go where picked', (tester) async {
    final asked = await open(tester);
    expect(find.text('Follow Game Night #news'), findsOneWidget);
    expect(find.text('#news'), findsOneWidget, reason: 'its announcements channel, before #general');
    await tester.tap(find.byKey(const ValueKey('follow-confirm')));
    await tester.pumpAndSettle();
    expect(asked, [('!cafe', '!news')]);
  });

  testWidgets('another server brings its own channels', (tester) async {
    final asked = await open(tester);
    await tester.tap(find.byKey(const ValueKey('follow-server')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('club').last);
    await tester.pumpAndSettle();
    expect(find.text('#chat'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('follow-confirm')));
    await tester.pumpAndSettle();
    expect(asked, [('!club', '!chat')]);
  });

  testWidgets('a refusal is said and the dialog stays', (tester) async {
    await open(tester, fails: Exception('This channel is encrypted, so it can\'t be followed.'));
    await tester.tap(find.byKey(const ValueKey('follow-confirm')));
    await tester.pumpAndSettle();
    expect(find.textContaining('so it can\'t be followed'), findsOneWidget);
    expect(find.byType(FollowChannelDialog), findsOneWidget);
  });
}
