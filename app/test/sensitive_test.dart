import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/screens/settings_screen.dart';
import 'package:miscord/src/sensitive.dart';
import 'package:miscord/src/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screenshots/fake_client.dart';

final _none = Unread(notifications: BigInt.zero, highlights: BigInt.zero, hasUnread: false);

/// A server whose one channel is marked for adults.
class _AdultClient extends FakeClient {
  @override
  Stream<ServerList> watchServers() => Stream.value(
    ServerList(
      servers: [
        Server(
          spaceId: '!haven',
          name: 'Nerd Haven',
          channels: [
            Channel(
              roomId: '!miscord',
              name: 'after-dark',
              kind: ChannelKind.text,
              joined: true,
              suggested: false,
              via: const [],
              unread: _none,
              notify: NotifyLevel.all,
              private: false,
              announcement: false,
              nsfw: true,
              stage: false,
            ),
          ],
          categories: const [],
          unread: _none,
          muted: false,
          canManage: false,
          canInvite: false,
          shareable: false,
          joinRequests: 0,
          hasGuide: false,
          memberCount: 3,
        ),
      ],
      orphans: const [],
      directMessages: const [],
      closedDirectMessages: const [],
      pinnedDms: const [],
      friends: const [],
      invites: const [],
      appChats: const [],
    ),
  );
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    forgetRevealed();
  });

  testWidgets('something sensitive is blurred, and nothing of it can be touched, till tapped', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Center(
          child: SensitiveMedia(
            id: r'$pic',
            child: SizedBox(
              width: 200,
              height: 120,
              child: TextButton(onPressed: () => tapped++, child: const Text('picture')),
            ),
          ),
        ),
      ),
    );
    expect(find.byType(ImageFiltered), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey(r'sensitive-$pic')));
    await tester.pump();
    expect(tapped, 0, reason: 'the tap shows it, rather than opening it');
    expect(find.byType(ImageFiltered), findsNothing);
    await tester.tap(find.text('picture'));
    expect(tapped, 1);
  });

  testWidgets('an age-restricted channel asks once if you\'re 18 or over, then blurs its pictures', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
        home: HomeScreen(
          client: _AdultClient(),
          media: FixtureMedia(),
          onSessionChanged: () {},
          onLogout: () {},
          initialServer: '!haven',
          initialRoom: '!miscord',
        ),
      ),
    );
    await _settle(tester);
    expect(find.byKey(const ValueKey('nsfw-!miscord')), findsOneWidget, reason: 'marked in the channel list');
    expect(find.byKey(const ValueKey('adults-agree')), findsOneWidget);
    expect(find.text('New server icon draft, thoughts?'), findsNothing, reason: 'nothing shown before');

    await tester.tap(find.byKey(const ValueKey('adults-agree')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('adults-agree')), findsNothing);
    expect(find.byType(SensitiveMedia), findsWidgets);
    expect(await AdultsOnly.agreed(me), isTrue);
  });

  testWidgets('blurring strangers\' pictures is chosen in Settings → Privacy', (tester) async {
    addTearDown(() => blurStrangerPictures.value = false);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: ListView(children: [PrivacySection(client: FakeClient())]),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('blur-strangers')));
    await tester.pump();
    expect(blurStrangerPictures.value, isTrue);
    blurStrangerPictures.value = false;
    await loadBlurStrangerPictures();
    expect(blurStrangerPictures.value, isTrue);
  });
}
