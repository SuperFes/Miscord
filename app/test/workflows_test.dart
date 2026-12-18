import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart' show ServerBot;
import 'package:miscord/src/rust/api/workflows.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/workflows.dart';

import 'screenshots/fake_client.dart';

void main() {
  const channels = [('!lobby', 'lobby'), ('!mods', 'mods'), ('!apply', 'apply')];

  testWidgets('a welcome and a form are made with no code, and kept for the bot to run', (tester) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    List<Workflow>? saved;
    final added = <String>[];
    var botIn = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => WorkflowsDialog(
                client: FakeClient(),
                serverId: '!server',
                channels: channels,
                load: () async => const [],
                save: (w) async => saved = w,
                bots: () async => [
                  ServerBot(
                    userId: '@workflows:example.org',
                    name: 'Workflows',
                    description: '',
                    usage: '',
                    level: 0,
                    channels: botIn ? const ['!server'] : const [],
                  ),
                ],
                addBot: (id) async {
                  added.add(id);
                  botIn = true;
                },
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text("The Workflows bot isn't in this server yet."), findsOneWidget);
    await tester.tap(find.text('Add the bot'));
    await tester.pumpAndSettle();
    expect(added, ['@workflows:example.org']);
    expect(find.text("The Workflows bot is in 1 of this server's rooms."), findsOneWidget);
    expect(find.text('No workflows yet.'), findsOneWidget);

    // A welcome.
    await tester.tap(find.text('Add a workflow'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('When someone joins').last);
    await tester.pumpAndSettle();
    expect(find.text('{user} is who joined.'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Welcome');
    await tester.enterText(find.widgetWithText(TextField, 'What to post'), 'Welcome, {user}!');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('When someone joins · Posts in #lobby'), findsOneWidget);

    // A form whose answers go to the moderators.
    await tester.tap(find.text('Add a workflow'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('A form in a channel').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Applications');
    await tester.enterText(find.widgetWithText(TextField, 'Button'), 'Apply');
    await tester.enterText(find.widgetWithText(TextField, 'Question'), 'Why you?');
    await tester.tap(find.text('Add a field'));
    await tester.pump();
    expect(find.widgetWithText(TextField, 'Question'), findsNWidgets(2));
    await tester.enterText(find.widgetWithText(TextField, 'Question').last, 'Name');
    // Answers go to #mods.
    await tester.tap(find.text('#lobby').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('#mods').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'What to post'), '{user} applied:\n{answers}');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // Turned off for now, then kept.
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(saved, hasLength(2));
    final [welcome, form] = saved!;
    expect(welcome.name, 'Welcome');
    expect(welcome.enabled, isFalse);
    expect(welcome.when, const WorkflowWhen.join());
    expect(welcome.postRoom, '!lobby');
    expect(welcome.postText, 'Welcome, {user}!');
    expect(form.postRoom, '!mods');
    final when = form.when as WorkflowWhen_Form;
    expect(when.room, '!lobby', reason: 'the form goes in the first channel unless picked');
    expect(when.button, 'Apply');
    expect([for (final f in when.fields) f.label], ['Why you?', 'Name']);
  });

  testWidgets('a schedule says when, in a line', (tester) async {
    late String summary;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            summary = workflowSummary(
              context,
              const Workflow(
                id: 'w',
                name: 'Standup',
                enabled: true,
                when: WorkflowWhen.schedule(weekly: true, weekday: 0, time: '09:00', tz: 'Europe/Berlin'),
                postRoom: '!team',
                postText: 'Go',
              ),
              (id) => '#team',
            );
            return const SizedBox();
          },
        ),
      ),
    );
    expect(summary, 'Every Monday at 09:00 · Posts in #team');
  });

  testWidgets('a follow says what it follows, and its editor keeps it with no text to write', (tester) async {
    const follow = Workflow(
      id: 'w4',
      name: 'Following Game Night #news',
      enabled: true,
      when: WorkflowWhen.follow(room: '!news', server: '!gn', via: ['other.org'], source: 'Game Night #news'),
      postRoom: '!lobby',
      postText: '',
    );
    late String summary;
    Workflow? edited;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) {
            summary = workflowSummary(context, follow, (id) => '#lobby');
            return TextButton(
              onPressed: () async => edited = await showDialog<Workflow>(
                context: context,
                builder: (_) => const WorkflowEditor(workflow: follow, channels: channels),
              ),
              child: const Text('open'),
            );
          },
        ),
      ),
    );
    expect(summary, 'Following Game Night #news · Posts in #lobby');
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Each new message in Game Night #news'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget, reason: 'its name only: reposts say where they come from');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(edited?.when, follow.when);
    expect(edited?.postRoom, '!lobby');
  });

  testWidgets("a game server's editor asks the game, address and name, and no text", (tester) async {
    const fresh = Workflow(
      id: '',
      name: '',
      enabled: true,
      when: WorkflowWhen.gameServer(game: 'minecraft', address: '', name: ''),
      postRoom: '!lobby',
      postText: '',
    );
    Workflow? edited;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => edited = await showDialog<Workflow>(
              context: context,
              builder: (_) => const WorkflowEditor(workflow: fresh, channels: channels),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Game server status'), findsOneWidget);
    expect(find.text('Workflow text'), findsNothing);
    await tester.tap(find.text('Steam (A2S)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('27015 if left out'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('game-address')), ' 203.0.113.5:27016 ');
    await tester.enterText(find.byKey(const ValueKey('game-name')), 'Friday CS');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(
      edited?.when,
      const WorkflowWhen.gameServer(game: 'source', address: '203.0.113.5:27016', name: 'Friday CS'),
    );
    final summary = workflowSummary(tester.element(find.text('open')), edited!, (id) => '#lobby');
    expect(summary, 'Status of Friday CS · Posts in #lobby');
  });

  testWidgets("a live alert's editor asks the platform, channel and name", (tester) async {
    const fresh = Workflow(
      id: '',
      name: '',
      enabled: true,
      when: WorkflowWhen.live(platform: 'twitch', channel: '', name: ''),
      postRoom: '!lobby',
      postText: '',
    );
    Workflow? edited;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => edited = await showDialog<Workflow>(
              context: context,
              builder: (_) => const WorkflowEditor(workflow: fresh, channels: channels),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Live alert'), findsOneWidget);
    expect(find.textContaining('{title}'), findsOneWidget, reason: 'what the text may say');
    await tester.tap(find.text('YouTube'));
    await tester.pumpAndSettle();
    expect(find.textContaining('@handle'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('live-channel')), ' @sam ');
    await tester.enterText(find.byKey(const ValueKey('live-name')), 'Sam');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(edited?.when, const WorkflowWhen.live(platform: 'youtube', channel: '@sam', name: 'Sam'));
    final summary = workflowSummary(tester.element(find.text('open')), edited!, (id) => '#lobby');
    expect(summary, 'When Sam goes live on YouTube · Posts in #lobby');
  });

  testWidgets('live alert keys go to the bot, are never shown again, and can be forgotten', (tester) async {
    final asked = <(String?, String?, String?, bool, bool)>[];
    var set = const WorkflowKeys(twitch: false, youtube: false);
    Future<WorkflowKeys> ask(String? id, String? secret, String? youtube, bool forgetTwitch, bool forgetYoutube) async {
      asked.add((id, secret, youtube, forgetTwitch, forgetYoutube));
      set = WorkflowKeys(
        twitch: !forgetTwitch && (set.twitch || (id != null && secret != null)),
        youtube: !forgetYoutube && (set.youtube || youtube != null),
      );
      return set;
    }

    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(body: WorkflowKeysDialog(ask: ask)),
      ),
    );
    await tester.pumpAndSettle();
    // Asked only which are set, on opening.
    expect(asked, [(null, null, null, false, false)]);
    expect(find.text('Not set'), findsNWidgets(2));

    await tester.enterText(find.byKey(const ValueKey('twitch-id')), ' cid ');
    await tester.enterText(find.byKey(const ValueKey('twitch-secret')), 's3cret');
    await tester.tap(find.byKey(const ValueKey('keys-save')));
    await tester.pumpAndSettle();
    expect(asked.last, ('cid', 's3cret', null, false, false));
    expect(find.text('Set'), findsOneWidget);
    // Not kept on screen once sent.
    expect(tester.widget<TextField>(find.byKey(const ValueKey('twitch-secret'))).controller!.text, isEmpty);

    await tester.tap(find.text('Forget'));
    await tester.pumpAndSettle();
    expect(asked.last, (null, null, null, true, false));
    expect(find.text('Not set'), findsNWidgets(2));
  });
}
