import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/channel_hooks.dart';

import 'screenshots/fake_client.dart';

class _Client extends FakeClient {
  _Client({this.available = true, List<Hook>? hooks}) : hooks = hooks ?? [];

  final bool available;
  final List<Hook> hooks;
  final made = <String>[];

  @override
  Future<List<Hook>?> channelHooks({required String roomId}) async => available ? [...hooks] : null;

  @override
  Future<Hook> createWebhook({required String serverId, required String roomId, required String name}) async {
    if (name.length < 3) throw Exception("A webhook's name needs at least 3 characters.");
    made.add('webhook $name in $roomId of $serverId');
    final hook = Hook(
      id: 'w${hooks.length}',
      kind: HookKind.webhook,
      name: name,
      url: 'https://matrix.box.test/hookshot/webhook/secret',
      canEdit: true,
    );
    hooks.add(hook);
    return hook;
  }

  @override
  Future<Hook> createFeed({
    required String serverId,
    required String roomId,
    required String url,
    required String label,
  }) async {
    made.add('feed $url as $label');
    final hook = Hook(id: 'f${hooks.length}', kind: HookKind.feed, name: label, url: url, canEdit: true);
    hooks.add(hook);
    return hook;
  }

  @override
  Future<Hook> renameHook({required String roomId, required Hook hook, required String name}) async {
    final renamed = Hook(id: hook.id, kind: hook.kind, name: name, url: hook.url, canEdit: true);
    hooks[hooks.indexWhere((h) => h.id == hook.id)] = renamed;
    return renamed;
  }

  @override
  Future<void> removeHook({required String roomId, required String id}) async => hooks.removeWhere((h) => h.id == id);
}

Future<void> _open(WidgetTester tester, _Client client) async {
  tester.view.physicalSize = const Size(900, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: ChannelHooksPage(client: client, serverId: '!server', roomId: '!builds', channelName: '#builds'),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a webhook is made, its URL shown to copy, then renamed and deleted', (tester) async {
    final client = _Client();
    await _open(tester, client);
    expect(find.text('No webhooks yet.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('new-webhook')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('hook-name')), 'CI builds');
    await tester.tap(find.byKey(const ValueKey('hook-name-save')));
    await tester.pumpAndSettle();
    expect(client.made, ['webhook CI builds in !builds of !server']);
    expect(find.text('CI builds is ready'), findsOneWidget);
    expect(find.text('https://matrix.box.test/hookshot/webhook/secret'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('hook-w0')), findsOneWidget);
    expect(find.byTooltip('Copy URL'), findsOneWidget);

    await tester.tap(find.byTooltip('Rename webhook'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('hook-name')), 'Nightly');
    await tester.tap(find.byKey(const ValueKey('hook-name-save')));
    await tester.pumpAndSettle();
    expect(find.text('Nightly'), findsOneWidget);

    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Nightly?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(client.hooks, isEmpty);
    expect(find.text('No webhooks yet.'), findsOneWidget);
  });

  testWidgets('a refused name is said, and nothing is made', (tester) async {
    final client = _Client();
    await _open(tester, client);
    await tester.tap(find.byKey(const ValueKey('new-webhook')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('hook-name')), 'ci');
    await tester.tap(find.byKey(const ValueKey('hook-name-save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('at least 3 characters'), findsOneWidget);
    expect(client.hooks, isEmpty);
  });

  testWidgets('a feed is followed with its label', (tester) async {
    final client = _Client();
    await _open(tester, client);
    await tester.tap(find.byKey(const ValueKey('new-feed')));
    await tester.pumpAndSettle();
    final follow = find.byKey(const ValueKey('feed-follow'));
    expect(tester.widget<FilledButton>(follow).onPressed, isNull, reason: 'no address yet');
    await tester.enterText(find.byKey(const ValueKey('feed-url')), 'https://github.com/o/r/releases.atom');
    await tester.enterText(find.byKey(const ValueKey('feed-label')), 'Releases');
    await tester.pump();
    await tester.tap(follow);
    await tester.pumpAndSettle();
    expect(client.made, ['feed https://github.com/o/r/releases.atom as Releases']);
    expect(find.text('Releases'), findsOneWidget);
    expect(find.text('https://github.com/o/r/releases.atom'), findsOneWidget);
  });

  testWidgets("someone who can't change the channel sees its webhooks without URLs or buttons", (tester) async {
    final client = _Client(
      hooks: [const Hook(id: 'w', kind: HookKind.webhook, name: 'Alerts', canEdit: false)],
    );
    await _open(tester, client);
    expect(find.text('Alerts'), findsOneWidget);
    expect(find.text('Only those who can change the channel see its URL'), findsOneWidget);
    expect(find.byTooltip('Copy URL'), findsNothing);
    expect(find.byTooltip('Rename webhook'), findsNothing);
    expect(find.byTooltip('Delete'), findsNothing);
  });

  testWidgets('without hookshot, it says so', (tester) async {
    await _open(tester, _Client(available: false));
    expect(find.textContaining("doesn't run hookshot"), findsOneWidget);
    expect(find.byKey(const ValueKey('new-webhook')), findsNothing);
  });
}
