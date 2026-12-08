import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/emoji.dart' show emojiForGlyph;
import 'package:miscord/src/rust/api/types.dart' show SuperReaction;
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/message_tile.dart' show MessageTile;
import 'package:miscord/src/timeline/super_reactions.dart';
import 'package:miscord/src/widgets/emoji_picker.dart' show EmojiGrid;

import 'screenshots/fake_client.dart';

void main() {
  test('each super reaction bursts once, ours as we send it', () async {
    final supers = SuperReactions('@me:example.org');
    final bursts = <String>[];
    supers.bursts.listen((r) => bursts.add('${r.sender} ${r.key}'));
    supers.sent(r'$m', '🎉');
    // The same one, back from the server.
    supers.add(
      const SuperReaction(roomId: '!r', eventId: r'$m', key: '🎉', sender: '@me:example.org', upgraded: false),
    );
    supers.add(
      const SuperReaction(roomId: '!r', eventId: r'$m', key: '🎉', sender: '@ash:example.org', upgraded: false),
    );
    await Future<void>.delayed(Duration.zero);
    expect(bursts, ['@me:example.org 🎉', '@ash:example.org 🎉']);
    expect(supers.isSuper(r'$m', '🎉'), isTrue);
    expect(supers.isSuper(r'$m', '🔥'), isFalse);
    expect(supers.isSuper(r'$other', '🎉'), isFalse);
  });

  test('super reactions from before are remembered without bursting', () async {
    final supers = SuperReactions('@me:example.org');
    final bursts = <String>[];
    final redraw = <Set<String>>[];
    supers.bursts.listen((r) => bursts.add(r.key));
    supers.remembered.listen(redraw.add);
    const old = SuperReaction(roomId: '!r', eventId: r'$m', key: '🎉', sender: '@ash:example.org', upgraded: false);
    supers.remember([old]);
    supers.remember([old]);
    await Future<void>.delayed(Duration.zero);
    expect(bursts, isEmpty);
    expect(redraw, [
      {r'$m'},
    ]);
    expect(supers.isSuper(r'$m', '🎉'), isTrue);
  });

  Future<FakeClient> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = FakeClient();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
        home: HomeScreen(
          client: client,
          media: FixtureMedia(),
          onSessionChanged: () {},
          onLogout: () {},
          initialServer: '!haven',
          initialRoom: '!miscord',
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    return client;
  }

  testWidgets('reactions that were super stay so when the channel opens again', (tester) async {
    FakeTimeline.kept = [
      const SuperReaction(
        roomId: '!miscord',
        eventId: r'$shipit',
        key: '🚀',
        sender: '@kai:example.org',
        upgraded: false,
      ),
    ];
    addTearDown(() => FakeTimeline.kept = []);
    await open(tester);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump();
    expect(find.byTooltip(RegExp(r'Super reaction · ')), findsOneWidget);
    expect(find.byType(SuperBurst), findsNothing);
  });

  testWidgets('a super reaction bursts over its message and its reaction sparkles', (tester) async {
    final client = await open(tester);
    expect(find.byType(SuperBurst), findsNothing);
    client.superReactions.add(
      const SuperReaction(
        roomId: '!miscord',
        eventId: r'$shipit',
        key: '🚀',
        sender: '@kai:example.org',
        upgraded: false,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(SuperBurst), findsOneWidget);
    expect(find.byTooltip(RegExp(r'Super reaction · ')), findsOneWidget);
    await tester.pump(SuperBurst.duration);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(SuperBurst), findsNothing);
    expect(tester.takeException(), isNull);

    // Joining in on it sends ours as super too, bursting at once.
    FakeTimeline.superSent.clear();
    await tester.tap(find.byTooltip(RegExp(r'Super reaction · ')));
    await tester.pump();
    expect(FakeTimeline.superSent, [(r'$shipit', '🚀')]);
    await tester.pump();
    expect(find.byType(SuperBurst), findsOneWidget);
    await tester.pump(SuperBurst.duration);
    await tester.pump();
  });

  testWidgets('a super reaction with an emoji not on the message yet waits for its reaction to show', (tester) async {
    final client = await open(tester);
    client.superReactions.add(
      const SuperReaction(
        roomId: '!miscord',
        eventId: r'$shipit',
        key: '🎉',
        sender: '@kai:example.org',
        upgraded: false,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(SuperBurst), findsNothing, reason: 'its reaction first, then the burst from it');
    // The reaction never came: it bursts anyway.
    await tester.pump(MessageTile.burstWait);
    await tester.pump();
    expect(find.byType(SuperBurst), findsOneWidget);
    await tester.pump(SuperBurst.duration);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byType(SuperBurst), findsNothing);
  });

  testWidgets('a plain reaction made super levels up before it bursts', (tester) async {
    final client = await open(tester);
    client.superReactions.add(
      const SuperReaction(
        roomId: '!miscord',
        eventId: r'$shipit',
        key: '🚀',
        sender: '@kai:example.org',
        upgraded: true,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<SuperBurst>(find.byType(SuperBurst)).upgrade, isTrue);
    expect(find.byIcon(Icons.auto_awesome), findsWidgets, reason: 'sparks rising');
    await tester.pump(SuperBurst.duration);
    expect(find.byType(SuperBurst), findsOneWidget, reason: 'an upgrade takes longer');
    await tester.pump(SuperBurst.upgradeDuration - SuperBurst.duration + const Duration(milliseconds: 100));
    await tester.pump();
    expect(find.byType(SuperBurst), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('our own upgrade is said so as it bursts', () async {
    final supers = SuperReactions('@me:example.org');
    final bursts = <SuperReaction>[];
    supers.bursts.listen(bursts.add);
    supers.sent(r'$m', '🎉', upgraded: true);
    await Future<void>.delayed(Duration.zero);
    expect(bursts.single.upgraded, isTrue);
  });

  test('emoji are known by how they\'re drawn, whatever their skin tone or variation selector', () {
    expect(emojiForGlyph('👍')?.shortcodes.first, emojiForGlyph('👍🏽')?.shortcodes.first);
    expect(emojiForGlyph('❤️')?.name, emojiForGlyph('❤')?.name);
    expect(emojiForGlyph('not an emoji'), isNull);
  });

  testWidgets('a reaction\'s tooltip says which emoji and who, by name, and how many more', (tester) async {
    await open(tester);
    String tip(String emoji) {
      final tooltip = tester
          .widgetList<Tooltip>(find.byType(Tooltip))
          .firstWhere(
            (t) =>
                t.richMessage?.toPlainText().contains('reacted by') == true &&
                t.richMessage!.toPlainText().contains(emoji),
          );
      return tooltip.richMessage!.toPlainText().replaceAll('￼', '').trim();
    }

    expect(tip(':rocket:'), ':rocket: reacted by user0 and user1');
    expect(tip(':haven:'), ':haven: reacted by user0, user1 and user2', reason: 'a custom emoji, by its shortcode');
  });

  testWidgets('the hover bar offers a super reaction', (tester) async {
    await open(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.textContaining('ship it', findRichText: true)));
    await tester.pump();
    expect(find.byTooltip('Super reaction'), findsOneWidget);
    expect(find.byTooltip('Add reaction'), findsWidgets);
  });

  testWidgets('the super reaction picker stays open as the pointer goes over to it', (tester) async {
    await open(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.textContaining('ship it', findRichText: true)));
    await tester.pump();
    await tester.tap(find.byTooltip('Super reaction'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(EmojiGrid), findsOneWidget);

    // Off the message, on the way to the picker.
    await mouse.moveTo(tester.getCenter(find.byType(EmojiGrid)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(EmojiGrid), findsOneWidget);
    expect(find.byTooltip('Super reaction'), findsOneWidget);

    // Closed, with the pointer away, the bar goes.
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 400));
    await mouse.moveTo(const Offset(700, 2));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(EmojiGrid), findsNothing);
    expect(find.byTooltip('Super reaction'), findsNothing);
  });

  testWidgets('with a reaction picker open, other messages put up no hover bar of their own', (tester) async {
    await open(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.textContaining('ship it', findRichText: true)));
    await tester.pump();
    await tester.tap(find.byTooltip('Super reaction'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(EmojiGrid), findsOneWidget);
    expect(find.byTooltip('Reply'), findsOneWidget);

    // Over another message, as the way to the picker can go.
    await mouse.moveTo(tester.getCenter(find.text('Love it. Quick way to try the build:')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byTooltip('Reply'), findsOneWidget, reason: 'only the bar of the message being reacted to');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 400));
    await mouse.moveTo(tester.getCenter(find.text('Love it. Quick way to try the build:')) + const Offset(0, 1));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byTooltip('Reply'), findsOneWidget, reason: 'closed, hovering works again');
  });

  testWidgets('a hover bar reaching over the message above is all its own message\'s', (tester) async {
    await open(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(700, 2));
    // A message whose bar reaches above it, as grouped ones' do.
    Rect? tile;
    Rect? bar;
    for (final t in find.byType(MessageTile).evaluate().toList()) {
      final rect = tester.getRect(find.byWidget(t.widget));
      if (rect.height < 20 || rect.top < 120) continue;
      await mouse.moveTo(Offset(rect.left + 200, rect.center.dy));
      await tester.pump();
      final reply = find.byTooltip('Reply');
      if (reply.evaluate().length != 1) continue;
      final r = tester.getRect(reply);
      if (r.top < rect.top) {
        tile = rect;
        bar = r;
        break;
      }
    }
    expect(tile, isNotNull, reason: 'a grouped message to try');

    // On the bar, above its message: over the message above, but the bar's.
    final above = Offset(bar!.center.dx, tile!.top - 4);
    expect(above.dy, greaterThan(bar.top));
    await mouse.moveTo(above);
    await tester.pump();
    expect(find.byTooltip('Reply'), findsOneWidget, reason: 'the bar stays, and the one above puts up none');
    expect(tester.getRect(find.byTooltip('Reply')), bar, reason: 'the same bar, not the message above\'s');
  });

  testWidgets('with less motion, super reactions sparkle without bursting', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final client = await open(tester);
    client.superReactions.add(
      const SuperReaction(
        roomId: '!miscord',
        eventId: r'$shipit',
        key: '🚀',
        sender: '@kai:example.org',
        upgraded: false,
      ),
    );
    await tester.pump();
    expect(find.byType(SuperBurst), findsNothing);
    expect(find.byTooltip(RegExp(r'Super reaction · ')), findsOneWidget);
  });
}
