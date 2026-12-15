import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/composer.dart';
import 'package:miscord/src/timeline/timeline_controller.dart';
import 'package:miscord/src/widgets/lockdown.dart';

import 'screenshots/fake_client.dart';

class _Locking extends FakeClient {
  _Locking({this.canChange = true});

  final bool canChange;
  ServerLockdown state = const ServerLockdown(active: false, newcomersMinutes: 0, canChange: true);
  ({BigInt? until, int newcomers})? locked;
  var lifted = 0;

  @override
  Future<ServerLockdown> serverLockdown({required String serverId}) async => ServerLockdown(
    active: state.active,
    since: state.since,
    until: state.until,
    newcomersMinutes: state.newcomersMinutes,
    canChange: canChange,
  );

  @override
  Future<ServerLockdown> lockDown({required String serverId, BigInt? until, required int newcomersMinutes}) async {
    locked = (until: until, newcomers: newcomersMinutes);
    return state = ServerLockdown(
      active: true,
      since: BigInt.one,
      until: until,
      newcomersMinutes: newcomersMinutes,
      canChange: true,
    );
  }

  @override
  Future<void> liftLockdown({required String serverId}) async {
    lifted++;
    state = const ServerLockdown(active: false, newcomersMinutes: 0, canChange: true);
  }
}

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  home: Scaffold(body: Center(child: child)),
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  final now = DateTime(2026, 12, 14, 20);

  testWidgets('a server is locked down for a while and lifted', (tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _Locking();
    await tester.pumpWidget(_app(LockdownDialog(client: client, serverId: '!s', serverName: 'Keep', now: () => now)));
    await _settle(tester);
    expect(find.byKey(const ValueKey('lockdown-summary')), findsNothing);

    // Six hours, holding back those from the last hour (the default).
    await tester.tap(find.byKey(const ValueKey('lockdown-length')));
    await _settle(tester);
    await tester.tap(find.text('6 hours').last);
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('lockdown-start')));
    await _settle(tester);
    expect(client.locked?.until, BigInt.from(now.add(const Duration(hours: 6)).millisecondsSinceEpoch));
    expect(client.locked?.newcomers, 60);
    expect(find.text('Locked down until Dec 15, 02:00, newcomers from the last hour held back.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('lockdown-lift')));
    await _settle(tester);
    expect(client.lifted, 1);
    expect(find.byKey(const ValueKey('lockdown-summary')), findsNothing);
  });

  testWidgets('without the power to, it only says so', (tester) async {
    await tester.pumpWidget(
      _app(LockdownDialog(client: _Locking(canChange: false), serverId: '!s', serverName: 'Keep', now: () => now)),
    );
    await _settle(tester);
    expect(find.byKey(const ValueKey('lockdown-start')), findsNothing);
    expect(find.textContaining('Only those who can change'), findsOneWidget);
  });

  testWidgets('a newcomer held back sees why, and no box', (tester) async {
    final controller = TimelineController(FakeTimeline(const []));
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        Composer(
          controller: controller,
          roomName: 'general',
          onError: (e) => fail(e),
          lockedDown: true,
          lockedDownUntil: DateTime(2099, 3, 4, 5, 6),
        ),
      ),
    );
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('locked down until Mar 4, 05:06'), findsOneWidget);
  });

  test('the end of a lockdown reads as a time today, else a day and time', () {
    expect(lockdownEnd(DateTime(2026, 12, 14, 23, 5), now: now), '23:05');
    expect(lockdownEnd(DateTime(2026, 12, 16, 9, 0), now: now), 'Dec 16, 09:00');
    expect(
      lockdownSummary(const ServerLockdown(active: true, newcomersMinutes: 0, canChange: true), now: now),
      'Locked down until it\'s lifted, nobody held back.',
    );
  });
}
