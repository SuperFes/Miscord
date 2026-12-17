import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/clock.dart';
import 'package:miscord/src/media.dart';
import 'package:miscord/src/profiles.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/screens/profile_editor.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/themes.dart' show contrast;
import 'package:miscord/src/widgets/decorations.dart';
import 'package:miscord/src/widgets/nameplates.dart';
import 'package:miscord/src/widgets/profile_card.dart' show ProfileCardView;
import 'package:miscord/src/widgets/roles.dart';
import 'package:miscord/src/widgets/server_profile.dart';
import 'package:miscord/src/widgets/server_tags.dart';

import 'screenshots/fake_client.dart';

class _CountingClient extends FakeClient {
  final asked = <String>[];

  @override
  Future<UserCard> userCard({required String userId}) {
    asked.add(userId);
    return super.userCard(userId: userId);
  }
}

/// Has profiles kept from before, and says when sync shows one changed.
class _KeptClient extends _CountingClient {
  _KeptClient(this.kept);

  final List<KeptCard> kept;
  final changes = StreamController<String>.broadcast();

  @override
  Future<List<KeptCard>> keptUserCards() async => kept;

  @override
  Stream<String> watchProfileChanges() => changes.stream;
}

class _ServerColorClient extends FakeClient {
  final saved = <(String, NameColor?)>[];

  @override
  Future<NameColor?> serverNameColor({required String spaceId}) async => null;

  @override
  Future<void> setServerNameColor({required String spaceId, NameColor? color}) async => saved.add((spaceId, color));
}

class _EditingClient extends FakeClient {
  final edits = <ProfileEdit>[];

  @override
  Future<void> editProfile({required ProfileEdit edit}) async => edits.add(edit);
}

/// Wears what it's told to, as the next card fetched shows.
class _WearingClient extends _EditingClient {
  @override
  Future<UserCard> userCard({required String userId}) async {
    final c = sampleCard(userId);
    final id = worn.lastOrNull;
    final tag = (await wearableTags()).where((t) => t.serverId == id).firstOrNull?.tag;
    return UserCard(
      playing: const [],
      userId: c.userId,
      displayName: c.displayName,
      avatarUrl: c.avatarUrl,
      pronouns: c.pronouns,
      bio: c.bio,
      bannerUrl: c.bannerUrl,
      accentColor: c.accentColor,
      themeColors: c.themeColors,
      avatarDecoration: c.avatarDecoration,
      nameplate: c.nameplate,
      serverTag: id == null || tag == null ? null : WornTag(serverId: id, tag: tag),
      nameColor: c.nameColor,
      status: c.status,
      timeZone: c.timeZone,
      utcOffsetMinutes: c.utcOffsetMinutes,
    );
  }
}

/// A 1×1 transparent PNG.
final _png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, //
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, //
  0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, //
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, //
  0x42, 0x60, 0x82,
]);

Widget _app(Widget child) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  home: MediaScope(cache: MediaCache(FixtureMedia()), child: child),
);

