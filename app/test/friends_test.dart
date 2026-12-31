import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/presence.dart';
import 'package:miscord/src/rust/api/client.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/active_now.dart';
import 'package:miscord/src/widgets/friends_view.dart';
import 'package:miscord/src/widgets/home_list.dart';
import 'package:miscord/src/widgets/notify_menu.dart';
import 'package:miscord/src/widgets/playing_now.dart';

final _none = Unread(notifications: BigInt.zero, highlights: BigInt.zero, hasUnread: false);

RoomSummary _dm(String id, String name, String partner) => RoomSummary(
  roomId: id,
  name: name,
  unread: _none,
  notify: NotifyLevel.all,
  pinned: false,
  memberCount: BigInt.two,
  dmPartner: partner,
);

Friend _friend(String user, String room, FriendStanding standing) =>
    Friend(userId: user, roomId: room, standing: standing, since: BigInt.one);

const _request = Invite(
  roomId: '!asked',
  name: 'Kai',
  isServer: false,
  isDirect: true,
  inviterId: '@kai:x',
  inviterName: 'Kai',
  request: true,
  friendRequest: true,
  filtered: false,
);

ServerList _list({List<Friend> friends = const [], List<Invite> invites = const []}) => ServerList(
  servers: const [],
  orphans: const [],
  directMessages: [_dm('!mira', 'Mira', '@mira:x'), _dm('!ash', 'Ash', '@ash:x'), _dm('!lee', 'Lee', '@lee:x')],
  closedDirectMessages: const [],
  pinnedDms: const [],
  invites: invites,
  friends: friends,
  appChats: const [],
);

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  home: Scaffold(body: child),
);

