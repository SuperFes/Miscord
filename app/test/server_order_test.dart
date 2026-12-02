import 'dart:async';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/media.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/server_rail.dart';

import 'screenshots/fake_client.dart';

final _servers = sampleServers.servers.take(3).toList();

/// The rail with the first three sample servers; moves are recorded and
/// held until [release] completes, to see the dropped order meanwhile.
Future<List<(String, String?)>> _rail(
  WidgetTester tester, {
  required TargetPlatform platform,
  Completer<void>? release,
}) async {
  final moves = <(String, String?)>[];
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: platform),
      home: MediaScope(
        cache: MediaCache(FixtureMedia()),
        child: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              height: 800,
              child: ServerRail(
                servers: _servers,
                selected: null,
                onSelect: (_) {},
                onAddServer: () {},
                onMoveServer: (id, before) async {
                  moves.add((id, before));
                  await release?.future;
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return moves;
}

/// Server names top to bottom, by their tooltips.
List<String> _order(WidgetTester tester) {
  final tips = tester.widgetList<RailIcon>(find.byType(RailIcon)).map((r) => r.tooltip);
  final names = {for (final s in _servers) s.name!};
  return [
    for (final t in tips)
      if (names.contains(t)) t,
  ];
}

Finder _icon(Server s) => find.byWidgetPredicate((w) => w is RailIcon && w.tooltip == s.name);

void main() {
  testWidgets('a server dragged with the mouse lands where it\'s dropped, at once', (tester) async {
    final release = Completer<void>();
    final moves = await _rail(tester, platform: TargetPlatform.linux, release: release);
    final [a, b, c] = _servers;
    expect(_order(tester), [a.name, b.name, c.name]);

    // The last onto the top half of the first: before it.
    final from = tester.getCenter(_icon(c));
    final to = tester.getTopLeft(_icon(a)) + const Offset(36, 8);
    final drag = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    await drag.moveBy(const Offset(0, -20));
    await tester.pump();
    await drag.moveTo(to);
    await tester.pump();
    await drag.up();
    await tester.pump();
    expect(moves, [(c.spaceId, a.spaceId)]);
    expect(_order(tester), [c.name, a.name, b.name], reason: 'shown before it\'s kept');
    release.complete();
    await tester.pump();
  });

  testWidgets('dropped on the lower half of the last, a server goes last', (tester) async {
    final moves = await _rail(tester, platform: TargetPlatform.linux);
    final [a, _, c] = _servers;
    final from = tester.getCenter(_icon(a));
    final to = tester.getBottomLeft(_icon(c)) + const Offset(36, -8);
    final drag = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    await drag.moveBy(const Offset(0, 20));
    await tester.pump();
    await drag.moveTo(to);
    await tester.pump();
    await drag.up();
    await tester.pump();
    expect(moves, [(a.spaceId, null)]);
  });

  testWidgets('on a phone, servers are arranged from a server\'s menu until Done', (tester) async {
    final moves = await _rail(tester, platform: TargetPlatform.android);
    final [a, b, _] = _servers;
    expect(find.byTooltip('Done arranging'), findsNothing);
    await tester.longPress(_icon(a));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Arrange servers'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Done arranging'), findsOneWidget);

    // A short press picks it up.
    final drag = await tester.startGesture(tester.getCenter(_icon(b)));
    await tester.pump(const Duration(milliseconds: 200));
    await drag.moveTo(tester.getTopLeft(_icon(a)) + const Offset(36, 8));
    await tester.pump();
    await drag.up();
    await tester.pumpAndSettle();
    expect(moves, [(b.spaceId, a.spaceId)]);

    await tester.tap(find.byTooltip('Done arranging'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Done arranging'), findsNothing);
  });
}