void main() {
  group('decoration colours', () {
    const fallback = Color(0xFF5865F2);

    test('come from the profile theme first', () {
      final colors = decorationColors(theme: ['#ff0000', '#0000ff'], accent: '#00ff00', fallback: fallback);
      expect(colors, hasLength(3));
      expect(colors.first, const Color(0xFFFF0000));
      expect(colors.last, const Color(0xFF0000FF));
    });

    test('then the accent, with a neighbouring hue to go with it', () {
      final colors = decorationColors(accent: '#00ff00', fallback: fallback);
      expect(colors.first, const Color(0xFF00FF00));
      expect(colors.last, isNot(colors.first));
    });

    test('then the app\'s accent', () {
      expect(decorationColors(fallback: fallback).first, fallback);
    });
  });

  group('name colours', () {
    const both = NameColor(onDark: '#ffd9f5', onLight: '#440000');

    test('use the side meant for the theme', () {
      expect(nameColorOn(both, const Color(0xFF313338)), const Color(0xFFFFD9F5));
      expect(nameColorOn(both, const Color(0xFFFFFFFF)), const Color(0xFF440000));
    });

    test('borrow the other side when only one is set, kept readable', () {
      final shown = nameColorOn(const NameColor(onDark: '#ffffcc'), const Color(0xFFFFFFFF))!;
      expect(contrast(shown, const Color(0xFFFFFFFF)), greaterThanOrEqualTo(3));
    });

    test('are nothing when none was picked', () {
      expect(nameColorOn(null, const Color(0xFF313338)), isNull);
    });
  });

  testWidgets('profiles are fetched once each, then shared', (tester) async {
    final client = _CountingClient();
    final store = ProfileStore(client);
    addTearDown(store.dispose);
    var heard = 0;
    store.addListener(() => heard++);
    expect(store.of('@mira:example.org'), isNull);
    expect(store.of('@mira:example.org'), isNull);
    await tester.pump(const Duration(milliseconds: 200));
    expect(client.asked, ['@mira:example.org']);
    expect(store.of('@mira:example.org')?.avatarDecoration, 'aurora');
    expect(heard, 1);
    store.forget('@mira:example.org');
    store.of('@mira:example.org');
    await tester.pump(const Duration(milliseconds: 200));
    expect(client.asked, hasLength(2));
  });

  testWidgets('profiles kept from before show at once, and are asked for again once out of date', (tester) async {
    final now = BigInt.from(DateTime.now().millisecondsSinceEpoch);
    final dayOld = now - BigInt.from(const Duration(days: 1).inMilliseconds);
    final client = _KeptClient([
      KeptCard(card: sampleCard('@mira:example.org'), fetchedMs: now),
      KeptCard(card: sampleCard('@robin:example.org'), fetchedMs: dayOld),
    ]);
    final store = ProfileStore(client);
    addTearDown(store.dispose);
    await tester.pump(const Duration(milliseconds: 200));
    expect(store.of('@mira:example.org')?.avatarDecoration, 'aurora');
    expect(store.of('@robin:example.org'), isNotNull, reason: 'shown while it is asked for again');
    await tester.pump(const Duration(milliseconds: 200));
    expect(client.asked, ['@robin:example.org']);
  });

  testWidgets('a profile sync shows changed is asked for again', (tester) async {
    final now = BigInt.from(DateTime.now().millisecondsSinceEpoch);
    final client = _KeptClient([KeptCard(card: sampleCard('@mira:example.org'), fetchedMs: now)]);
    final store = ProfileStore(client);
    addTearDown(store.dispose);
    await tester.pump(const Duration(milliseconds: 200));
    client.changes.add('@mira:example.org');
    client.changes.add('@nobody:example.org');
    await tester.pump(const Duration(milliseconds: 200));
    expect(client.asked, ['@mira:example.org'], reason: 'only those we have');
  });

  testWidgets('a decoration plays when shown, then rests', (tester) async {
    await tester.pumpWidget(
      _app(
        const Center(
          child: DecoratedAvatar(
            decoration: 'aurora',
            size: 40,
            colors: [Colors.red, Colors.green, Colors.blue],
            playOnShow: true,
            child: SizedBox.square(dimension: 40),
          ),
        ),
      ),
    );
    expect(tester.hasRunningAnimations, isTrue, reason: 'playing');
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse, reason: 'resting');
  });

  testWidgets('a resting decoration plays now and then on its own, fading in and out', (tester) async {
    DecorationPainter painter() =>
        tester
                .widget<CustomPaint>(
                  find.byWidgetPredicate((w) => w is CustomPaint && w.foregroundPainter is DecorationPainter),
                )
                .foregroundPainter!
            as DecorationPainter;
    Future<void> show({bool still = false}) => tester.pumpWidget(
      _app(
        MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: const Center(
            child: DecoratedAvatar(
              decoration: 'neon',
              size: 40,
              colors: [Colors.red, Colors.green, Colors.blue],
              child: SizedBox.square(dimension: 40),
            ),
          ),
        ),
      ),
    );
    await show();
    expect(tester.hasRunningAnimations, isFalse, reason: 'resting at first');
    await tester.pump(DecoratedAvatar.idleEvery.min - const Duration(seconds: 1));
    expect(tester.hasRunningAnimations, isFalse, reason: 'not before the shortest rest');
    // Some time before the longest rest is over, it plays.
    var played = false;
    for (var waited = Duration.zero; waited < DecoratedAvatar.idleEvery.max; waited += const Duration(seconds: 1)) {
      await tester.pump(const Duration(seconds: 1));
      if (tester.hasRunningAnimations) {
        played = true;
        break;
      }
    }
    expect(played, isTrue);
    await tester.pump(const Duration(milliseconds: 100));
    final blend = painter().blend!.value;
    expect(blend, inExclusiveRange(0, 1), reason: 'fading into motion');
    await tester.pump(const Duration(milliseconds: 1300));
    expect(painter().blend!.value, 1, reason: 'in full motion midway');
    await tester.pumpAndSettle();
    expect(painter().blend, isNull, reason: 'back to rest');

    // Never for those who want less motion.
    await show(still: true);
    await tester.pump(DecoratedAvatar.idleEvery.max * 2);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('of many decorated avatars, one at a time plays on its own, and none while Miscord is behind', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        Wrap(
          children: [
            for (var i = 0; i < 30; i++)
              const DecoratedAvatar(
                decoration: 'sparkles',
                size: 20,
                colors: [Colors.red, Colors.green, Colors.blue],
                child: SizedBox.square(dimension: 20),
              ),
          ],
        ),
      ),
    );
    // Ten minutes: each with a clock of its own, thirty would play every
    // few seconds, and several at once.
    var plays = 0;
    var playing = false;
    var busy = Duration.zero;
    const step = Duration(milliseconds: 200);
    for (var t = Duration.zero; t < const Duration(minutes: 10); t += step) {
      await tester.pump(step);
      expect(decorationsPlayingOnTheirOwn(), lessThanOrEqualTo(1));
      final now = decorationsPlayingOnTheirOwn() == 1;
      if (now && !playing) plays++;
      if (tester.hasRunningAnimations) busy += step;
      playing = now;
    }
    expect(plays, inInclusiveRange(10, 30), reason: 'once every 20 to 60 seconds');
    expect(busy, lessThan(const Duration(minutes: 2)), reason: 'still most of the time');

    // Minimised or behind other windows, nothing plays.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pumpAndSettle();
    await tester.pump(DecoratedAvatar.idleEvery.max * 3);
    expect(tester.hasRunningAnimations, isFalse);
    expect(decorationsPlayingOnTheirOwn(), 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets('a decoration stays still for those who want less motion', (tester) async {
    await tester.pumpWidget(
      _app(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Center(
            child: DecoratedAvatar(
              decoration: 'orbit',
              size: 40,
              colors: [Colors.red, Colors.green, Colors.blue],
              playOnShow: true,
              child: SizedBox.square(dimension: 40),
            ),
          ),
        ),
      ),
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('an unknown decoration draws nothing', (tester) async {
    await tester.pumpWidget(
      _app(const DecoratedAvatar(decoration: 'from-the-future', size: 40, colors: [], child: Text('avatar'))),
    );
    expect(find.text('avatar'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is CustomPaint && w.foregroundPainter is DecorationPainter), findsNothing);
  });

  testWidgets('the editor saves a profile theme and a decoration', (tester) async {
    tester.view.physicalSize = const Size(1100, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _EditingClient();
    await tester.pumpWidget(_app(ProfileEditor(client: client)));
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byTooltip('Sunset'));
    await tester.tap(find.byTooltip('Halo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(client.edits, hasLength(2));
    expect(client.edits, contains(const ProfileEdit.themeColors(['#ff7a59', '#8e2de2'])));
    expect(client.edits, contains(const ProfileEdit.avatarDecoration('halo')));
  });

  testWidgets('a status can clear itself after a while', (tester) async {
    tester.view.physicalSize = const Size(1100, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final now = DateTime(2026, 11, 26, 15, 20); // a Thursday
    clock = () => now;
    addTearDown(() => clock = DateTime.now);
    final client = _EditingClient();
    await tester.pumpWidget(_app(ProfileEditor(client: client)));
    await tester.pump();
    await tester.pump();

    await tester.enterText(find.widgetWithText(TextField, 'What\'s up?'), 'lunch');
    await tester.pump();
    await tester.tap(find.text('Don\'t clear'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1 hour').last);
    await tester.pumpAndSettle();
    expect(find.text('Until 4:20 PM'), findsOneWidget);
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    final status = (client.edits.single as ProfileEdit_Status).field0!;
    expect(status.text, 'lunch');
    expect(status.expiresTs, BigInt.from(now.add(const Duration(hours: 1)).millisecondsSinceEpoch));
    // Today and this week run to midnight, and to the end of Sunday.
    expect(statusClears(const Duration(days: 1)), DateTime(2026, 11, 27));
    expect(statusClears(const Duration(days: 7)), DateTime(2026, 11, 30));
  });

  testWidgets('the editor saves a nameplate', (tester) async {
    tester.view.physicalSize = const Size(1100, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _EditingClient();
    await tester.pumpWidget(_app(ProfileEditor(client: client)));
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byTooltip('Northern Lights'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(client.edits, [const ProfileEdit.nameplate('lights')]);
  });

  testWidgets('the editor puts on another server\'s tag, or none', (tester) async {
    tester.view.physicalSize = const Size(1100, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _WearingClient();
    await tester.pumpWidget(_app(ProfileEditor(client: client)));
    await tester.pump();
    await tester.pump();

    final picker = find.byType(WornTagPicker);
    expect(find.descendant(of: picker, matching: find.text('Nerd Haven')), findsOneWidget);
    await tester.tap(find.descendant(of: picker, matching: find.text('Rustaceans')));
    await tester.pumpAndSettle();
    // The preview wears it.
    expect(find.descendant(of: find.byType(ProfileCardView), matching: find.text('RUST')), findsOneWidget);
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(client.worn, ['!rust']);
    expect(client.edits, isEmpty);

    await tester.tap(find.descendant(of: picker, matching: find.text('None')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(client.worn, ['!rust', null]);
  });

  testWidgets('the member list draws nameplates behind those who have one', (tester) async {
    final store = ProfileStore(FakeClient());
    addTearDown(store.dispose);
    store
      ..of('@mira:example.org')
      ..of('@theo:example.org');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpWidget(
      _app(
        ProfileScope(
          store: store,
          child: Scaffold(
            body: MemberList(
              groups: [
                MemberGroup(
                  name: 'Members',
                  members: [
                    Member(userId: '@mira:example.org', name: 'Mira'),
                    Member(userId: '@theo:example.org', name: 'Theo'),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    final plates = find.byType(NameplateBackdrop);
    expect(plates, findsOneWidget);
    expect(find.descendant(of: plates, matching: find.text('Mira')), findsOneWidget);
    expect(tester.widget<NameplateBackdrop>(plates).nameplate, 'stars');
  });

  testWidgets('a nameplate moves while hovered and settles after', (tester) async {
    await tester.pumpWidget(
      _app(
        const Center(
          child: NameplateBackdrop(
            nameplate: 'tide',
            colors: [Colors.red, Colors.green, Colors.blue],
            child: SizedBox(width: 200, height: 44),
          ),
        ),
      ),
    );
    expect(tester.hasRunningAnimations, isFalse);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byType(NameplateBackdrop)));
    await tester.pump(const Duration(seconds: 10));
    expect(tester.hasRunningAnimations, isTrue);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('nameplates stay still for reduced motion, and unknown ones draw nothing', (tester) async {
    await tester.pumpWidget(
      _app(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Center(
            child: NameplateBackdrop(
              nameplate: 'tide',
              colors: [Colors.red, Colors.green, Colors.blue],
              playOnShow: true,
              child: SizedBox(width: 200, height: 44),
            ),
          ),
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: tester.getCenter(find.byType(NameplateBackdrop)));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);

    await tester.pumpWidget(
      _app(const NameplateBackdrop(nameplate: 'from-the-future', colors: [], child: Text('name'))),
    );
    expect(find.text('name'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is NameplatePainter), findsNothing);
  });

  testWidgets('the editor saves a name colour, typed or picked', (tester) async {
    tester.view.physicalSize = const Size(1100, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _EditingClient();
    await tester.pumpWidget(_app(ProfileEditor(client: client)));
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byTooltip('Spring'));
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextField, '#0d7a44'), '#123');
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextField, '#123'), '#123456');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();

    expect(client.edits, [const ProfileEdit.nameColor(NameColor(onDark: '#7ff2b0', onLight: '#123456'))]);
  });

  testWidgets('a server profile saves a name colour for that server', (tester) async {
    final client = _ServerColorClient();
    final server = sampleServers.servers.first;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) =>
              TextButton(onPressed: () => showServerProfileDialog(context, client, server), child: const Text('open')),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('How you look in Nerd Haven'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Sky'));
    await tester.tap(find.byTooltip('Sky'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(client.saved, [('!haven', const NameColor(onDark: '#8fd3ff', onLight: '#0b5f99'))]);
    // Only what changed is saved.
    expect(client.serverProfiles, isEmpty);
    expect(find.text('Server profile'), findsNothing);
  });

  testWidgets('a server profile puts on the server\'s tag', (tester) async {
    final client = _ServerColorClient();
    final server = sampleServers.servers.first;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) =>
              TextButton(onPressed: () => showServerProfileDialog(context, client, server), child: const Text('open')),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(SwitchListTile), matching: find.text('NERD')), findsOneWidget);

    await tester.ensureVisible(find.byType(Switch));
    await tester.tap(find.byType(Switch));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(client.worn, ['!haven']);
  });

  testWidgets('a server profile saves a nickname, avatar and bio for that server', (tester) async {
    final client = _ServerColorClient()
      ..serverProfiles['!haven'] = const ServerProfile(bannerUrl: 'mxc://fake/old-banner');
    final server = sampleServers.servers.first;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) =>
                  ServerProfileDialog(client: client, server: server, pickImage: () async => (_png, 'me.png')),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final nickname = find.byType(TextField).first;
    await tester.enterText(nickname, '  Captain Sam ');
    await tester.pump();
    // The preview shows the nickname, with their own name beside the ID.
    expect(find.descendant(of: find.byType(ProfileCardView), matching: find.text('Captain Sam')), findsOneWidget);

    await tester.ensureVisible(find.text('Change avatar'));
    await tester.tap(find.text('Change avatar'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Change banner'));
    // The banner goes back to the profile's.
    await tester.tap(
      find.descendant(
        of: find.ancestor(of: find.text('Change banner'), matching: find.byType(Wrap)),
        matching: find.text('Use your profile\'s'),
      ),
    );
    await tester.pump();
    await tester.enterText(find.byType(TextField).at(1), 'Raids on Thursdays');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(
      client.serverProfiles['!haven'],
      const ServerProfile(name: 'Captain Sam', avatarUrl: 'mxc://fake/me.png', bio: 'Raids on Thursdays'),
    );
    expect(client.saved, isEmpty);
  });

  testWidgets('worn tags show beside names in the member list', (tester) async {
    final store = ProfileStore(FakeClient());
    addTearDown(store.dispose);
    store
      ..of('@mira:example.org')
      ..of('@theo:example.org');
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpWidget(
      _app(
        ProfileScope(
          store: store,
          child: Scaffold(
            body: MemberList(
              groups: [
                MemberGroup(
                  name: 'Members',
                  members: [
                    Member(userId: '@mira:example.org', name: 'Mira'),
                    Member(userId: '@theo:example.org', name: 'Theo'),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(ServerTagChip), findsOneWidget);
    expect(find.text('NERD'), findsOneWidget);
  });

  testWidgets('someone on Discord is told apart from someone here with the same name', (tester) async {
    expect(isDiscordGhost('@discord_123456789012345678:example.org'), isTrue);
    expect(isDiscordGhost('@discordbot:example.org'), isFalse, reason: 'the bridge itself');
    expect(isDiscordGhost('@discord_stu:example.org'), isFalse);
    expect(isDiscordGhost('@stu:example.org'), isFalse);

    await tester.pumpWidget(
      _app(
        Scaffold(
          body: MemberList(
            groups: [
              MemberGroup(
                name: 'Members',
                members: [
                  Member(userId: '@stu:example.org', name: 'Stu'),
                  Member(userId: '@discord_123456789012345678:example.org', name: 'Stu'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Stu'), findsNWidgets(2));
    expect(find.byType(DiscordTag), findsOneWidget);
    expect(find.text('DISCORD'), findsOneWidget);
  });

  test('tags are the same when they draw the same', () {
    const a = ServerTag(text: 'HQ', badge: 'star', colors: ['#000000', '#ffffff']);
    expect(sameTag(a, const ServerTag(text: 'HQ', badge: 'star', colors: ['#000000', '#ffffff'])), isTrue);
    expect(sameTag(a, const ServerTag(text: 'HQ', badge: 'star', colors: [])), isFalse);
    expect(sameTag(null, null), isTrue);
    expect(sameTag(a, null), isFalse);
  });

  testWidgets('a tag\'s letters stay readable on light colours', (tester) async {
    Future<Color?> ink(List<String> colors) async {
      await tester.pumpWidget(
        _app(
          Center(
            child: ServerTagChip(
              tag: ServerTag(text: 'HQ', colors: colors),
            ),
          ),
        ),
      );
      return tester.widget<Text>(find.text('HQ')).style?.color;
    }

    expect(await ink(['#ffff99', '#ffffcc']), Colors.black);
    expect(await ink(['#202060', '#401040']), Colors.white);
  });

  testWidgets('a server\'s name colour comes before the profile\'s', (tester) async {
    final store = ProfileStore(FakeClient());
    addTearDown(store.dispose);
    // Theo's profile colour is gold.
    store.of('@theo:example.org');
    await tester.pump(const Duration(milliseconds: 200));
    Widget list(NameColor? server) => _app(
      ProfileScope(
        store: store,
        child: Scaffold(
          body: MemberList(
            groups: [
              MemberGroup(
                name: 'Members',
                members: [Member(userId: '@theo:example.org', name: 'Theo', nameColor: server)],
              ),
            ],
          ),
        ),
      ),
    );
    Color? shown() => tester.widget<Text>(find.text('Theo')).style?.color;

    await tester.pumpWidget(list(null));
    await tester.pump(const Duration(milliseconds: 200));
    expect(shown(), const Color(0xFFFFD866));
    await tester.pumpWidget(list(const NameColor(onDark: '#8fd3ff')));
    expect(shown(), const Color(0xFF8FD3FF));
  });

  testWidgets('typed theme colours count once both are colours', (tester) async {
    List<String>? picked;
    await tester.pumpWidget(
      _app(
        Material(
          child: ThemeColorsPicker(enabled: true, value: const [], onChanged: (c) => picked = c),
        ),
      ),
    );
    final boxes = find.byType(TextField);
    await tester.enterText(boxes.first, '#112233');
    expect(picked, isNull);
    await tester.enterText(boxes.last, '#AABBCC');
    expect(picked, ['#112233', '#aabbcc']);
  });
}