void main() {
  test('rows are named after their DM, with invites as requests', () {
    final rows = friendRows(_list(friends: [_friend('@mira:x', '!mira', FriendStanding.friends)], invites: [_request]));
    expect(
      [for (final r in rows) (r.name, r.standing)],
      [('Mira', FriendStanding.friends), ('Kai', FriendStanding.received)],
    );
    expect(rows.last.invite?.roomId, '!asked');
    expect(friendRequestsWaiting(_list(invites: [_request])), 1);
  });

  testWidgets('pending requests: accept, ignore and cancel', (tester) async {
    final calls = <String>[];
    final list = _list(
      friends: [
        _friend('@mira:x', '!mira', FriendStanding.friends),
        _friend('@ash:x', '!ash', FriendStanding.received),
        _friend('@lee:x', '!lee', FriendStanding.sent),
      ],
      invites: [_request],
    );
    await tester.pumpWidget(
      _app(
        FriendsView(
          list: list,
          calls: FriendCalls(
            add: (u) async {
              calls.add('add $u');
              return '!dm';
            },
            acceptInvite: (r) async => calls.add('accept $r'),
            remove: (u) async => calls.add('remove $u'),
            declineInvite: (r) async => calls.add('decline $r'),
            search: (_) async => const [],
          ),
          onMessage: (_, _) {},
        ),
      ),
    );
    // Requests wait, so it opens on them, those to us first.
    expect(find.text('PENDING — 3'), findsOneWidget);
    expect(find.text('Pending · 2'), findsOneWidget);
    final names = tester.widgetList<Text>(find.textContaining(RegExp(r'^(Ash|Kai|Lee)$'))).map((t) => t.data);
    expect(names, ['Ash', 'Kai', 'Lee']);

    Future<void> tap(String who, String tip) async {
      await tester.tap(find.descendant(of: find.byKey(ValueKey('friend-$who')), matching: find.byTooltip(tip)));
      await tester.pump();
    }

    await tap('@ash:x', 'Accept');
    await tap('@kai:x', 'Accept');
    await tap('@kai:x', 'Ignore');
    await tap('@lee:x', 'Cancel');
    expect(calls, ['add @ash:x', 'accept !asked', 'decline !asked', 'remove @lee:x']);

    // Everyone, then: the one friend.
    await tester.tap(find.text('All'));
    await tester.pump();
    expect(find.text('ALL FRIENDS — 1'), findsOneWidget);
    expect(find.text('Mira'), findsOneWidget);
  });

  testWidgets('adding by Matrix ID', (tester) async {
    final asked = <String>[];
    await tester.pumpWidget(
      _app(
        FriendsView(
          list: _list(),
          calls: FriendCalls(
            add: (u) async {
              asked.add(u);
              return '!dm';
            },
            acceptInvite: (_) async {},
            remove: (_) async {},
            declineInvite: (_) async {},
            search: (_) async => const [Profile(userId: '@kai:x', displayName: 'Kai')],
          ),
          onMessage: (_, _) {},
        ),
      ),
    );
    expect(find.text('No friends yet'), findsNothing);
    await tester.tap(find.text('Add friend'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), '@kai:x');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('found-@kai:x')), findsOneWidget);
    await tester.tap(find.text('Send friend request'));
    await tester.pump();
    expect(asked, ['@kai:x']);
    expect(find.text('Friend request sent to @kai:x.'), findsOneWidget);
  });

  testWidgets('Home: Friends with its requests, kept out of invites', (tester) async {
    await tester.pumpWidget(
      _app(
        SizedBox(
          width: 300,
          child: HomeList(
            list: _list(invites: [_request]),
            selected: null,
            onOpen: (_) {},
            onInvite: (_) {},
            onAccept: (_) async {},
            onDecline: (_) async {},
            onNewMessage: () {},
            notify: NotifyActions(
              setLevel: (_, _) {},
              markRead: (_) {},
              setServerLevel: (_, _) {},
              markServerRead: (_) {},
            ),
            onFriends: () {},
          ),
        ),
      ),
    );
    expect(find.text('Friends'), findsOneWidget);
    expect(find.textContaining('Message requests'), findsNothing);
    expect(find.textContaining('Invites'), findsNothing);
  });

  group('Active now', () {
    final friends = friendRows(
      _list(
        friends: [
          _friend('@mira:x', '!mira', FriendStanding.friends),
          _friend('@ash:x', '!ash', FriendStanding.friends),
          _friend('@lee:x', '!lee', FriendStanding.friends),
        ],
      ),
    );
    const track = PlayingNow(game: false, live: false, name: 'Oxygène', artist: 'Jarre');
    final cards = {
      '@mira:x': const UserCard(links: [], playing: [track], userId: '@mira:x', themeColors: []),
      '@ash:x': const UserCard(links: [], playing: [], userId: '@ash:x', themeColors: []),
    };

    test('who plays, listens or is in a call', () {
      final active = activeFriends(friends, cards, {
        '!voice': ['@ash:x', '@someone:x'],
      });
      expect(
        [for (final a in active) (a.friend.name, a.playing.length, a.voiceRoom)],
        [('Mira', 1, null), ('Ash', 0, '!voice')],
      );
    });

    testWidgets('asks their profiles and shows what they\'re up to', (tester) async {
      final asked = <String>[];
      await tester.pumpWidget(
        _app(
          ActiveNow(
            friends: friends,
            card: (u) async {
              asked.add(u);
              return cards[u] ?? UserCard(links: const [], playing: const [], userId: u, themeColors: const []);
            },
            roomName: (_) => null,
          ),
        ),
      );
      await tester.pump();
      expect(asked, unorderedEquals(['@mira:x', '@ash:x', '@lee:x']));
      expect(find.text('Listening to Oxygène by Jarre'), findsOneWidget);
      // Asked again a minute on.
      await tester.pump(const Duration(minutes: 1));
      expect(asked, hasLength(6));
    });

    testWidgets('where the server keeps presence, only friends online are asked, and one coming on at once', (
      tester,
    ) async {
      final client = _PresenceClient();
      final presence = PresenceStore(client);
      addTearDown(presence.dispose);
      final asked = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: PresenceScope(
            store: presence,
            child: Scaffold(
              body: ActiveNow(
                friends: friends,
                card: (u) async {
                  asked.add(u);
                  return cards[u] ?? UserCard(links: const [], playing: const [], userId: u, themeColors: const []);
                },
                roomName: (_) => null,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(asked, unorderedEquals(['@mira:x', '@ash:x', '@lee:x']), reason: 'everyone at first');
      client.heard([
        const UserPresence(userId: '@mira:x', activity: Activity.online, currentlyActive: true),
        const UserPresence(userId: '@ash:x', activity: Activity.offline, currentlyActive: false),
        const UserPresence(userId: '@lee:x', activity: Activity.offline, currentlyActive: false),
      ]);
      await tester.pump();
      asked.clear();
      await tester.pump(const Duration(minutes: 1));
      expect(asked, ['@mira:x']);

      asked.clear();
      client.heard([const UserPresence(userId: '@lee:x', activity: Activity.idle, currentlyActive: false)]);
      await tester.pump();
      expect(asked, ['@lee:x']);

      // Gone offline: not up to anything, whatever their profile said.
      client.heard([const UserPresence(userId: '@mira:x', activity: Activity.offline, currentlyActive: false)]);
      await tester.pump();
      expect(find.text('Listening to Oxygène by Jarre'), findsNothing);
      await tester.pump(const Duration(seconds: 1));
    });
  });

  testWidgets('join a game, listen along, or find the track', (tester) async {
    final opened = <Uri>[];
    var joined = 0;
    await tester.pumpWidget(
      _app(
        Column(
          children: [
            PlayingActions(
              playing: const PlayingNow(game: true, live: false, name: 'Lethal Company', join: '4242'),
              onJoin: () => joined++,
              open: opened.add,
            ),
            PlayingActions(
              playing: const PlayingNow(game: true, live: false, name: 'Celeste'),
              onJoin: () => joined++,
              open: opened.add,
            ),
            PlayingActions(
              playing: const PlayingNow(
                game: false,
                live: false,
                name: 'Song',
                link: 'https://open.spotify.com/track/1',
              ),
              open: opened.add,
            ),
            PlayingActions(
              playing: const PlayingNow(game: false, live: false, name: 'Oxygène', artist: 'Jarre'),
              open: opened.add,
            ),
          ],
        ),
      ),
    );
    // Only the game that can be joined offers it.
    expect(find.text('Join'), findsOneWidget);
    await tester.tap(find.text('Join'));
    expect(joined, 1);
    await tester.tap(find.text('Listen along'));
    await tester.tap(find.text('Find it'));
    await tester.pumpAndSettle();
    expect(find.text('On Spotify'), findsOneWidget);
    await tester.tap(find.text('On YouTube Music'));
    await tester.pumpAndSettle();
    expect(opened, [
      Uri.parse('https://open.spotify.com/track/1'),
      Uri.https('music.youtube.com', '/search', {'q': 'Oxygène Jarre'}),
    ]);
  });
}

class _PresenceClient implements MiscordClient {
  final _presence = StreamController<List<UserPresence>>.broadcast();

  void heard(List<UserPresence> batch) => _presence.add(batch);

  @override
  String? userId() => '@me:x';

  @override
  Stream<List<UserPresence>> watchPresence() => _presence.stream;

  @override
  Future<PresenceStatus> presenceStatus() async => PresenceStatus.online;

  @override
  Future<BigInt?> notificationsPausedUntil() async => null;

  @override
  Future<void> trackPresence({required List<String> userIds}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
