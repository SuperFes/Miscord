import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/l10n.dart';
import 'package:miscord/src/rust/api/bot_commands.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/composer.dart';
import 'package:miscord/src/timeline/timeline_controller.dart';

import 'screenshots/fake_client.dart';

/// A room with a dice bot whose `remind` takes some text, a number and a
/// yes or no.
class _Bots extends FakeClient {
  @override
  Future<List<BotCommandInfo>> botCommands({required String roomId}) async => const [
    BotCommandInfo(
      bot: '@dice:example.org',
      name: 'remind',
      usage: '/remind {text} {minutes} {loud}',
      description: 'Reminds you',
      arguments: [
        BotArgument(
          name: 'text',
          kind: 'string',
          description: 'What to say',
          choices: [],
          variadic: false,
          optional: false,
        ),
        BotArgument(name: 'minutes', kind: 'integer', description: '', choices: [], variadic: false, optional: false),
        BotArgument(name: 'loud', kind: 'boolean', description: '', choices: [], variadic: false, optional: true),
      ],
    ),
  ];
}

/// The caret blinks, so the composer never settles.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late FakeTimeline timeline;
  final errors = <String>[];

  Future<void> pump(WidgetTester tester) async {
    errors.clear();
    timeline = FakeTimeline(const []);
    final controller = TimelineController(timeline)..later = (client: _Bots(), roomId: '!dev', thread: null);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        localizationsDelegates: L.localizationsDelegates,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: Composer(controller: controller, roomName: 'dev', onError: errors.add),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets("a bot's command, picked from /, asks for its arguments in a box each and sends them whole", (
    tester,
  ) async {
    await pump(tester);
    await tester.enterText(find.byType(TextField), '/rem');
    await settle(tester);
    await tester.tap(find.text('/remind {text} {minutes} {loud}'));
    await settle(tester);

    expect(find.byKey(const ValueKey('bot-command')), findsOneWidget);
    expect(find.text('/remind'), findsOneWidget);
    final text = find.byKey(const ValueKey('command-argument-text'));
    final minutes = find.byKey(const ValueKey('command-argument-minutes'));
    expect(text, findsOneWidget);
    expect(minutes, findsOneWidget);
    expect(find.text('What to say'), findsOneWidget);

    // Something missing: said, nothing sent.
    await tester.enterText(text, 'feed the cat');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.tap(find.byIcon(Icons.send_rounded));
    await settle(tester);
    expect(find.text('Needed'), findsOneWidget);
    expect(timeline.botCommands, isEmpty);

    await tester.enterText(minutes, '10');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await settle(tester);
    expect(timeline.botCommands, hasLength(1));
    final (bot, name, written, replyTo) = timeline.botCommands.single;
    expect((bot, name, replyTo), ('@dice:example.org', 'remind', null));
    expect(written, {'text': 'feed the cat', 'minutes': '10', 'loud': ''});
    expect(timeline.drafts, isEmpty, reason: 'not sent as text');
    expect(find.byKey(const ValueKey('bot-command')), findsNothing);
    expect(errors, isEmpty);
  });

  testWidgets('closing the boxes leaves an empty message box', (tester) async {
    await pump(tester);
    await tester.enterText(find.byType(TextField), '/rem');
    await settle(tester);
    await tester.tap(find.text('/remind {text} {minutes} {loud}'));
    await settle(tester);
    await tester.tap(
      find.descendant(of: find.byKey(const ValueKey('bot-command')), matching: find.byIcon(Icons.close_rounded)),
    );
    await settle(tester);
    expect(find.byKey(const ValueKey('bot-command')), findsNothing);
    expect(timeline.botCommands, isEmpty);
  });
}
