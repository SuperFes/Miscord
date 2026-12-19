import 'dart:async';
import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart' show RecentEmoji;
import 'package:miscord/src/saved.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/emoji_picker.dart';

import 'screenshots/fake_client.dart';

// Selectable message text used to take the long-press on phones, and its
// selection menu crashed (a grey box in release builds).
/// A client whose recent emoji come in only once [arrive] completes.
class _SlowRecent extends FakeClient {
  final arrive = Completer<void>();

  @override
  Future<List<RecentEmoji>> recentEmoji() async {
    await arrive.future;
    return super.recentEmoji();
  }
}

Future<void> _openMenu(WidgetTester tester, FakeClient client) async {
  tester.view.physicalSize = const Size(400, 860);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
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
  await tester.longPress(find.textContaining('ship it', findRichText: true).first);
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Finder _quick(String emoji) => find.descendant(of: find.byType(IconButton), matching: find.text(emoji));

void main() {
  testWidgets('the menu opened first offers the reactions we use most, not the defaults', (tester) async {
    final client = FakeClient()..recent.add(RecentEmoji(emoji: '🦀', uses: BigInt.from(9)));
    await _openMenu(tester, client);
    expect(_quick('🦀'), findsWidgets);
  });

  testWidgets('our most used reactions come into a menu opened before they had', (tester) async {
    final client = _SlowRecent()..recent.add(RecentEmoji(emoji: '🦀', uses: BigInt.from(9)));
    await _openMenu(tester, client);
    expect(_quick('🦀'), findsNothing);
    client.arrive.complete();
    await tester.pump();
    await tester.pump();
    expect(_quick('🦀'), findsWidgets, reason: 'without the sheet being dragged');
  });
  testWidgets('long-pressing a message on a phone opens the message menu', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: HomeScreen(
          client: FakeClient(),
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
    await tester.longPress(find.textContaining('ship it', findRichText: true).first);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Copy text'), findsOneWidget);
    expect(find.text('Reply'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('holding a picture in a message on a phone opens the message menu, not its tooltip', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.android),
        home: HomeScreen(
          client: FakeClient(),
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
    final picture = find.byTooltip('sunset-draft.png');
    await tester.scrollUntilVisible(
      picture,
      200,
      scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.longPress(picture);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Reply'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the phone\'s message menu opens every emoji to react with, as the desktop\'s bar does', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: HomeScreen(
          client: FakeClient(),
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
    await tester.longPress(find.textContaining('ship it', findRichText: true).first);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(EmojiGrid), findsNothing);
    await tester.tap(find.byTooltip('Add reaction').last);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    // The menu's gone, the picker's up in its place.
    expect(find.text('Copy text'), findsNothing);
    expect(find.byType(EmojiGrid), findsOneWidget);
    await tester.tap(find.byWidgetPredicate((w) => w is EmojiGlyph && w.emoji == '😀').first);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(EmojiGrid), findsNothing);
  });

  testWidgets('right-clicking message text on desktop shows a working menu', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
        home: HomeScreen(
          client: FakeClient(),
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
    final text = find.text('Love it. Quick way to try the build:');
    final gesture = await tester.startGesture(
      tester.getCenter(text),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(tester.takeException(), isNull);
    expect(find.text('Select all'), findsOneWidget);
    // And what the message's own menu has.
    expect(find.text('Reply'), findsOneWidget);
    expect(find.text('Create thread'), findsOneWidget);
    expect(find.text('Copy message link'), findsOneWidget);
    expect(find.text('Copy text'), findsNothing, reason: 'selecting does that');
  });

  testWidgets('right-clicking a message away from its text opens the message\'s menu', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
        home: HomeScreen(
          client: FakeClient(),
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
    // Right of the text, in the message's row.
    final text = tester.getRect(find.text('Love it. Quick way to try the build:'));
    final gesture = await tester.startGesture(
      Offset(text.right + 200, text.center.dy),
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await gesture.up();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(tester.takeException(), isNull);
    expect(find.text('Add reaction'), findsOneWidget);
    expect(find.text('Super reaction'), findsOneWidget);
    expect(find.text('Reply'), findsOneWidget);
    expect(find.text('Copy text'), findsOneWidget);
    expect(find.text('Copy message link'), findsOneWidget);
    expect(find.text('Share…'), findsNothing, reason: 'a phone\'s');
    expect(find.text('Select all'), findsNothing);
  });

  testWidgets('a phone\'s message menu shares, and selects part of the text', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: HomeScreen(
          client: FakeClient(),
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
    await tester.longPress(find.textContaining('ship it', findRichText: true).first);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Share…'), findsOneWidget);
    expect(find.text('Copy message link'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Select text'), 100, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Select text'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(SelectableText), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final moderator in [false, true]) {
    testWidgets(
      moderator ? 'moderators delete others\' messages, with a reason' : 'others\' messages can\'t be deleted',
      (tester) async {
        tester.view.physicalSize = const Size(400, 860);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        FakeTimeline.redacted.clear();
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(Brightness.dark),
            home: HomeScreen(
              client: FakeClient()..mayModerate = moderator,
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
        await tester.longPress(find.textContaining('ship it', findRichText: true).first);
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        if (!moderator) {
          expect(find.text('Delete'), findsNothing);
          return;
        }
        // The sheet's last item, below the fold on a small phone.
        await tester.ensureVisible(find.text('Delete'));
        await tester.pump();
        await tester.tap(find.text('Delete'));
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        expect(find.text('Delete message?'), findsOneWidget);
        await tester.enterText(find.byType(TextField).last, 'spam');
        await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
        expect(FakeTimeline.redacted, [(r'$shipit', 'spam')]);
      },
    );
  }

  testWidgets('others\' messages can be reported from the menu, opened by More on desktop', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FakeTimeline.reported.clear();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
        home: HomeScreen(
          client: FakeClient(),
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
    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: tester.getCenter(find.textContaining('ship it', findRichText: true).first));
    await tester.pump();
    await tester.tap(find.byTooltip('More'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    await tester.tap(find.text('Report message'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Report message?'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'scam');
    await tester.tap(find.widgetWithText(FilledButton, 'Report'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(FakeTimeline.reported, [(r'$shipit', 'scam')]);
    expect(find.textContaining('Reported to your homeserver'), findsOneWidget);
    await gesture.removePointer();
  });

  testWidgets('a message saved from its menu goes in account data, and shows in Saved', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = FakeClient();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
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
    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }
    }

    await settle();
    await tester.longPress(find.textContaining('ship it', findRichText: true).first);
    await settle();
    expect(find.text('Remind me…'), findsOneWidget);
    await tester.tap(find.text('Save for later'));
    await settle();
    final saved = (jsonDecode(client.accountSettings[savedKind]!) as Map)['saved'] as List;
    expect(saved.single['room_id'], '!miscord');

    await tester.longPress(find.textContaining('ship it', findRichText: true).first);
    await settle();
    expect(find.text('Remove from saved'), findsOneWidget, reason: 'it knows it\'s saved');
    expect(tester.takeException(), isNull);
  });

  testWidgets('only a mouse brings up a message\'s hover bar, not a stylus hovering over a phone', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: HomeScreen(
          client: FakeClient(),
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
    final at = tester.getCenter(find.textContaining('ship it', findRichText: true).first);
    final stylus = await tester.createGesture(kind: PointerDeviceKind.stylus);
    await stylus.addPointer(location: at);
    await stylus.moveTo(at + const Offset(2, 0));
    await tester.pump();
    expect(find.byTooltip('Super reaction'), findsNothing, reason: 'a stylus near the screen');
    await stylus.removePointer();

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: at);
    await mouse.moveTo(at + const Offset(2, 0));
    await tester.pump();
    expect(find.byTooltip('Super reaction'), findsOneWidget, reason: 'a mouse plugged into it');
  });

  testWidgets('the wheel over a message\'s hover bar scrolls the messages under it', (tester) async {
    tester.view.physicalSize = const Size(400, 520);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: HomeScreen(
          client: FakeClient(),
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
    final message = find.textContaining('ship it', findRichText: true).first;
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(message));
    await mouse.moveTo(tester.getCenter(message) + const Offset(2, 0));
    await tester.pump();
    final bar = find.byTooltip('Super reaction');
    expect(bar, findsOneWidget);
    final before = tester.getTopLeft(message).dy;
    // Up, to older messages, with the pointer resting on the bar.
    await mouse.moveTo(tester.getCenter(bar));
    await tester.pump();
    await tester.sendEventToBinding(
      PointerScrollEvent(position: tester.getCenter(bar), scrollDelta: const Offset(0, -120)),
    );
    await tester.pump();
    expect(tester.getTopLeft(message).dy, greaterThan(before), reason: 'the list moved, not just the bar');
  });
}
