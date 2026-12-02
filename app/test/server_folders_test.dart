import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/appearance_sync.dart' show AccountSettings;
import 'package:miscord/src/media.dart';
import 'package:miscord/src/server_folders.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/server_rail.dart';

import 'screenshots/fake_client.dart';

final _servers = sampleServers.servers.take(4).toList();

class _Account implements AccountSettings {
  final arriving = StreamController<String>();
  final saved = <String>[];

  @override
  Stream<String> watch() => arriving.stream;

  @override
  Future<void> save(String json) async => saved.add(json);
}

/// The rail with the first four sample servers and [folders], kept as the
/// rail changes them; moves are recorded.
Future<({List<(String, String?)> moves, List<ServerFolder> Function() folders})> _rail(
  WidgetTester tester, {
  List<ServerFolder> folders = const [],
}) async {
  final moves = <(String, String?)>[];
  var kept = folders;
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(() => openFolders.value = const {});
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
      home: MediaScope(
        cache: MediaCache(FixtureMedia()),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              height: 900,
              child: StatefulBuilder(
                builder: (context, setState) => ServerRail(
                  servers: _servers,
                  folders: kept,
                  onFoldersChanged: (next) async => setState(() => kept = next),
                  selected: null,
                  onSelect: (_) {},
                  onAddServer: () {},
                  onMoveServer: (id, before) async => moves.add((id, before)),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return (moves: moves, folders: () => kept);
}

Finder _icon(String tooltip) => find.byWidgetPredicate((w) => w is RailIcon && w.tooltip == tooltip);

Future<void> _drag(WidgetTester tester, Offset from, Offset to) async {
  final drag = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
  await drag.moveBy(const Offset(0, 20));
  await tester.pump();
  await drag.moveTo(to);
  await tester.pump();
  await drag.up();
  await tester.pump();
}

void main() {
  final [a, b, c, d] = [for (final s in _servers) s.spaceId];

  group('folders', () {
    test('two servers make a folder, and one left alone ends it', () {
      final made = foldersMerging(const [], c, a, id: 'f');
      expect(made.single.servers, [a, c]);
      final three = foldersMerging(made, d, a);
      expect(three.single.servers, [a, d, c], reason: 'just after the one dropped on');
      expect(foldersWithout(three, d).single.servers, [a, c]);
      expect(foldersWithout(made, c), isEmpty);
      // Moved within its own folder, it keeps the folder.
      expect(foldersWithServerIn(made, a, 'f').single.servers, [c, a]);
      expect(foldersWithServerIn(three, c, 'f', before: a).single.servers, [c, a, d]);
    });

    test('a folder sits where its first server is, and leaves out what we left', () {
      final folders = [
        ServerFolder(id: 'f', servers: [d, b, '!left:example.org']),
      ];
      final items = railItems(_servers, folders);
      expect(items.map((i) => i.key), [a, 'folder:f', c]);
      final folder = items[1] as RailFolder;
      expect(folder.servers.map((s) => s.spaceId), [d, b], reason: 'its own order inside');
      expect(folder.anchor, b, reason: 'placed by the server order');
    });

    test('what the account has is read carefully', () {
      final read = parseFolders(
        jsonEncode({
          'folders': [
            {
              'id': 'f',
              'name': ' Games ',
              'color': 0x3ba55d,
              'servers': [a, b, a],
            },
            {
              'id': 'g',
              'color': -1,
              'servers': [b, c],
            },
            {'id': 'f', 'servers': <String>[]},
            'junk',
          ],
        }),
      );
      expect(read.map((f) => (f.id, f.name, f.color, f.servers.join(' '))), [
        ('f', 'Games', 0x3ba55d, '$a $b'),
        ('g', null, null, c),
      ]);
      expect(parseFolders('not json'), isEmpty);
      expect(parseFolders(encodeFolders(read)), read);
    });

    test('a change shows at once, is kept in the account, and follows other devices', () async {
      final account = _Account();
      final folders = ServerFolders(account);
      addTearDown(folders.dispose);
      final mine = [
        ServerFolder(id: 'f', servers: [a, b]),
      ];
      await folders.change(mine);
      expect(folders.value, mine);
      expect(parseFolders(account.saved.single), mine);
      account.arriving.add(encodeFolders(const []));
      await pumpEventQueue();
      expect(folders.value, isEmpty);
    });
  });

  testWidgets('a server dropped on another makes a folder there, which opens and closes', (tester) async {
    final rail = await _rail(tester);
    final [sa, _, sc, _] = _servers;
    // The third onto the middle of the first.
    await _drag(tester, tester.getCenter(_icon(sc.name!)), tester.getCenter(_icon(sa.name!)));
    final folder = rail.folders().single;
    expect(folder.servers, [a, c]);
    expect(rail.moves, [(c, b)], reason: 'next to it in the order, so the folder stays where the first was');

    // Closed, it's one icon named after its servers.
    final name = '${sa.name}, ${sc.name}';
    expect(_icon(name), findsOneWidget);
    expect(_icon(sa.name!), findsNothing);

    await tester.tap(_icon(name));
    await tester.pump();
    expect(openFolders.value, {folder.id});
    expect(_icon(sa.name!), findsOneWidget);
    expect(_icon(sc.name!), findsOneWidget);
    await tester.tap(_icon(name));
    await tester.pump();
    expect(_icon(sa.name!), findsNothing);
  });

  testWidgets('a folder is named and coloured in its settings, and ungrouped from its menu', (tester) async {
    final rail = await _rail(
      tester,
      folders: [
        ServerFolder(id: 'f', servers: [b, c]),
      ],
    );
    final [_, sb, sc, _] = _servers;
    await tester.tap(_icon('${sb.name}, ${sc.name}'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Folder settings'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Games');
    await tester.tap(find.byTooltip('#3ba55d'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(rail.folders().single, ServerFolder(id: 'f', name: 'Games', color: 0x3ba55d, servers: [b, c]));
    expect(_icon('Games'), findsOneWidget);

    await tester.tap(_icon('Games'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ungroup folder'));
    await tester.pumpAndSettle();
    expect(rail.folders(), isEmpty);
    expect(_icon(sb.name!), findsOneWidget);
  });

  testWidgets('servers move within an open folder, and out of it to the rail', (tester) async {
    openFolders.value = {'f'};
    final rail = await _rail(
      tester,
      folders: [
        ServerFolder(id: 'f', servers: [b, c, d]),
      ],
    );
    final [sa, _, sc, sd] = _servers;
    // The last onto the top of the first, inside the folder.
    final firstInFolder = _icon(_servers[1].name!);
    await _drag(tester, tester.getCenter(_icon(sd.name!)), tester.getTopLeft(firstInFolder) + const Offset(36, 8));
    expect(rail.folders().single.servers, [d, b, c]);

    // The middle one out, onto the top of the server above the folder.
    await _drag(tester, tester.getCenter(_icon(sc.name!)), tester.getTopLeft(_icon(sa.name!)) + const Offset(36, 4));
    expect(rail.folders().single.servers, [d, b]);
    expect(rail.moves.last, (c, a));

    // And from its menu.
    await tester.tap(_icon(sd.name!), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from folder'));
    await tester.pumpAndSettle();
    expect(rail.folders(), isEmpty, reason: 'one server is no folder');
  });
}
