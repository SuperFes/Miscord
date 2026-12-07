import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/composer.dart';
import 'package:miscord/src/timeline/timeline_controller.dart';
import 'package:miscord/src/widgets/automod.dart';

import 'screenshots/fake_client.dart';

class _Moderating extends FakeClient {
  ({bool enabled, List<AutoModRule> rules, String? alertRoom})? saved;
  ({String? rules, int wait})? gate;
  final addedBots = <String>[];

  @override
  Future<ServerAutoMod> serverAutomod({required String serverId}) async =>
      const ServerAutoMod(enabled: true, rules: [], gateWaitMinutes: 0);

  @override
  Future<List<ServerBot>> serverBots({required String serverId}) async => [
    ServerBot(
      userId: '@automod:example.org',
      name: 'AutoMod',
      description: '',
      usage: '',
      level: 50,
      channels: const [],
    ),
  ];

  @override
  Future<void> addBotEverywhere({required String serverId, required String userId}) async => addedBots.add(userId);

  @override
  Future<void> setServerAutomod({
    required String serverId,
    required bool enabled,
    required List<AutoModRule> rules,
    String? alertRoom,
  }) async => saved = (enabled: enabled, rules: rules, alertRoom: alertRoom);

  @override
  Future<void> setJoinGate({required String serverId, String? rules, required int waitMinutes}) async =>
      gate = (rules: rules, wait: waitMinutes);
}

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
  home: Scaffold(
    body: Align(alignment: Alignment.bottomCenter, child: child),
  ),
);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('a newcomer reads the rules and agrees before the box appears', (tester) async {
    final controller = TimelineController(FakeTimeline(const []));
    addTearDown(controller.dispose);
    var agreed = 0;
    await tester.pumpWidget(
      _app(
        Composer(
          controller: controller,
          roomName: 'general',
          onError: (e) => fail(e),
          joinGate: const GateStatus(rules: '1. **Be kind.**', agreed: false),
          onAgree: () async => agreed++,
        ),
      ),
    );
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('agree to its rules'), findsOneWidget);
    await tester.tap(find.text('Read the rules'));
    await _settle(tester);
    expect(find.text('Be kind.'), findsOneWidget);
    await tester.tap(find.text('I agree'));
    await _settle(tester);
    expect(agreed, 1);

    await tester.pumpWidget(
      _app(
        Composer(
          controller: controller,
          roomName: 'general',
          onError: (e) => fail(e),
          joinGate: const GateStatus(rules: 'x', agreed: true),
        ),
      ),
    );
    expect(find.byType(TextField), findsOneWidget, reason: 'agreed, no wait: the box is back');
  });

  testWidgets('AutoMod\'s settings: add the bot, a rule, the join gate; saved', (tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _Moderating();
    await tester.pumpWidget(
      _app(AutoModDialog(client: client, serverId: '!s', channels: const [('!mods', 'mod-log')])),
    );
    await _settle(tester);
    await tester.tap(find.text('Add AutoMod'));
    await _settle(tester);
    expect(client.addedBots, ['@automod:example.org']);

    await tester.tap(find.text('Add a rule'));
    await _settle(tester);
    await tester.tap(find.text('Blocked words'));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).at(1), 'heck\nscam*');
    await tester.tap(find.text('Warn them'));
    await tester.tap(find.text('Done'));
    await _settle(tester);
    expect(find.textContaining('heck, scam*'), findsOneWidget);

    await tester.tap(find.text('Newcomers agree to the rules first'));
    await _settle(tester);
    await tester.enterText(find.byType(TextField).last, 'Be nice.');
    await tester.tap(find.text('Save'));
    await _settle(tester);
    expect(client.saved!.rules.single.words, ['heck', 'scam*']);
    expect(client.saved!.rules.single.action, AutoModAction.warn);
    expect(client.gate, (rules: 'Be nice.', wait: 0));
  });
}
