import 'dart:async';

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/appearance_sync.dart';
import 'package:miscord/src/own_groups.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/channel_list.dart';

final _none = Unread(notifications: BigInt.zero, highlights: BigInt.zero, hasUnread: false);

Channel _channel(String id, {int mentions = 0}) => Channel(
  roomId: id,
  name: id.substring(1),
  kind: ChannelKind.text,
  joined: true,
  suggested: false,
  via: const [],
  unread: Unread(notifications: BigInt.from(mentions), highlights: BigInt.from(mentions), hasUnread: mentions > 0),
  notify: NotifyLevel.all,
  private: false,
  announcement: false,
  nsfw: false,
  stage: false,
);

/// A bridged workspace: everything loose but one category, ours to read.
Server _workspace({bool manage = false}) => Server(
  spaceId: '!slack',
  name: 'Work',
  channels: [_channel('!general'), _channel('!random'), _channel('!deploys', mentions: 2)],
  categories: [
    Category(
      spaceId: '!dms',
      name: 'People',
      unread: _none,
      canManage: false,
      private: false,
      channels: [_channel('!alex'), _channel('!sam')],
    ),
  ],
  unread: _none,
  muted: false,
  canManage: manage,
  canInvite: false,
  shareable: false,
  joinRequests: 0,
);

String _layout(Server s) => [
  ...s.channels.map((c) => c.name),
  for (final cat in s.categories) '${cat.name}{${cat.channels.map((c) => c.name).join(' ')}}',
].join(' ');

/// Account data kept in memory, as another device would see it.
class _Account implements AccountSettings {
  final saved = <String>[];
  final _changes = StreamController<String>.broadcast();
  bool fail = false;

  @override
  Stream<String> watch() => _changes.stream;

  @override
  Future<void> save(String json) async {
    if (fail) throw StateError('offline');
    saved.add(json);
    _changes.add(json);
  }
}

Future<void> _pump(WidgetTester tester, Server server, OwnGroups groups) => tester.pumpWidget(
  MaterialApp(
    theme: buildTheme(Brightness.dark),
    home: Scaffold(
      body: SizedBox(
        width: 300,
        child: ChannelList(
          server: server,
          ownGroups: groups,
          selected: null,
          onSelect: (_) {},
          activitySelected: false,
          onActivity: () {},
        ),
      ),
    ),
  ),
);

void main() {
  test('groups are kept by server, and read back as they were', () {
    final groups = {
      '!slack': [
        const OwnGroup(id: 'a', name: 'Team', rooms: ['!general', '!deploys']),
        const OwnGroup(id: 'b', name: 'Empty'),
      ],
      '!other': const <OwnGroup>[],
    };
    final json = encodeOwnGroups(groups);
    expect(parseOwnGroups(json), {'!slack': groups['!slack']});
    expect(parseOwnGroups('not json'), isEmpty);
    expect(parseOwnGroups('{"servers": {"!x": [{"name": "no id"}, {"id": "c", "name": "C", "rooms": [1, "!r"]}]}}'), {
      '!x': [
        const OwnGroup(id: 'c', name: 'C', rooms: ['!r']),
      ],
    });
  });

  test('a group takes its channels from wherever they were, in the server\'s order', () {
    final grouped = withOwnGroups(_workspace(), const [
      OwnGroup(id: 'a', name: 'Team', rooms: ['!sam', '!deploys', '!gone']),
      OwnGroup(id: 'b', name: 'Later'),
    ]);
    expect(_layout(grouped), 'general random Team{deploys sam} Later{} People{alex}');
    final team = grouped.categories.first;
    expect(team.spaceId, '${ownGroupPrefix}a');
    expect(team.canManage, isFalse);
    expect(team.unread.highlights, BigInt.from(2));
    final plain = _workspace();
    expect(withOwnGroups(plain, const []), same(plain));
  });

  test('putting a channel in a group takes it out of any other, and ungrouping lets them go', () async {
    final account = _Account();
    final groups = OwnGroups(account);
    await groups.create('!slack', 'Team', room: '!general');
    await groups.create('!slack', 'Ops', room: '!deploys');
    final team = groups.of('!slack').first.id;
    await groups.place('!slack', '!deploys', team);
    expect(groups.of('!slack').map((g) => '${g.name}: ${g.rooms.join(' ')}'), ['Team: !general !deploys', 'Ops: ']);
    await groups.place('!slack', '!general', null);
    await groups.rename('!slack', team, 'Core');
    await groups.ungroup('!slack', groups.of('!slack').last.id);
    expect(parseOwnGroups(account.saved.last)['!slack']!.map((g) => '${g.name}: ${g.rooms.join(' ')}'), [
      'Core: !deploys',
    ]);

    account.fail = true;
    final before = groups.value;
    await expectLater(groups.create('!slack', 'Nope'), throwsStateError);
    expect(groups.value, same(before), reason: 'a change that can\'t be kept goes back');
    groups.dispose();
  });

  testWidgets('a channel goes in a new group from its menu, and the group can be ungrouped', (tester) async {
    final account = _Account();
    final groups = OwnGroups(account);
    await _pump(tester, _workspace(), groups);

    await tester.tap(find.text('deploys'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Put in a group…'));
    await tester.pumpAndSettle();
    expect(find.text('Your groups are only for you, on all your devices.'), findsOneWidget);
    await tester.tap(find.text('New group…'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Alerts');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(groups.of('!slack').single.rooms, ['!deploys']);
    final headerY = tester.getTopLeft(find.text('Alerts')).dy;
    expect(tester.getTopLeft(find.text('deploys')).dy, greaterThan(headerY), reason: 'under its group');

    await tester.tap(find.text('Alerts'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ungroup'));
    await tester.pumpAndSettle();
    expect(groups.of('!slack'), isEmpty);
    expect(find.text('Alerts'), findsNothing);
    expect(find.text('deploys'), findsOneWidget);
    groups.dispose();
  });

  testWidgets('servers we arrange ourselves have categories instead, and no groups', (tester) async {
    final groups = OwnGroups(_Account());
    await groups.create('!slack', 'Team', room: '!general');
    await _pump(tester, _workspace(manage: true), groups);
    expect(find.text('Team'), findsNothing);
    await tester.tap(find.text('general'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('Put in a group…'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    groups.dispose();
  });
}
