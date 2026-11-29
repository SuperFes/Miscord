import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/channel_list.dart';
import 'package:miscord/src/widgets/server_rail.dart';

final _none = Unread(notifications: BigInt.zero, highlights: BigInt.zero, hasUnread: false);

Channel _channel(String id, {bool unread = false, int mentions = 0, bool joined = true}) => Channel(
  roomId: id,
  name: id.substring(1),
  kind: ChannelKind.text,
  joined: joined,
  suggested: false,
  via: const [],
  unread: Unread(notifications: BigInt.from(mentions), highlights: BigInt.from(mentions), hasUnread: unread),
  notify: NotifyLevel.all,
);

Server _server() => Server(
  spaceId: '!server',
  name: 'Rustaceans',
  channels: [_channel('!rules')],
  categories: [
    Category(
      spaceId: '!text',
      name: 'Text',
      unread: _none,
      canManage: false,
      channels: [_channel('!general'), _channel('!memes', unread: true, mentions: 3)],
    ),
  ],
  unread: _none,
  muted: false,
  canManage: false,
  canInvite: false,
);

Future<void> _pump(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    theme: buildTheme(Brightness.dark),
    home: Scaffold(body: SizedBox(width: 300, child: child)),
  ),
);

void main() {
  testWidgets('a server\'s accent colour fills its selected channel', (tester) async {
    final plain = _server();
    final tinted = Server(
      spaceId: plain.spaceId,
      name: plain.name,
      channels: plain.channels,
      categories: plain.categories,
      unread: plain.unread,
      muted: false,
      canManage: false,
      canInvite: false,
      accentColor: '#eb459e',
    );
    await _pump(
      tester,
      ChannelList(server: tinted, selected: '!general', onSelect: (_) {}, activitySelected: false, onActivity: () {}),
    );
    final row = tester.widget<AnimatedContainer>(
      find.ancestor(of: find.text('general'), matching: find.byType(AnimatedContainer)).first,
    );
    expect((row.decoration! as ShapeDecoration).color, const Color(0xFFEB459E));
  });

  testWidgets('renders loose channels, category headers and mention badges', (tester) async {
    await _pump(
      tester,
      ChannelList(server: _server(), selected: null, onSelect: (_) {}, activitySelected: false, onActivity: () {}),
    );
    expect(find.text('Rustaceans'), findsOneWidget);
    expect(find.text('rules'), findsOneWidget);
    expect(find.text('TEXT'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('Activity'), findsOneWidget);
  });

  testWidgets('collapsing a category keeps unread and selected channels visible', (tester) async {
    await _pump(
      tester,
      ChannelList(server: _server(), selected: null, onSelect: (_) {}, activitySelected: false, onActivity: () {}),
    );
    await tester.tap(find.text('TEXT'));
    await tester.pumpAndSettle();
    expect(find.text('general'), findsNothing);
    expect(find.text('memes'), findsOneWidget);
  });

  testWidgets('tapping a channel reports it', (tester) async {
    Channel? picked;
    await _pump(
      tester,
      ChannelList(
        server: _server(),
        selected: null,
        onSelect: (c) => picked = c,
        activitySelected: false,
        onActivity: () {},
      ),
    );
    await tester.tap(find.text('general'));
    expect(picked?.roomId, '!general');
  });

  test('server initials', () {
    expect(initials('Rust Programming Language'), 'RPL');
    expect(initials('matrix'), 'M');
    expect(initials('!abc:server'), 'AS');
    expect(initials('Nieminen (Joseph, he/him)'), 'NJH');
  });
}
