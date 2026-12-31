import 'dart:convert';
import 'dart:ui' as ui;
// Renders whole screens with sample data to PNGs under goldens/, so the
// look can be checked without a homeserver. Regenerate after UI changes:
//
//   flutter test --update-goldens test/screenshots
//
// Renders use the bundled Inter font, the SDK's Material Icons, and the Noto
// Color Emoji and Noto Sans Mono copies in test/fixtures/fonts, so they come
// out the same on every machine.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/services.dart' show FontLoader, LogicalKeyboardKey;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/proxy.dart' show ProxySettings;
import 'package:miscord/src/widgets/proxy_settings.dart';
import 'package:miscord/src/widgets/screen_picker.dart';
import 'package:miscord/src/widgets/workflows.dart';
import 'package:miscord/src/rust/api/workflows.dart';
import 'package:miscord/src/widgets/account_switcher.dart';
import 'package:miscord/src/merged_dms.dart';
import 'package:miscord/src/app_icon.dart';
import 'package:miscord/src/about.dart';
import 'package:miscord/src/appearance.dart';
import 'package:miscord/src/screens/message_header_screen.dart';
import 'package:miscord/src/whats_new.dart';
import 'package:miscord/src/clock.dart';
import 'package:miscord/src/global_shortcut.dart';
import 'package:miscord/src/rust/api/verification.dart';
import 'package:miscord/src/widgets/emoji_verification.dart';
import 'package:miscord/src/widgets/verify_session.dart' show RecoveryDialog;
import 'package:miscord/src/widgets/delete_account.dart';
import 'package:miscord/src/media.dart';
import 'package:miscord/src/session_store.dart';
import 'package:miscord/src/background.dart' show Delivery;
import 'package:miscord/src/rust/api/auth.dart' show LoginOptions;
import 'package:miscord/src/away.dart';
import 'package:miscord/src/rust/api/away.dart';
import 'package:miscord/src/widgets/away_settings.dart';
import 'package:miscord/src/widgets/chat_apps_settings.dart';
import 'package:miscord/src/call_drawing.dart';
import 'package:miscord/src/rust/api/call_ink.dart';
import 'package:miscord/src/rust/api/calls.dart';
import 'package:miscord/src/rust/api/camera.dart';
import 'package:miscord/src/rust/api/screen.dart';
import 'package:miscord/src/rust/api/timeline.dart' show RoomTimeline;
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/rust/api/insights.dart';
import 'package:miscord/src/screens/insights_screen.dart';
import 'package:miscord/src/screens/discover_screen.dart';
import 'package:miscord/src/screens/emoji_manager.dart';
import 'package:miscord/src/screens/pack_browser.dart';
import 'package:miscord/src/timeline/code_cards.dart';
import 'package:miscord/src/timeline/post_cards.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/widgets/verification_dock.dart';
import 'package:miscord/src/screens/login_screen.dart';
import 'package:miscord/src/screens/profile_editor.dart';
import 'package:miscord/src/screens/roles_screen.dart';
import 'package:miscord/src/screens/room_settings.dart';
import 'package:miscord/src/screens/sessions_screen.dart';
import 'package:miscord/src/screens/settings_screen.dart';
import 'package:miscord/src/screens/voice_settings.dart';
import 'package:miscord/src/voice.dart';
import 'package:miscord/src/timeline/composer.dart';
import 'package:miscord/src/profiles.dart';
import 'package:miscord/src/widgets/server_profile.dart';
import 'package:miscord/src/widgets/profile_effects.dart';
import 'package:miscord/src/widgets/server_setup.dart';
import 'package:miscord/src/timeline/message_list.dart';
import 'package:miscord/src/timeline/threads.dart';
import 'package:miscord/src/timeline/timeline_controller.dart';
import 'package:miscord/src/timeline/uploads.dart';
import 'package:miscord/src/rust/api/types.dart'
    show
        AppInfo,
        BridgeAsk,
        BridgePage,
        BridgeField,
        BridgeFlow,
        BridgeLogin,
        BridgeLoginStep,
        ChatBridge,
        ChannelBackground,
        ChannelBackgrounds,
        SignOut,
        CodeCard,
        CodeCardKind,
        CodeCardState,
        CodeLabel,
        GameInfo,
        DeviceInfo,
        LastMessage,
        PostCard,
        PostMedia,
        PostMediaKind,
        PostNetwork,
        NotifyLevel,
        Recovery,
        RoomSettings,
        RoomSummary,
        ServerList,
        ServerProfile,
        SuperReaction,
        Unread;
import 'package:miscord/src/server_folders.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/rust/api/client.dart' show DiscordMoved, DiscordMover;
import 'package:miscord/src/widgets/discord_moving.dart';
import 'package:miscord/src/themes.dart';
import 'package:miscord/src/timeline/search.dart';
import 'package:miscord/src/followed_threads.dart';
import 'package:miscord/src/widgets/channel_list.dart';
import 'package:miscord/src/widgets/new_message_dialog.dart';
import 'package:miscord/src/widgets/roles.dart';
import 'package:miscord/src/widgets/notify_menu.dart';
import 'package:miscord/src/widgets/call_drawing_view.dart' show BoardView;
import 'package:miscord/src/widgets/call_stage.dart';
import 'package:miscord/src/widgets/voice_widgets.dart' show CallBar;

import 'package:miscord/src/tray.dart' show Autostart;
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_client.dart';
import 'fit_check.dart';

import 'package:miscord/src/rust/api/account_export.dart';
import 'package:miscord/src/screens/account_data.dart';
import 'package:miscord/src/screens/archive_reader.dart';
import 'package:miscord/src/screens/handover.dart';
import 'package:miscord/src/rust/api/account_handover.dart';
import 'package:miscord/src/picture_edit/edit.dart';
import 'package:miscord/src/picture_edit/editor.dart';
import 'package:miscord/src/channel_backgrounds.dart';

/// Opening at login, in the tray.
class _LoginEntry extends Autostart {
  _LoginEntry() : super(environment: const {});

  @override
  Future<({bool atLogin, bool hidden})> read() async => (atLogin: true, hidden: true);

  @override
  Future<void> write({required bool atLogin, required bool hidden}) async {}
}

const _emojiFont = 'test/fixtures/fonts/Noto-COLRv1.ttf';
const _monoFont = 'test/fixtures/fonts/NotoSansMono-Regular.ttf';

Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final path in paths) {
    final file = File(path);
    if (!file.existsSync()) throw StateError('missing font $path');
    loader.addFont(file.readAsBytes().then((b) => ByteData.sublistView(b)));
  }
  await loader.load();
}

Future<void> _loadFonts() async {
  final weights = ['Regular', 'Italic', 'Medium', 'SemiBold', 'Bold', 'ExtraBold'];
  await _loadFont('Inter', [for (final w in weights) 'assets/fonts/Inter-$w.ttf']);
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '/Development/Flutter';
  await _loadFont('MaterialIcons', ['$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
  await _loadFont('Noto Color Emoji', [_emojiFont]);
  await _loadFont('monospace', [_monoFont]);
  // Stand-ins for the system's own fonts, the same on every machine.
  for (final family in ['sans-serif', 'serif']) {
    await _loadFont(family, ['assets/fonts/Inter-Regular.ttf']);
  }
}

ThemeData _theme([ShapeStyle shape = ShapeStyle.rounded, AppTheme theme = AppTheme.miscordDark]) =>
    _withFonts(buildTheme(theme.brightness, shape: shape, colors: theme.colors));

ThemeData _withFonts(ThemeData theme) {
  return theme.copyWith(
    textTheme: theme.textTheme.apply(fontFamily: 'Inter', fontFamilyFallback: const ['Noto Color Emoji']),
  );
}

/// Lets a channel's background decode, outside the fake clock.
Future<void> _settleBackground(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Pumps until images have decoded. Decoding is real async work, so it has
/// to run outside the fake clock.
Future<void> _settleImages(WidgetTester tester) async {
  for (var round = 0; round < 3; round++) {
    await tester.pump();
    await tester.runAsync(() async {
      for (final element in find.byType(Image).evaluate()) {
        await precacheImage((element.widget as Image).image, element);
      }
    });
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _render(
  WidgetTester tester,
  Size size,
  String golden, {
  String? server = '!haven',
  String? room = '!miscord',
  Future<void> Function(WidgetTester tester)? then,
  Finder? capture,
  ShapeStyle shape = ShapeStyle.rounded,
  AppTheme appTheme = AppTheme.miscordDark,
  AppearanceSettings? look,
  FakeClient? client,
  Future<void> Function(WidgetTester tester)? beforeCapture,
  TargetPlatform? platform,
  bool compare = true,
  VerificationDock? dock,
  AccountChoices? accounts,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(shape, appTheme).copyWith(platform: platform),
      builder: dock == null
          ? null
          : (context, child) => Stack(
              children: [
                child!,
                Positioned.fill(child: VerificationDockView(dock: dock)),
              ],
            ),
      home: AppearanceScope(
        appearance: Appearance(look ?? const AppearanceSettings()),
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontFamilyFallback: ['Noto Color Emoji']),
          child: HomeScreen(
            client: client ?? FakeClient(),
            media: FixtureMedia(),
            onSessionChanged: () {},
            onLogout: () {},
            initialServer: server,
            initialRoom: room,
            accounts: accounts,
          ),
        ),
      ),
    ),
  );
  await _settleImages(tester);
  if (then != null) {
    await then(tester);
    // Not pumpAndSettle: the typing dots never stop.
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    await _settleImages(tester);
  }
  await beforeCapture?.call(tester);
  if (!compare) return;
  await expectLater(capture ?? find.byType(HomeScreen), fitsAndMatchesGolden('goldens/$golden'));
}

/// Where the README's animation frames go, when asked for:
///
///   scripts/readme-media.sh (from the repository's root)
final _readmeFrames = Platform.environment['MISCORD_README_MEDIA'] == null ? null : '../docs/media/frames';

/// The screen as it is now, as `frames/<name>.png`.
Future<void> _frame(WidgetTester tester, String name) async {
  await tester.runAsync(() async {
    final image = await captureImage(find.byType(HomeScreen).evaluate().single);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final file = File('$_readmeFrames/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(png!.buffer.asUint8List());
  });
}

/// The events' screenshots, on a day of their own: 7 December 2026, so the
/// month and its days don't move with the real date.
FakeClient _eventsClient() {
  final day = DateTime(2026, 12, 7, 10);
  final previous = clock;
  clock = () => day;
  addTearDown(() => clock = previous);
  return FakeClient()..serverEventsValue = sampleEvents(day);
}

Future<void> _renderComposer(WidgetTester tester) async {
  tester.view.physicalSize = const Size(760, 300);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final controller = TimelineController(FakeTimeline(const []))
    ..attach([
      PendingUpload.bytes(File('test/fixtures/landscape.png').readAsBytesSync(), name: 'sunset-final.png'),
      PendingUpload.file('test/fixtures/README.txt', name: 'changelog.txt'),
    ]);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: MediaScope(
        cache: MediaCache(FixtureMedia()),
        child: Scaffold(
          backgroundColor: _theme().extension<MiscordColors>()!.chat,
          body: Align(
            alignment: Alignment.bottomCenter,
            child: Composer(controller: controller, roomName: 'miscord-dev', onError: (_) {}),
          ),
        ),
      ),
    ),
  );
  await _settleImages(tester);
  await expectLater(find.byType(Scaffold), fitsAndMatchesGolden('goldens/composer_attachments.png'));
}

/// The message box with [text] typed, showing its suggestion list.
Future<void> _renderSuggestions(WidgetTester tester, String text, String golden) async {
  tester.view.physicalSize = const Size(760, 420);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final controller = TimelineController(FakeTimeline(const []));
  addTearDown(controller.dispose);
  final server = sampleServers.servers.first;
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme().copyWith(platform: TargetPlatform.linux),
      home: MediaScope(
        cache: MediaCache(FixtureMedia()),
        child: Scaffold(
          backgroundColor: _theme().extension<MiscordColors>()!.chat,
          body: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Composer(
                controller: controller,
                roomName: 'miscord-dev',
                onError: (_) {},
                members: [for (final g in sampleMembers) ...g.members],
                channels: [...server.channels, ...server.categories.expand((c) => c.channels)],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byType(TextField));
  await tester.enterText(find.byType(TextField), text);
  await _settleImages(tester);
  // The list floats in the app's overlay, above the Scaffold.
  await expectLater(find.byType(Overlay).first, fitsAndMatchesGolden('goldens/$golden'));
}

/// Messages with links of every kind and their preview cards.
Future<void> _renderLinks(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 940);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final controller = TimelineController(FakeTimeline(linkTimeline()));
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: MediaScope(
        cache: MediaCache(FixtureMedia()),
        child: Scaffold(
          backgroundColor: _theme().extension<MiscordColors>()!.chat,
          body: MessageList(controller: controller, roomName: 'miscord-dev', onError: (_) {}, resolveRoom: (_) => null),
        ),
      ),
    ),
  );
  await _settleImages(tester);
  await expectLater(find.byType(Scaffold), fitsAndMatchesGolden('goldens/link_previews.png'));
}

/// A server's channels with a channel's right-click menu open.
Future<void> _renderChannelMenu(WidgetTester tester) async {
  tester.view.physicalSize = const Size(560, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  void ignore(String _, [NotifyLevel? _]) {}
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: Scaffold(
        backgroundColor: _theme().extension<MiscordColors>()!.chat,
        body: Align(
          alignment: Alignment.topLeft,
          child: Container(
            width: 256,
            color: _theme().extension<MiscordColors>()!.sidebar,
            child: ChannelList(
              server: sampleServers.servers.first,
              selected: '!miscord',
              onSelect: (_) {},
              activitySelected: false,
              onActivity: () {},
              notify: NotifyActions(setLevel: ignore, markRead: ignore, setServerLevel: ignore, markServerRead: ignore),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('general'), buttons: kSecondaryButton);
  await tester.pumpAndSettle();
  // The menu lives in the app's overlay, above the scaffold.
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/channel_menu.png'));
}

/// Notification settings on a phone with two UnifiedPush distributors.
Future<void> _renderSettings(WidgetTester tester) async {
  tester.view.physicalSize = const Size(400, 1640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({Delivery.preferenceKey: Delivery.unifiedPush.name});

  final c = _theme().extension<MiscordColors>()!;
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: Scaffold(
        backgroundColor: c.chat,
        appBar: AppBar(backgroundColor: c.sidebar, foregroundColor: c.text, title: const Text('Settings')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
          children: [
            NotificationSettings(
              client: FakeClient(),
              supported: true,
              distributors: () async => ['io.heckel.ntfy', 'org.unifiedpush.distributor.nextpush'],
            ),
            const SizedBox(height: 32),
            PrivacySection(client: FakeClient()),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/settings_notifications.png'));
}

/// Sessions: this one unverified, others verified, unverified, unencrypted
/// and long inactive.
Future<void> _renderSessions(WidgetTester tester) async {
  tester.view.physicalSize = const Size(720, 760);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final client = FakeClient();
  client.deviceList = [
    for (final d in client.deviceList)
      d.current
          ? DeviceInfo(
              deviceId: d.deviceId,
              displayName: d.displayName,
              lastSeenTs: d.lastSeenTs,
              current: true,
              verified: false,
            )
          : d,
  ];
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: SessionsScreen(client: client, onVerify: () {}),
    ),
  );
  await tester.pumpAndSettle();
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/sessions.png'));
}

/// The new-message dialog with a search typed and two people picked.
Future<void> _renderNewMessage(WidgetTester tester) async {
  tester.view.physicalSize = const Size(560, 600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: MediaScope(
        cache: MediaCache(FixtureMedia()),
        child: Scaffold(
          backgroundColor: _theme().extension<MiscordColors>()!.rail,
          body: NewMessageDialog(client: FakeClient()),
        ),
      ),
    ),
  );
  await tester.enterText(find.byType(TextField), 'l');
  await tester.pump(const Duration(milliseconds: 400));
  await tester.tap(find.text('Lena'));
  await tester.tap(find.text('Lars'));
  await tester.pump();
  await tester.enterText(find.byType(TextField), 'e');
  await tester.pump(const Duration(milliseconds: 400));
  await _settleImages(tester);
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/new_message.png'));
}

/// A server dialog alone, on the rail's colour.
Future<void> _renderDialog(WidgetTester tester, Widget dialog, {double height = 640}) async {
  tester.view.physicalSize = Size(560, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: MediaScope(
        cache: MediaCache(FixtureMedia()),
        child: Scaffold(backgroundColor: _theme().extension<MiscordColors>()!.rail, body: dialog),
      ),
    ),
  );
}

/// Making a server: its name and who can join.
Future<void> _renderCreateServer(WidgetTester tester) async {
  await _renderDialog(tester, AddServerDialog(client: FakeClient(), ownerName: 'Sam'));
  await tester.tap(find.text('Create my own'));
  await tester.pump();
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/create_server.png'));
}

/// A text channel being named, in Discord's style.
Future<void> _renderCreateChannel(WidgetTester tester) async {
  await _renderDialog(
    tester,
    CreateChannelDialog(categoryName: 'Community', create: (_, _, _, _) async => '!new'),
    height: 760,
  );
  await tester.enterText(find.byType(TextField), 'Book Talk');
  await tester.pump();
  // Past the button's fade from disabled.
  await tester.pump(const Duration(milliseconds: 300));
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/create_channel.png'));
}

/// How Sam looks in Nerd Haven: a nickname, banner and bio of their own.
Future<void> _renderServerProfile(WidgetTester tester) async {
  final client = FakeClient()
    ..serverProfiles['!haven'] = const ServerProfile(
      name: 'Sam the Synth Tech',
      bio: 'Ask me about patch cables, MIDI clocks and why the bass is out of tune.',
      bannerUrl: 'mxc://example.org/landscape',
    );
  final profiles = ProfileStore(client);
  addTearDown(profiles.dispose);
  profiles.of(me);
  await _renderDialog(
    tester,
    ServerProfileDialog(client: client, server: sampleServers.servers.first, profiles: profiles),
    height: 700,
  );
  await tester.pump(const Duration(milliseconds: 200));
  await _settleImages(tester);
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/server_profile.png'));
}

/// Inviting to an open server: one person invited, the link below.
Future<void> _renderInvitePeople(WidgetTester tester) async {
  final client = FakeClient()..inviteLink = 'https://matrix.to/#/#haven:example.org';
  await _renderDialog(tester, InviteDialog(client: client, server: sampleServers.servers.first), height: 560);
  await tester.pump();
  await tester.enterText(find.byType(TextField), 'l');
  await tester.pump(const Duration(milliseconds: 400));
  await tester.tap(find.widgetWithText(OutlinedButton, 'Invite').first);
  await tester.pump();
  await _settleImages(tester);
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/invite_people.png'));
}

/// Server settings with the server being opened up, not yet saved.
Future<void> _renderServerSettings(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 1900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: MediaScope(
        cache: MediaCache(FixtureMedia()),
        child: RoomSettingsScreen(
          client: FakeClient(),
          roomId: '!haven',
          kind: SettingsKind.server,
          onEmoji: () {},
          onRoles: () {},
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.tap(find.text('Anyone with the link'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await _settleImages(tester);
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/server_settings.png'));
}

Future<void> _renderRoles(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: MediaScope(
        cache: MediaCache(FixtureMedia()),
        child: RolesScreen(client: FakeClient(), serverId: '!haven'),
      ),
    ),
  );
  await tester.pump();
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/roles.png'));

  // One role open, with a change waiting to be saved.
  tester.view.physicalSize = const Size(900, 1500);
  await tester.tap(find.text('Moderator'));
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  await tester.tap(find.widgetWithText(SwitchListTile, 'Ban members'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await _settleImages(tester);
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/role_editor.png'));
}

Future<void> _renderPrivateChannel(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 760);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final client = FakeClient()
    ..roomSettingsValue = const RoomSettings(
      name: 'mod-chat',
      topic: 'Reports, rule changes and who\'s on duty',
      open: false,
      knock: false,
      encrypted: true,
      listed: false,
      canRename: true,
      canChangeTopic: true,
      canChangeAvatar: true,
      canChangeAccess: true,
      private: true,
      canInvite: true,
      roles: ['!role-mod'],
      canChangeLook: true,
      linkPreviews: true,
      canChangeLinkPreviews: true,
      canChangeBackground: true,
      canChangeAddress: true,
      slowMode: 0,
      canChangeSlowMode: true,
      voiceKbps: 0,
      streamKbps: 0,
      owner: true,
      creator: false,
    );
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: MediaScope(
        cache: MediaCache(FixtureMedia()),
        child: RoomSettingsScreen(
          client: client,
          roomId: '!modchat',
          kind: SettingsKind.textChannel,
          serverId: '!haven',
          onAddMembers: () {},
          onDelete: () {},
          places: ChannelPlaces(
            current: '!staff',
            categories: const [('!general', 'Text Channels'), ('!staff', 'Staff Only')],
            top: true,
            move: (_) async {},
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/private_channel_roles.png'));
}

class _OAuthStore extends SessionStore {
  @override
  Future<LoginOptions> loginOptions(String server) async => const LoginOptions(
    homeserver: 'https://matrix-client.matrix.org/',
    oauth: true,
    oauthRegister: true,
    password: true,
    sso: false,
    ssoProviders: [],
    qr: true,
  );
}

Future<void> _renderLogin(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 640);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: LoginScreen(store: _OAuthStore(), onLoggedIn: (_) {}, openUrl: (_) async => true),
    ),
  );
  await tester.pumpAndSettle();
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/login.png'));
}

Future<void> _renderEmojiManager(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 820);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final client = FakeClient();
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: MediaScope(
        cache: MediaCache(FixtureMedia()),
        child: EmojiManager(
          client: client,
          source: const ServerEmoji('!haven', 'Nerd Haven'),
          pickImage: () async => (File('test/fixtures/avatar3.png').readAsBytesSync(), 'Party Parrot.png'),
        ),
      ),
    ),
  );
  await _settleImages(tester);
  await expectLater(find.byType(EmojiManager), fitsAndMatchesGolden('goldens/emoji_manager.png'));

  // Uploading suggests a name from the file and adds it to the server's pack.
  await tester.tap(find.text('Upload'));
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(find.widgetWithText(TextField, 'party_parrot'), findsOneWidget);
  await tester.tap(find.text('Add'));
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(client.added, [('!haven|m.room.image_pack|', 'party_parrot', true, false)]);
}

Future<void> _renderDiscordMove(WidgetTester tester) async {
  tester.view.physicalSize = const Size(700, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  const names = ['Mira', 'Theo', 'Juno', 'Sasha', 'Kit', 'Ren', 'Ola', 'Bea', 'Ash'];
  final moved = DiscordMoved(
    members: 42,
    invited: 23,
    moved: names.length,
    people: [for (final n in names) DiscordMover(name: n, userId: '@${n.toLowerCase()}:haven.chat')],
    readOnly: false,
    commands: true,
  );
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: Scaffold(
        body: DiscordMoveDialog(
          serverName: 'Haven',
          calls: DiscordMoveCalls(
            moved: () async => moved,
            announce: () async => moved,
            sendLinks: () async => 0,
            setReadOnly: (_) async => moved,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/discord_move.png'));
}

Future<void> _renderPackBrowser(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 820);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final client = FakeClient();
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: MediaScope(
        cache: MediaCache(FixtureMedia()),
        child: PackBrowser(calls: PackCalls.of(client)),
      ),
    ),
  );
  await _settleImages(tester);
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/pack_browser.png'));

  // A pack up close.
  await tester.tap(find.text('Haven stickers'));
  await _settleImages(tester);
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/pack_page.png'));

  // One of its pictures, to take for your own.
  await tester.tap(find.byTooltip(':gem:'));
  await _settleImages(tester);
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/emote_card.png'));
  await tester.tap(find.text('Add to my emoji'));
  await _settleImages(tester);
  expect(client.packCalls, ['copy user gem']);
}

Future<void> _renderProfileEditor(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1100, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: MediaScope(
        cache: MediaCache(FixtureMedia()),
        child: ProfileEditor(client: FakeClient()),
      ),
    ),
  );
  await _settleImages(tester);
  await tester.enterText(find.widgetWithText(TextField, 'reviewing'), 'reviewing the profile PR');
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await _settleImages(tester);
  await expectLater(find.byType(ProfileEditor), fitsAndMatchesGolden('goldens/profile_editor.png'));
}

/// A channel with one message formatted in HTML, the way a bridge or
/// another client might send it.
class _FormattedClient extends FakeClient {
  @override
  Future<RoomTimeline> openTimeline({required String roomId, required TimelineKind kind, String? thread}) async =>
      FakeTimeline([
        TimelineEntry.event(
          EventEntry(
            id: const ItemId.event(r'$formatted'),
            sender: '@kai:example.org',
            senderName: 'Kai',
            // Today, so the golden's timestamp doesn't change with the date.
            timestampMs: BigInt.from(
              DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day, 18, 5).millisecondsSinceEpoch,
            ),
            isOwn: false,
            viewOnce: false,
            editable: false,
            canReply: true,
            highlighted: false,
            content: const EntryContent.text(
              body: 'Release notes',
              html:
                  '<h2>Release notes</h2>'
                  '<p>Thanks <a href="https://matrix.to/#/@mira:example.org">Mira</a>! Details at https://example.org/notes. '
                  '<u>Underlined</u>, <font color="#e74c3c">red</font>, '
                  '<span data-mx-bg-color="#f1c40f" data-mx-color="#000000">highlighted</span>, '
                  'E = mc<sup>2</sup>, H<sub>2</sub>O, and the ending: <span data-mx-spoiler>it was a dream</span>.</p>'
                  '<ul><li>One<ul><li>One and a half</li></ul></li><li><b>Two</b> with <code>code</code></li></ul>'
                  '<blockquote><p>A quote, <em>emphasised</em></p></blockquote>'
                  '<table><thead><tr><th>Platform</th><th>Status</th></tr></thead>'
                  '<tbody><tr><td>Linux</td><td>Done</td></tr><tr><td>Windows</td></tr></tbody></table>'
                  '<pre><code class="language-rust">fn main() {\n    println!("hi");\n}\n</code></pre>',
              emote: false,
              notice: false,
              edited: false,
              emojiOnly: false,
            ),
            reactions: const [],
            sendState: const SendState.sent(),
            readBy: const [],
            playing: const [],
          ),
        ),
      ]);
}

/// Cards for links to code: a pull request, a commit, a closed issue and
/// lines of a file.
Future<void> _renderPostCards(WidgetTester tester) async {
  tester.view.physicalSize = const Size(600, 2050);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  PostMedia picture(String name) =>
      PostMedia(kind: PostMediaKind.image, url: 'https://cdn.example/$name.jpg', alt: name, width: 1000, height: 1000);
  final cards = [
    samplePostCards['https://bsky.app/profile/kiki.example/post/3abc']!,
    PostCard(
      url: 'https://bsky.app/profile/kiki.example/post/3def',
      network: PostNetwork.bluesky,
      site: 'Bluesky',
      authorName: 'Kiki',
      authorHandle: '@kiki.example',
      text: 'Five pictures from the window today',
      sensitive: false,
      media: [
        for (final n in ['one', 'two', 'three', 'four', 'five']) picture(n),
      ],
      replies: 3,
      reposts: 1,
      likes: 40,
    ),
    const PostCard(
      url: 'https://mastodon.example/@sage/1235',
      network: PostNetwork.fediverse,
      site: 'mastodon.example',
      authorName: 'Sage',
      authorHandle: '@sage@mastodon.example',
      text: 'Sage on the stairs',
      sensitive: false,
      media: [
        PostMedia(kind: PostMediaKind.video, url: 'https://files.mastodon.example/v.mp4', width: 1280, height: 720),
      ],
      replies: 0,
      reposts: 2,
      likes: 12,
    ),
    samplePostCards['https://mastodon.example/@sage/1234']!,
    const PostCard(
      url: 'https://tube.example/w/xqB8CSkHKC6BiNP245scrf',
      network: PostNetwork.peerTube,
      site: 'tube.example',
      authorName: 'ZIKMU',
      authorHandle: '@zikmu@tube.example',
      title: 'Building a cat tree from offcuts',
      text: 'Everything from the scrap pile, no new wood. Parts list and plans in the comments.',
      sensitive: false,
      media: [
        PostMedia(
          kind: PostMediaKind.video,
          url: 'https://tube.example/master.m3u8',
          width: 1280,
          height: 720,
          durationSecs: 754,
        ),
      ],
      likes: 31,
      views: 1204,
    ),
    const PostCard(
      url: 'https://youtu.be/aaaaaaaaaaa',
      network: PostNetwork.youTube,
      site: 'YouTube',
      authorName: 'Blender',
      authorHandle: '',
      title: 'Big Buck Bunny, the open movie',
      text: '',
      sensitive: false,
      media: [
        PostMedia(
          kind: PostMediaKind.embed,
          url: 'https://youtu.be/aaaaaaaaaaa',
          preview: 'https://i.ytimg.com/vi/aaaaaaaaaaa/hqdefault.jpg',
          width: 1280,
          height: 720,
          durationSecs: 634,
        ),
      ],
    ),
  ];
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: Builder(
        builder: (context) => Scaffold(
          backgroundColor: context.colors.chat,
          body: MediaScope(
            cache: MediaCache(FixtureMedia()),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [for (final card in cards) PostCardView(card: card, onOpen: (_) {})],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/post_cards.png'));
}

Future<void> _renderStoreCards(WidgetTester tester, Brightness brightness) async {
  tester.view.physicalSize = const Size(600, 2120);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final cards = [
    PostCard(
      url: 'https://store.steampowered.com/app/1/',
      network: PostNetwork.steam,
      site: 'Steam',
      authorName: '',
      authorHandle: '',
      title: 'Lighthouse Keeper',
      text: 'Keep the light burning through a winter of storms, ships and strange visitors on a rock at the end of the world.',
      sensitive: false,
      media: const [
        PostMedia(
          kind: PostMediaKind.video,
          url: 'https://example.org/trailer.m3u8',
          preview: 'https://example.org/landscape',
          width: 1280,
          height: 720,
        ),
      ],
      game: GameInfo(
        price: r'$9.99',
        originalPrice: r'$24.99',
        discountPercent: 60,
        // Counted from now, so the golden reads the same any day.
        saleEndsMs: BigInt.from(DateTime.now().add(const Duration(days: 3, hours: 2)).millisecondsSinceEpoch),
        release: 'Sep 17, 2025',
        comingSoon: false,
        earlyAccess: false,
        reviews: 'Very Positive',
        reviewCount: 12480,
        reviewPercent: 91,
        platforms: const ['Windows', 'macOS', 'Linux'],
        deck: 'Verified',
        genres: const ['Adventure', 'Indie', 'Simulation'],
        developers: const ['Tidewater Games'],
        metacritic: 86,
      ),
    ),
    PostCard(
      url: 'https://store.playstation.com/en-us/concept/1',
      network: PostNetwork.gameStore,
      site: 'PlayStation Store',
      authorName: '',
      authorHandle: '',
      title: 'Harbour Lights',
      text: 'Build bridges across a city of canals.',
      sensitive: false,
      media: const [],
      game: GameInfo(
        price: r'$0.99',
        originalPrice: r'$9.99',
        discountPercent: 90,
        saleEndsMs: BigInt.from(DateTime.now().add(const Duration(hours: 20, minutes: 30)).millisecondsSinceEpoch),
        release: 'Nov 19, 2020',
        comingSoon: false,
        earlyAccess: false,
        reviews: '3.2 ★',
        reviewCount: 153,
        platforms: const ['PS4', 'PS5'],
        genres: const ['Puzzle'],
        developers: const ['Headup Games'],
      ),
    ),
    PostCard(
      url: 'https://flathub.org/apps/org.example.Lighthouse',
      network: PostNetwork.appStore,
      site: 'Flathub',
      authorName: '',
      authorHandle: '',
      title: 'Lighthouse',
      text: 'Keep notes in plain text, synced between your devices.',
      sensitive: false,
      media: const [
        PostMedia(kind: PostMediaKind.image, url: 'https://example.org/landscape', width: 1280, height: 853),
      ],
      app: AppInfo(
        icon: 'mxc://example.org/avatar2',
        developer: 'Tidewater',
        verified: true,
        version: '2.4.1',
        updated: 'Dec 2, 2026',
        price: 'Free',
        installs: BigInt.from(184200),
        license: 'GPL-3.0-or-later',
        categories: const ['Office'],
        platforms: const [],
        install: 'flatpak install flathub org.example.Lighthouse',
      ),
    ),
    PostCard(
      url: 'https://www.instagram.com/p/abc/',
      network: PostNetwork.instagram,
      site: 'Instagram',
      authorName: 'sunset.club',
      authorHandle: '@sunset.club',
      authorAvatar: 'mxc://example.org/avatar2',
      text: 'Golden hour from the pier tonight 🌅 #sunset',
      sensitive: false,
      media: const [
        PostMedia(kind: PostMediaKind.image, url: 'https://example.org/landscape', width: 1280, height: 853),
      ],
      replies: 214,
      likes: 18342,
    ),
    const PostCard(
      url: 'https://clips.twitch.tv/Slug',
      network: PostNetwork.twitch,
      site: 'Twitch',
      authorName: 'speedrunner',
      authorHandle: '',
      title: 'Twitch clip',
      text: '',
      sensitive: false,
      media: [PostMedia(kind: PostMediaKind.embed, url: 'https://clips.twitch.tv/Slug', width: 1280, height: 720)],
    ),
  ];
  final theme = brightness == Brightness.dark ? _theme() : _theme(ShapeStyle.rounded, AppTheme.miscordLight);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme,
      home: Builder(
        builder: (context) => Scaffold(
          backgroundColor: context.colors.chat,
          body: MediaScope(
            cache: MediaCache(FixtureMedia()),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [for (final card in cards) PostCardView(card: card, onOpen: (_) {})],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
  await tester.pump();
  await expectLater(
    find.byType(MaterialApp),
    fitsAndMatchesGolden(brightness == Brightness.dark ? 'goldens/store_cards.png' : 'goldens/store_cards_light.png'),
  );
}

Future<void> _renderCodeCards(WidgetTester tester) async {
  tester.view.physicalSize = const Size(600, 820);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final cards = [
    const CodeCard(
      url: 'https://github.com/example/miscord',
      forge: 'GitHub',
      repo: 'example/miscord',
      kind: CodeCardKind.repository,
      title: 'example/miscord',
      description: 'A Discord-like Matrix client.',
      language: 'Dart',
      stars: 1240,
      forks: 38,
      labels: [],
      lines: [],
      archived: false,
      prerelease: false,
    ),
    CodeCard(
      url: 'https://github.com/example/miscord/releases/tag/v0.34.0',
      forge: 'GitHub',
      repo: 'example/miscord',
      kind: CodeCardKind.release,
      title: 'Miscord 0.34.0',
      description:
          'Calls that hold together: a call between two homeservers carries your voice, a dropped connection or a '
          'restart puts you back in, and joining a voice channel is a click.',
      tag: 'v0.34.0',
      createdMs: BigInt.from(clock().subtract(const Duration(hours: 3)).millisecondsSinceEpoch),
      labels: const [],
      lines: const [],
      archived: false,
      prerelease: false,
    ),
    sampleCodeCards['https://github.com/example/miscord/pull/42']!,
    const CodeCard(
      url: 'https://codeberg.org/example/miscord/commit/abcdef1',
      forge: 'Codeberg',
      repo: 'example/miscord',
      kind: CodeCardKind.commit,
      title: 'Ease the server colour out over the channel list',
      author: 'sam',
      additions: 42,
      deletions: 7,
      shortSha: 'abcdef1',
      labels: [],
      lines: [],
      archived: false,
      prerelease: false,
    ),
    const CodeCard(
      url: 'https://gitlab.com/example/miscord/-/issues/7',
      forge: 'GitLab',
      repo: 'example/miscord',
      kind: CodeCardKind.issue,
      number: 7,
      title: 'Emoji picker forgets the skin tone',
      state: CodeCardState.closed,
      author: 'kai',
      labels: [CodeLabel(name: 'bug')],
      comments: 1,
      lines: [],
      archived: false,
      prerelease: false,
    ),
    const CodeCard(
      url: 'https://github.com/example/miscord/blob/main/core/src/lib.rs#L10-L14',
      forge: 'GitHub',
      repo: 'example/miscord',
      kind: CodeCardKind.lines,
      title: 'core/src/lib.rs',
      firstLine: 10,
      lines: [
        '/// Where the user was last time.',
        'pub fn restore(dir: &Path) -> Option<Place> {',
        '    let bytes = std::fs::read(dir.join("place.json")).ok()?;',
        '    serde_json::from_slice(&bytes).ok()',
        '}',
      ],
      labels: [],
      archived: false,
      prerelease: false,
    ),
  ];
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: Builder(
        builder: (context) => Scaffold(
          backgroundColor: context.colors.chat,
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [for (final card in cards) CodeCardView(card: card, onOpen: (_) {})],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/code_cards.png'));
}

void main() {
  setUpAll(_loadFonts);
  // An hour after the sample messages' 10:00, for "5m ago" and the like.
  setUp(() {
    final now = DateTime.now();
    clock = () => DateTime(now.year, now.month, now.day, 11);
  });

  // A small phone with its text made larger, as people do: every label has
  // to fit, without spilling over or breaking a word across lines.
  // Up to twice the size, as WCAG asks text to go without anything lost.
  const scales = [1.3, 2.0];
  for (final scale in scales) {
    group('large text (×$scale) on a small phone', () {
      const phone = Size(360, 760);
      Future<void> check(
        WidgetTester tester, {
        String? server = '!haven',
        String? room = '!miscord',
        FakeClient? client,
        Future<void> Function(WidgetTester tester)? then,
        String? golden,
      }) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _render(
          tester,
          phone,
          golden ?? '',
          server: server,
          room: room,
          client: client,
          then: then,
          // The picture at the first scale only.
          compare: golden != null && scale == scales.first,
          capture: find.byType(MaterialApp),
        );
        expect(brokenWords(find.byType(MaterialApp)), isEmpty);
        expect(unlabelledTargets(), isEmpty);
        expect(unfocusableTargets(), isEmpty);
      }

      Future<void> openEvents(WidgetTester t) async {
        await t.tap(find.text('Events'));
        for (var i = 0; i < 3; i++) {
          await t.pump(const Duration(milliseconds: 300));
        }
      }

      testWidgets('conversation', (t) => check(t));
      testWidgets('channels', (t) => check(t, room: null));
      testWidgets('direct messages', (t) => check(t, server: null, room: null));
      testWidgets('events', (t) => check(t, room: null, client: _eventsClient(), then: openEvents));
      testWidgets('creating an event', (t) async {
        await check(
          t,
          room: null,
          client: _eventsClient(),
          then: (t) async {
            await openEvents(t);
            await t.tap(find.byTooltip('Create event'));
          },
          golden: 'event_editor_large_text.png',
        );
      });
      testWidgets('mentions', (t) => check(t, room: null, then: (t) => t.tap(find.text('Mentions'))));
      testWidgets('threads', (t) => check(t, then: _openThreads));
    });
  }

  testWidgets('phone: data brought in from another account', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = _ImportingClient();
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(),
        home: ImportScreen(client: client, export: _SampleExport(), passphrase: 'x'),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('import-start')));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/import_done_phone.png'));
  });

  testWidgets('phone: moved to another account', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(),
        home: HandoverScreen(client: _MovingClient(), ownUserId: '@sam:old.example', to: '@sam:miscord.me'),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('handover-run')));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/handover_done_phone.png'));
  });

  testWidgets('phone: a conversation kept in an export', (tester) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final export = _SampleExport();
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(),
        home: ArchiveReader(export: export, history: export.histories.first),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/archive_reader_phone.png'));
  });

  testWidgets('login: browser sign-in offered', _renderLogin);

  testWidgets('cards for links to code', _renderCodeCards);

  testWidgets('cards for links to posts', _renderPostCards);

  testWidgets('cards for games, Instagram and Twitch', (tester) => _renderStoreCards(tester, Brightness.dark));

  testWidgets('cards for games, light', (tester) => _renderStoreCards(tester, Brightness.light));

  testWidgets('desktop: server, channel, members', (tester) async {
    await _render(tester, const Size(1440, 900), 'home_desktop.png');
  });

  for (final (name, server, room) in [('server', '!haven', '!miscord'), ('home', null, null), ('a DM', null, '!dm1')]) {
    testWidgets('large text (×2) on a desktop: $name', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _render(tester, const Size(1280, 800), '', server: server, room: room, compare: false);
      expect(brokenWords(find.byType(HomeScreen)), isEmpty);
      expect(unlabelledTargets(), isEmpty);
    });
  }

  testWidgets('desktop: a channel with a background', (tester) async {
    channelBackgrounds.clear();
    await _render(
      tester,
      const Size(1440, 900),
      'channel_background.png',
      beforeCapture: _settleBackground,
      client: FakeClient()
        ..backgrounds['!miscord'] = const ChannelBackgrounds(
          server: ChannelBackground(url: 'mxc://example.org/landscape', toneJson: '{"blur":0.2,"vignette":0.4}'),
        ),
    );
  });

  testWidgets('desktop: a channel with a background, light', (tester) async {
    channelBackgrounds.clear();
    await _render(
      tester,
      const Size(1440, 900),
      'channel_background_light.png',
      beforeCapture: _settleBackground,
      appTheme: AppTheme.miscordLight,
      client: FakeClient()
        ..backgrounds['!miscord'] = const ChannelBackgrounds(
          own: ChannelBackground(url: 'mxc://example.org/landscape', toneJson: 'null'),
        ),
    );
  });

  testWidgets('desktop: server folders, one closed and one open', (tester) async {
    openFolders.value = {'open'};
    addTearDown(() => openFolders.value = const {});
    final client = FakeClient()
      ..accountSettings[ServerFolders.kind] = encodeFolders(const [
        ServerFolder(id: 'open', servers: ['!haven', '!rust']),
        ServerFolder(id: 'closed', name: 'Hobbies', color: 0x3ba55d, servers: ['!art', '!hike', '!book']),
      ]);
    await _render(tester, const Size(1440, 900), 'server_folders.png', client: client);
  });

  testWidgets('desktop: call settings, from the call\'s controls', (tester) async {
    final client = FakeClient()
      ..calls = const [
        RoomCall(roomId: '!hangout', userIds: ['@kai:example.org', '@lena:example.org', me]),
      ];
    await _render(
      tester,
      const Size(1440, 900),
      'call_settings.png',
      client: client,
      capture: find.byType(MaterialApp),
      then: (tester) async {
        await tester.tap(find.text('Hacking Hangout'));
        await _joinVoice(tester);
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }
        await tester.tap(find.byTooltip('Call settings').first);
      },
    );
    expect(find.text('Call settings'), findsWidgets);
    expect(find.text('Noise suppression'), findsOneWidget);
    // Music mode does without the processing, so it can't be switched on beside it.
    SwitchListTile processing(String title) => tester.widget(find.widgetWithText(SwitchListTile, title));
    expect(processing('Noise suppression').onChanged, isNotNull);
    await tester.tap(find.text('Music mode'));
    await tester.pump();
    expect(processing('Music mode').value, isTrue);
    expect(processing('Noise suppression').onChanged, isNull);
  });

  testWidgets('desktop: a server\'s workflows', (tester) async {
    tester.view.physicalSize = const Size(900, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(ShapeStyle.rounded),
        home: Builder(
          builder: (context) => Scaffold(
            backgroundColor: context.colors.chat,
            body: Center(
              child: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => WorkflowsDialog(
                    client: FakeClient(),
                    serverId: '!haven',
                    channels: const [('!welcome', 'welcome'), ('!general', 'general'), ('!mods', 'mods')],
                    load: () async => const [
                      Workflow(
                        id: 'w1',
                        name: 'Welcome',
                        enabled: true,
                        when: WorkflowWhen.join(),
                        postRoom: '!welcome',
                        postText: 'Welcome to Nerd Haven, {user}!',
                      ),
                      Workflow(
                        id: 'w2',
                        name: 'Weekly standup',
                        enabled: true,
                        when: WorkflowWhen.schedule(weekly: true, weekday: 0, time: '09:30', tz: 'Europe/Berlin'),
                        postRoom: '!general',
                        postText: 'What is everyone working on this week?',
                      ),
                      Workflow(
                        id: 'w3',
                        name: 'Moderator applications',
                        enabled: false,
                        when: WorkflowWhen.form(
                          room: '!general',
                          text: 'Want to help run Nerd Haven?',
                          button: 'Apply',
                          title: 'Your application',
                          fields: [WorkflowField(id: 'why', label: 'Why you?', paragraph: true, required_: true)],
                        ),
                        postRoom: '!mods',
                        postText: '{user} applied:\n{answers}',
                      ),
                    ],
                    bots: () async => const [],
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/workflows.png'));
  });

  testWidgets('desktop: picking a window to share, as on X11 and Windows', (tester) async {
    tester.view.physicalSize = const Size(1100, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Other screenshots stand in for what's on the screen and in the windows.
    final desktop = File('test/screenshots/goldens/home_dms.png').readAsBytesSync();
    final phone = File('test/screenshots/goldens/home_phone.png').readAsBytesSync();
    final channel = File('test/screenshots/goldens/channel_background.png').readAsBytesSync();
    final sources = [
      ShareSource(window: false, id: BigInt.one, title: ''),
      ShareSource(window: false, id: BigInt.two, title: ''),
      ShareSource(window: true, id: BigInt.from(3), title: 'Miscord'),
      ShareSource(window: true, id: BigInt.from(4), title: 'Phone emulator'),
      ShareSource(window: true, id: BigInt.from(5), title: 'synth-patch.md — Text Editor'),
    ];
    final pictures = {1: desktop, 2: channel, 3: desktop, 4: phone};
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(ShapeStyle.rounded),
        home: Builder(
          builder: (context) => Scaffold(
            backgroundColor: context.colors.chat,
            body: Center(
              child: TextButton(
                onPressed: () => pickScreen(
                  context,
                  sources: sources,
                  picture: (s) async => pictures[s.id.toInt()],
                  soundApps: [SoundApp(name: 'Music player')],
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Windows'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Miscord'));
    await _settleImages(tester);
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/share_picker.png'));
  });

  testWidgets('desktop: the soundboard, from the call\'s controls', (tester) async {
    final client = FakeClient()
      ..calls = const [
        RoomCall(roomId: '!hangout', userIds: ['@kai:example.org', '@lena:example.org', me]),
      ];
    await _render(
      tester,
      const Size(1440, 900),
      'soundboard.png',
      client: client,
      capture: find.byType(MaterialApp),
      then: (tester) async {
        await tester.tap(find.text('Hacking Hangout'));
        await _joinVoice(tester);
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 300));
        }
        await tester.tap(find.byTooltip('Soundboard').first);
      },
    );
    expect(find.text('Sad trombone'), findsOneWidget);
  });

  testWidgets('desktop: a message formatted in HTML', (tester) async {
    await _render(tester, const Size(1440, 900), 'formatted_message.png', client: _FormattedClient());
  });

  testWidgets('desktop: in a voice channel, someone speaking', (tester) async {
    final client = FakeClient()
      ..calls = const [
        RoomCall(roomId: '!hangout', userIds: ['@kai:example.org', '@lena:example.org', me]),
      ];
    await _render(
      tester,
      const Size(1440, 900),
      'voice_desktop.png',
      client: client,
      then: (tester) async {
        await tester.tap(find.text('Hacking Hangout'));
        await _joinVoice(tester);
      },
    );
    expect(client.joinedCalls, ['!hangout']);
  });

  for (final shape in [ShapeStyle.round, ShapeStyle.squircle, ShapeStyle.clipped, ShapeStyle.sharp]) {
    testWidgets('desktop in ${shape.name} shapes', (tester) async {
      await _render(tester, const Size(1440, 900), 'shapes_${shape.name}.png', shape: shape);
    });
  }

  for (final id in ['miscord-light', 'nord', 'catppuccin-latte', 'gruvbox-dark', 'fuchsia', 'aurora', 'cotton-candy']) {
    testWidgets('desktop in the $id theme', (tester) async {
      final theme = builtInThemes.firstWhere((t) => t.id == id);
      await _render(tester, const Size(1440, 900), 'theme_$id.png', appTheme: theme);
    });
  }

  testWidgets('desktop: compact messages', (tester) async {
    await _render(
      tester,
      const Size(1440, 900),
      'home_desktop_compact.png',
      look: const AppearanceSettings(density: MessageDensity.compact),
    );
  });

  testWidgets('desktop: a super reaction bursting', (tester) async {
    final client = FakeClient();
    await _render(
      tester,
      const Size(1440, 900),
      'home_desktop_super_reaction.png',
      client: client,
      beforeCapture: (tester) async {
        client.superReactions.add(
          const SuperReaction(
            roomId: '!miscord',
            eventId: r'$shipit',
            key: '🚀',
            sender: '@lena:example.org',
            upgraded: false,
          ),
        );
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
      },
    );
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('readme: a reaction made super levels up and bursts', skip: _readmeFrames == null, (tester) async {
    final client = FakeClient();
    await _render(
      tester,
      const Size(1440, 900),
      'readme',
      client: client,
      compare: false,
      beforeCapture: (tester) async {
        for (var i = 0; i < 6; i++) {
          await _frame(tester, 'super_${i.toString().padLeft(3, '0')}');
        }
        client.superReactions.add(
          const SuperReaction(
            roomId: '!miscord',
            eventId: r'$shipit',
            key: '🚀',
            sender: '@lena:example.org',
            upgraded: true,
          ),
        );
        await tester.pump();
        for (var i = 6; i < 6 + 56; i++) {
          await tester.pump(const Duration(milliseconds: 40));
          await _frame(tester, 'super_${i.toString().padLeft(3, '0')}');
        }
      },
    );
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('desktop: larger chat text', (tester) async {
    await _render(
      tester,
      const Size(1440, 900),
      'home_desktop_large_text.png',
      look: const AppearanceSettings(chatTextSize: 18, groupSpacing: 20),
    );
  });

  testWidgets('settings: appearance', (tester) async {
    tester.view.physicalSize = const Size(720, 2240);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final appearance = Appearance(const AppearanceSettings(shape: ShapeStyle.clipped));
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(ShapeStyle.clipped),
        home: AppearanceScope(
          appearance: appearance,
          child: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [AppearanceSection(appearance: appearance, appIcons: _FixedIcon())],
            ),
          ),
        ),
      ),
    );
    // The icon previews decode outside the fake clock.
    await tester.runAsync(() async {
      for (final element in find.byType(Image).evaluate()) {
        await precacheImage((element.widget as Image).image, element);
      }
    });
    await tester.pump();
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/settings_appearance.png'));
  });

  for (final density in MessageDensity.values) {
    testWidgets('settings: message header, ${density.name}', (tester) async {
      // The time's examples are written from today: a day of their own.
      clock = () => DateTime(2026, 12, 11, 11);
      tester.view.physicalSize = const Size(720, 1500);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final appearance = Appearance(AppearanceSettings(density: density));
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: _theme(ShapeStyle.rounded),
          home: AppearanceScope(
            appearance: appearance,
            child: MessageHeaderScreen(appearance: appearance),
          ),
        ),
      );
      await tester.pump();
      await expectLater(
        find.byType(MaterialApp),
        fitsAndMatchesGolden('goldens/settings_message_header_${density.name}.png'),
      );
    });
  }

  testWidgets('settings: voice and audio, manual sensitivity', (tester) async {
    SharedPreferences.setMockInitialValues({
      'voice.settings': '{"auto_sensitivity": false, "threshold": -45, "input_volume": 1.1}',
    });
    tester.view.physicalSize = const Size(720, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final voice = Voice(_NoVoice(), ownId: me);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(ShapeStyle.rounded),
        home: VoiceSettingsScreen(
          voice: voice,
          supported: true,
          devices: () async => const AudioDevices(
            inputs: [
              AudioDevice(id: 'alsa_input.usb-blue', name: 'Blue Yeti'),
              AudioDevice(id: 'alsa_input.pci-analog', name: 'Built-in Audio Analog Stereo'),
            ],
            outputs: [
              AudioDevice(id: 'alsa_output.usb-headset', name: 'HyperX Cloud II'),
              AudioDevice(id: 'alsa_output.pci-analog', name: 'Built-in Audio Analog Stereo'),
            ],
            defaultInput: 'alsa_input.usb-blue',
            defaultOutput: 'alsa_output.usb-headset',
          ),
          listen: (settings, {required loopback}) => _SteadyMic(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/settings_voice.png'));
  });

  testWidgets('settings: other chat apps, and signing in to one with a code to scan', (tester) async {
    tester.view.physicalSize = const Size(720, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const qr = BridgeFlow(id: 'qr', name: 'QR', description: 'Scan a QR code from the WhatsApp app');
    const phone = BridgeFlow(id: 'phone', name: 'Pairing code', description: 'Type a code into the WhatsApp app');
    final client = FakeClient()
      ..bridgesOffered = ['whatsapp', 'signal', 'telegram']
      ..bridges['whatsapp'] = const ChatBridge(
        id: 'whatsapp',
        name: 'WhatsApp',
        icon: '',
        flows: [qr, phone],
        logins: [],
      )
      ..bridges['signal'] = const ChatBridge(
        id: 'signal',
        name: 'Signal',
        icon: '',
        flows: [BridgeFlow(id: 'qr', name: 'QR', description: '')],
        logins: [BridgeLogin(id: 'u1', name: '+1 555 0100', state: 'CONNECTED', working: true)],
      )
      ..bridges['telegram'] = const ChatBridge(
        id: 'telegram',
        name: 'Telegram',
        icon: '',
        flows: [BridgeFlow(id: 'phone', name: 'Phone number', description: '')],
        logins: [
          BridgeLogin(id: 't1', name: '@mira', state: 'BAD_CREDENTIALS', problem: 'Session revoked', working: false),
        ],
      )
      ..bridgeChats['telegram'] = 12;
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(ShapeStyle.rounded),
        home: SettingsPage(
          title: 'Other chat apps',
          children: [ChatAppsSettings(client: client)],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Signed out: sign in again'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/settings_chat_apps.png'));

    // WhatsApp: two ways in; the QR code, scanned, then a second step
    // asking for something, then signed in.
    client.bridgeSteps.addAll(<BridgeLoginStep>[
      BridgeLoginStep(
        process: 'p1',
        stepId: 'fi.mau.whatsapp.qr',
        instructions: 'Scan the QR code with the WhatsApp app on your phone.',
        ask: BridgeAsk.show_(kind: 'qr', data: '2@abc', imageUrl: '', modules: _qrModules, width: 21),
      ),
      const BridgeLoginStep(
        process: 'p1',
        stepId: 'fi.mau.whatsapp.name',
        instructions: '',
        ask: BridgeAsk.fields(
          fields: [
            BridgeField(
              id: 'device',
              kind: 'username',
              name: 'Device name',
              description: '',
              defaultValue: '',
              optional: false,
              pattern: r'^\w+$',
              options: [],
              cookie: '',
              cookieDomain: '',
              localStorage: '',
              special: '',
            ),
          ],
        ),
      ),
    ]);
    client.bridges['whatsapp'] = const ChatBridge(
      id: 'whatsapp',
      name: 'WhatsApp',
      icon: '',
      flows: [qr, phone],
      logins: [BridgeLogin(id: 'w1', name: '+44 7700 900123', state: 'CONNECTING', working: true)],
    );
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();
    expect(find.text('How would you like to sign in?'), findsOneWidget);
    await tester.tap(find.text('QR'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('bridge-qr')), findsOneWidget);
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/bridge_login_qr.png'));

    client.scanned.complete();
    await tester.pumpAndSettle();
    expect(client.bridgeLog, ['start whatsapp qr', 'scanned fi.mau.whatsapp.qr']);
    await tester.enterText(find.byKey(const ValueKey('bridge-field-device')), 'not ok!');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text("That Device name doesn't look right."), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('bridge-field-device')), 'desk');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(client.bridgeLog.last, 'answer fi.mau.whatsapp.name device=desk');
    expect(find.text('Signed in. Your WhatsApp chats are on their way, as DMs and groups.'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('+44 7700 900123'), findsOneWidget, reason: 'the list catches up');
    expect(client.bridgeLog.where((l) => l.startsWith('cancel')), isEmpty, reason: 'signed in, not given up');

    // Signing an account out.
    await tester.tap(find.text('Sign out').first);
    await tester.pumpAndSettle();
    expect(client.bridgeLog.last, startsWith('log out '));
  });

  testWidgets('a bridge signed in to on a web page: its token and cookie pasted', (tester) async {
    final client = FakeClient();
    client.bridgeSteps.add(
      const BridgeLoginStep(
        process: 'p2',
        stepId: 'fi.mau.slack.login.enter_auth_token',
        instructions: 'Enter a JSON object with your auth token and cookie token, or a cURL command.',
        ask: BridgeAsk.cookies(
          url: 'https://slack.com/signin',
          script: 'new Promise(r => r({}))',
          fields: [
            BridgeField(
              id: 'auth_token',
              kind: 'cookie',
              name: 'Auth token',
              description: '',
              defaultValue: '',
              optional: false,
              pattern: r'^xoxc-.+$',
              options: [],
              cookie: '',
              cookieDomain: '',
              localStorage: '',
              special: '',
            ),
            BridgeField(
              id: 'cookie_token',
              kind: 'cookie',
              name: 'Cookie token',
              description: '',
              defaultValue: '',
              optional: false,
              pattern: r'^xoxd-[a-zA-Z0-9/+=]+$',
              options: [],
              cookie: 'd',
              cookieDomain: 'slack.com',
              localStorage: '',
              special: '',
            ),
          ],
          page: BridgePage(initScript: '', cookies: [], hidden: false, scriptRequired: false, doneAt: ''),
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: _theme(ShapeStyle.rounded),
        home: Scaffold(
          body: BridgeLoginDialog(
            client: client,
            bridge: const ChatBridge(
              id: 'slack',
              name: 'Slack',
              icon: '',
              flows: [BridgeFlow(id: 'token', name: 'Token', description: '')],
              logins: [],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('JSON object'), findsNothing, reason: "the bridge's words are for its own chat");
    expect(find.text('https://slack.com/signin'), findsOneWidget);
    expect(find.textContaining('“d” cookie for slack.com'), findsOneWidget);
    expect(find.textContaining('Starts with xoxc-'), findsOneWidget);
    // The script's line, pasted, fills in the token; the cookie as the
    // browser shows it, %-escaped and quoted.
    await tester.enterText(find.byKey(const ValueKey('bridge-field-auth_token')), '{"auth_token":"xoxc-123"}');
    await tester.enterText(find.byKey(const ValueKey('bridge-field-cookie_token')), '"xoxd-a%2Fb%3D"');
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(client.bridgeLog, [
      'start slack token',
      'cookies fi.mau.slack.login.enter_auth_token auth_token=xoxc-123,cookie_token=xoxd-a/b=',
    ]);
    expect(find.textContaining('Your Slack chats are on their way'), findsOneWidget);
  });

  testWidgets('settings: out of office, and meetings from the calendar', (tester) async {
    tester.view.physicalSize = const Size(720, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({
      MeetingStatus.urlKey: 'https://calendar.example.org/private-3f9a/basic.ics',
      MeetingStatus.onKey: true,
    });
    final client = FakeClient()
      ..away = OutOfOffice(
        message: "I'm on holiday until the 5th. For anything urgent, ask Mira.",
        sinceMs: BigInt.from(DateTime(2026, 12, 20).millisecondsSinceEpoch),
        untilMs: BigInt.from(DateTime(2027, 1, 5).millisecondsSinceEpoch),
      );
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(ShapeStyle.rounded),
        home: SettingsPage(
          title: 'Out of office',
          children: [
            AwaySettings(
              client: client,
              busy: (url) async => CalendarBusy(
                untilMs: BigInt.from(DateTime(2026, 12, 16, 10, 30).millisecondsSinceEpoch),
                title: 'Stand-up',
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check now'));
    await tester.pumpAndSettle();
    expect(find.textContaining('In a meeting until 10:30'), findsOneWidget);
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/settings_away.png'));

    // Back: the reply's off.
    await tester.tap(find.text("I'm out of office"));
    await tester.pumpAndSettle();
    expect(client.away, isNull);
  });

  testWidgets('call: a board to draw on, with the pen out', (tester) async {
    tester.view.physicalSize = const Size(900, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ink = _FakeInk();
    final voice = Voice(_InCall(), ownId: me, ink: ink);
    addTearDown(voice.dispose);
    voice.join('!voice');
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(ShapeStyle.rounded),
        home: Scaffold(
          body: ListenableBuilder(
            listenable: voice,
            builder: (context, _) => CallStage(voice: voice, roomId: '!voice'),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(voice.drawing, isNotNull);
    expect(find.byTooltip('Draw'), findsNothing, reason: 'nothing to draw on yet');

    // Ann's board, which she opened before we came.
    ink.heard.add(
      const InkHeard.ink(
        from: '@ann:example.org:LAPTOP',
        ink: CallInk.board(open: true, background: BoardBackground.color(argb: 0xFFFFFFFF)),
      ),
    );
    ink.heard.add(
      InkHeard.ink(
        from: '@ann:example.org:LAPTOP',
        ink: CallInk.stroke(
          surface: 'board:@ann:example.org:LAPTOP',
          id: 1,
          color: 0xFF3FA9F5,
          width: 0.006,
          points: Float32List.fromList([0.15, 0.6, 0.25, 0.4, 0.35, 0.55, 0.45, 0.3, 0.55, 0.5]),
          end: true,
        ),
      ),
    );
    ink.heard.add(
      const InkHeard.ink(
        from: '@ann:example.org:LAPTOP',
        ink: CallInk.pointer(surface: 'board:@ann:example.org:LAPTOP', x: 0.6, y: 0.45),
      ),
    );
    await tester.pump();
    expect(find.textContaining("'s board"), findsOneWidget);
    await tester.tap(find.byTooltip('Draw'));
    await tester.pump();

    // A line of ours across it, sent as it's drawn.
    final board = tester.getRect(find.byType(BoardView));
    final gesture = await tester.startGesture(board.topLeft + Offset(board.width * 0.2, board.height * 0.8));
    for (var i = 1; i <= 10; i++) {
      await gesture.moveTo(board.topLeft + Offset(board.width * (0.2 + i * 0.05), board.height * (0.8 - i * 0.02)));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 100));
    final ours = [
      for (final (i, _) in ink.sent)
        if (i case CallInk_Stroke s) s,
    ];
    expect(ours, isNotEmpty);
    expect(ours.every((s) => s.surface == 'board:@ann:example.org:LAPTOP'), isTrue);
    expect(ours.last.end, isTrue);
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/call_board.png'));
  });

  testWidgets('settings: push to talk, with the desktop\'s shortcut and a key in the window', (tester) async {
    SharedPreferences.setMockInitialValues({
      'voice.settings': '{"push_to_talk": true, "talk_key": ${LogicalKeyboardKey.backquote.keyId}}',
    });
    addTearDown(() => SharedPreferences.setMockInitialValues({}));
    tester.view.physicalSize = const Size(720, 680);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final voice = Voice(_NoVoice(), ownId: me, shortcut: _BoundShortcut());
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(ShapeStyle.rounded),
        home: VoiceSettingsScreen(
          voice: voice,
          supported: true,
          devices: () async => const AudioDevices(inputs: [], outputs: []),
          listen: (settings, {required loopback}) => _SteadyMic(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/settings_push_to_talk.png'));
  });

  testWidgets('verifying by comparing emoji', (tester) async {
    tester.view.physicalSize = const Size(640, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final steps = StreamController<VerificationStep>.broadcast();
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(ShapeStyle.rounded),
        home: DefaultTextStyle.merge(
          style: const TextStyle(fontFamilyFallback: ['Noto Color Emoji']),
          child: Scaffold(
            body: EmojiVerificationDialog(flow: Future.value(_StepsFlow(steps.stream)), other: 'Pixel 9'),
          ),
        ),
      ),
    );
    await tester.pump();
    steps.add(
      const VerificationStep.emojis([
        VerificationEmoji(symbol: '🐶', name: 'Dog'),
        VerificationEmoji(symbol: '🔑', name: 'Key'),
        VerificationEmoji(symbol: '🎸', name: 'Guitar'),
        VerificationEmoji(symbol: '🌵', name: 'Cactus'),
        VerificationEmoji(symbol: '🚀', name: 'Rocket'),
        VerificationEmoji(symbol: '🍄', name: 'Mushroom'),
        VerificationEmoji(symbol: '⚓', name: 'Anchor'),
      ]),
    );
    await tester.pump();
    await tester.pump();
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/verify_emoji.png'));
  });

  testWidgets('setting up secure backup: the key to save', (tester) async {
    tester.view.physicalSize = const Size(640, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(ShapeStyle.rounded),
        home: Scaffold(body: RecoveryDialog(client: FakeClient(), firstTime: true)),
      ),
    );
    expect(find.text('Keep your messages safe'), findsOneWidget, reason: 'offered by itself after signing up');
    expect(find.text('Not now'), findsOneWidget);
    await tester.tap(find.text('Set up'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Save your recovery key'), findsOneWidget);
    expect(find.text('Save to a file'), findsOneWidget);
    // It can't be closed until it's kept somewhere.
    FilledButton done() => tester.widget<FilledButton>(find.widgetWithText(FilledButton, "I've saved it"));
    expect(done().onPressed, isNull);
    await tester.tap(find.byKey(const ValueKey('recovery-kept')));
    await tester.pump();
    expect(done().onPressed, isNotNull);
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/recovery_key.png'));
  });

  testWidgets('deleting the account: what goes and what stays', (tester) async {
    tester.view.physicalSize = const Size(720, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(ShapeStyle.rounded),
        home: Scaffold(
          body: DeleteAccountDialog(
            userId: '@kai:miscord.me',
            delete: (_, _) async => const SignOut.done(),
            open: (_) async {},
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'kai');
    await tester.pump();
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/delete_account.png'));
  });

  testWidgets('proxy: Tor on this device, tried', (tester) async {
    tester.view.physicalSize = const Size(720, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(ShapeStyle.rounded),
        home: Scaffold(
          body: SettingsPage(
            title: 'Proxy',
            children: [
              ProxySection(
                server: 'miscord.me',
                inUse: const ProxySettings(),
                load: () async => const ProxySettings(),
                save: (_, {required now}) async {},
                check: (_, _) async => const Duration(milliseconds: 840),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('proxy-tor')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test'));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/proxy.png'));
  });

  testWidgets('narrow desktop: member list collapses', (tester) async {
    await _render(tester, const Size(860, 760), 'home_narrow.png');
  });

  testWidgets('desktop: a server\'s events', (tester) async {
    await _render(
      tester,
      const Size(1440, 900),
      'events_desktop.png',
      client: _eventsClient(),
      then: (t) async {
        await t.tap(find.text('Events'));
      },
    );
  });

  testWidgets('desktop: creating an event', (tester) async {
    await _render(
      tester,
      const Size(1440, 900),
      'event_editor.png',
      client: _eventsClient(),
      capture: find.byType(MaterialApp),
      then: (t) async {
        await t.tap(find.text('Events'));
        for (var i = 0; i < 3; i++) {
          await t.pump(const Duration(milliseconds: 300));
        }
        await t.tap(find.text('Create event').first);
      },
    );
  });

  testWidgets('desktop: a server\'s events by the month', (tester) async {
    await _render(
      tester,
      const Size(1440, 900),
      'events_month.png',
      client: _eventsClient(),
      then: (t) async {
        await t.tap(find.text('Events'));
        for (var i = 0; i < 3; i++) {
          await t.pump(const Duration(milliseconds: 300));
        }
        await t.tap(find.byTooltip('Month'));
      },
    );
  });

  testWidgets('desktop: verifying someone, to one side of the chat', (tester) async {
    // Home's welcome back shows here: away a week, whatever today is.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('last_here_ms', clock().subtract(const Duration(days: 7)).millisecondsSinceEpoch);
    final dock = VerificationDock();
    final flow = _StillFlow(const VerificationStep.emojis(_verificationEmoji));
    await _render(
      tester,
      const Size(1440, 900),
      'verification_desktop.png',
      server: null,
      room: '!dm1',
      dock: dock,
      capture: find.byType(MaterialApp),
      then: (t) async => dock.show(flow: Future.value(flow), other: 'Mira'),
    );
  });

  testWidgets('phone: a verification put aside', (tester) async {
    final dock = VerificationDock();
    await _render(
      tester,
      const Size(400, 860),
      'verification_phone.png',
      server: null,
      room: '!dm1',
      dock: dock,
      capture: find.byType(MaterialApp),
      then: (t) async {
        final d = dock.show(
          flow: Future.value(_StillFlow(const VerificationStep.emojis(_verificationEmoji))),
          other: 'Mira',
        );
        await t.pump();
        dock.putAside(d);
      },
    );
  });

  testWidgets('desktop: upcoming events in every server', (tester) async {
    await _render(
      tester,
      const Size(1440, 900),
      'events_upcoming.png',
      client: _eventsClient(),
      server: null,
      room: null,
      then: (t) async {
        await t.tap(find.text('Upcoming'));
      },
    );
  });

  testWidgets('phone: a server\'s events', (tester) async {
    await _render(
      tester,
      const Size(400, 860),
      'events_phone.png',
      client: _eventsClient(),
      room: null,
      then: (t) async {
        await t.tap(find.text('Events'));
      },
    );
  });

  testWidgets('phone: conversation', (tester) async {
    await _render(tester, const Size(400, 860), 'home_phone.png');
  });

  testWidgets('desktop: thread beside the channel', (tester) async {
    await _render(
      tester,
      const Size(1440, 900),
      'thread_desktop.png',
      then: (t) async {
        final list = find.descendant(of: find.byType(MessageList), matching: find.byType(Scrollable)).first;
        await t.scrollUntilVisible(find.text('4 replies'), 200, scrollable: list);
        // It may already be built just above the view; bring it in.
        await t.ensureVisible(find.text('4 replies'));
        // Up from the bottom edge, where the jump-to-present bar covers it.
        await t.drag(list, const Offset(0, -420));
        await t.pump();
        await t.pump();
        await t.tap(find.text('4 replies'));
      },
    );
  });

  testWidgets('desktop: thread list', (tester) async {
    // Read before Mira's newest reply in Lena's thread, so it's new there
    // and under Lena's message.
    final client = FakeClient()..readAts['!miscord'] = sampleThreads.first.latest!.timestampMs.toInt() - 60000;
    await _render(
      tester,
      const Size(1440, 900),
      'threads_desktop.png',
      client: client,
      then: (t) => t.tap(find.byTooltip('Threads')),
    );
  });

  testWidgets('desktop: followed threads under their channel, one opened from there', (tester) async {
    // Both followed; Lena's has a reply we haven't read.
    final client = FakeClient()
      ..readAts['!miscord'] = sampleThreads.first.latest!.timestampMs.toInt() - 60000
      ..accountSettings[FollowedThreads.kind] = jsonEncode({
        'rooms': {
          '!miscord': [r'$lena-icon', r'$release'],
        },
      });
    await _render(
      tester,
      const Size(1440, 900),
      'followed_threads.png',
      client: client,
      then: (t) async {
        expect(find.byType(FollowedThreadRow), findsNWidgets(2));
        await t.tap(find.descendant(of: find.byType(FollowedThreadRow), matching: find.textContaining('Release')));
      },
    );
    expect(find.byType(ThreadPanel), findsOneWidget);
    // The open one is highlighted, the other not.
    final rows = tester.widgetList<FollowedThreadRow>(find.byType(FollowedThreadRow));
    expect({for (final r in rows) r.thread.rootId: r.active}, {r'$lena-icon': false, r'$release': true});
  });

  testWidgets('desktop: pinned messages', (tester) async {
    await _render(
      tester,
      const Size(1440, 900),
      'pins_desktop.png',
      then: (t) => t.tap(find.byTooltip('Pinned messages')),
    );
  });

  testWidgets('desktop: search results', (tester) async {
    await _render(
      tester,
      const Size(1440, 900),
      'search_desktop.png',
      then: (t) async {
        await t.tap(find.text('Search'));
        await t.pump(const Duration(milliseconds: 300));
        await t.enterText(find.descendant(of: find.byType(SearchPanel), matching: find.byType(TextField)), 'space');
        await t.testTextInput.receiveAction(TextInputAction.search);
      },
    );
  });

  testWidgets('phone: in a voice channel, the call bar over its chat', (tester) async {
    final client = FakeClient()
      ..calls = const [
        RoomCall(roomId: '!hangout', userIds: ['@kai:example.org', '@lena:example.org', me]),
      ];
    await _render(
      tester,
      const Size(400, 860),
      'voice_phone.png',
      client: client,
      then: (t) async {
        await t.tap(find.byIcon(Icons.arrow_back_rounded));
        await t.pumpAndSettle();
        await t.tap(find.text('Hacking Hangout'));
        await _joinVoice(t);
      },
    );
    expect(client.joinedCalls, ['!hangout']);
    expect(find.byType(CallBar), findsOneWidget);
    expect(find.byType(CallStage), findsOneWidget, reason: 'the call itself over its chat');
  });

  testWidgets('phone: thread page', (tester) async {
    await _render(
      tester,
      const Size(400, 860),
      'thread_phone.png',
      then: (t) async {
        await _openThreads(t);
        await t.pump(const Duration(seconds: 1));
        await t.tap(find.text('New server icon draft, thoughts?'));
      },
      capture: find.byType(ThreadPanel),
    );
  });

  testWidgets('desktop: profile card from the member list', (tester) async {
    await _render(
      tester,
      const Size(1440, 900),
      'profile_desktop.png',
      then: (t) => t.tap(find.descendant(of: find.byType(MemberList), matching: find.text('Mira'))),
      capture: find.byType(MaterialApp),
    );
  });

  testWidgets('desktop: profile card with roles to give and take', (tester) async {
    await _render(
      tester,
      const Size(1440, 900),
      'profile_roles.png',
      then: (t) async {
        await t.tap(find.descendant(of: find.byType(MemberList), matching: find.text('Kai')));
        for (var i = 0; i < 5; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        await t.tap(find.byTooltip('Add role'));
      },
      capture: find.byType(MaterialApp),
    );
  });

  testWidgets('phone: profile card sheet', (tester) async {
    await _render(
      tester,
      const Size(400, 860),
      'profile_phone.png',
      then: (t) => t.tap(find.text('Mira').first),
      capture: find.byType(MaterialApp),
    );
  });

  testWidgets('profile editor with unsaved changes', _renderProfileEditor);

  testWidgets('profile effects, part way through', (tester) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const colors = [Color(0xFFFF7EB3), Color(0xFFB57BFF), Color(0xFF7AC8FF)];
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final effect in profileEffects)
                  Container(
                    key: ValueKey(effect.id),
                    width: 200,
                    height: 260,
                    clipBehavior: Clip.antiAlias,
                    decoration: ShapeDecoration(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF3A2A4A), Color(0xFF1F2030)],
                      ),
                    ),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: ProfileEffectLayer(effect: effect.id, colors: colors),
                        ),
                        Positioned(
                          left: 12,
                          bottom: 10,
                          child: Text(effect.name, style: const TextStyle(color: Colors.white)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 2400));
    await expectLater(find.byType(Scaffold), fitsAndMatchesGolden('goldens/profile_effects.png'));
    await tester.pump(ProfileEffectLayer.length);
  });

  testWidgets('sessions', _renderSessions);

  testWidgets('emoji picker with the server\'s emoji', (tester) async {
    await _render(
      tester,
      const Size(1100, 800),
      'emoji_picker.png',
      then: (t) => t.tap(find.byTooltip('Emoji')),
      capture: find.byType(MaterialApp),
      platform: TargetPlatform.linux,
    );
  });

  testWidgets('phone: emoji where the keyboard goes', (tester) async {
    await _render(
      tester,
      const Size(400, 860),
      'emoji_panel_phone.png',
      then: (t) => t.tap(find.byTooltip('Emoji')),
      capture: find.byType(MaterialApp),
    );
  });

  testWidgets('server emoji manager and uploading', _renderEmojiManager);

  testWidgets('emoji packs: browsing, a pack, an emoji card', _renderPackBrowser);

  testWidgets('moving from Discord', _renderDiscordMove);

  testWidgets('sticker picker', (tester) async {
    await _render(
      tester,
      const Size(1100, 800),
      'sticker_picker.png',
      then: (t) => t.tap(find.byTooltip('Stickers')),
      capture: find.byType(MaterialApp),
      platform: TargetPlatform.linux,
    );
  });

  testWidgets('mentions inbox, everywhere', (tester) async {
    await _render(
      tester,
      const Size(1440, 900),
      'mentions_desktop.png',
      server: null,
      room: null,
      then: (t) => t.tap(find.text('Mentions')),
    );
  });

  testWidgets('friends, online first', (tester) async {
    await _render(
      tester,
      const Size(1440, 900),
      'friends_desktop.png',
      server: null,
      room: null,
      then: (t) async {
        await t.tap(find.text('Friends'));
        await t.pump();
        await t.tap(find.text('All'));
      },
    );
  });

  testWidgets('unreads, everywhere', (tester) async {
    await _render(
      tester,
      const Size(1440, 900),
      'unreads_desktop.png',
      server: null,
      room: null,
      then: (t) => t.tap(find.text('Catch up')),
    );
  });

  testWidgets('phone: a server\'s mentions', (tester) async {
    await _render(
      tester,
      const Size(400, 860),
      'mentions_phone.png',
      room: null,
      then: (t) => t.tap(find.text('Mentions')),
    );
  });

  testWidgets('home: direct messages and invites', (tester) async {
    await _render(tester, const Size(1440, 900), 'home_dms.png', server: null, room: '!dm2');
  });

  testWidgets('phone: direct messages and invites', (tester) async {
    await _render(tester, const Size(400, 860), 'home_phone_dms.png', server: null, room: null);
  });

  testWidgets('phone: every account\'s DMs together', (tester) async {
    mergedDms.value = true;
    addTearDown(() => mergedDms.value = false);
    final at = sampleServers.directMessages.first.lastMessage!.timestamp;
    RoomSummary theirs(String id, String name, String body, int minutesAgo, {int mentions = 0}) => RoomSummary(
      roomId: id,
      name: name,
      unread: Unread(notifications: BigInt.from(mentions), highlights: BigInt.from(mentions), hasUnread: mentions > 0),
      notify: NotifyLevel.all,
      lastMessage: LastMessage(
        senderId: '@$name:work.example'.toLowerCase(),
        senderName: name,
        body: body,
        timestamp: at - BigInt.from(minutesAgo * 60000),
        own: false,
      ),
      memberCount: BigInt.two,
      pinned: false,
    );
    final work = ServerList(
      servers: const [],
      orphans: const [],
      directMessages: [
        theirs('!w1', 'Priya', 'The deploy is green, merging now', -4, mentions: 1),
        theirs('!w2', 'Dana', 'Standup moved to 10:30', 90),
      ],
      closedDirectMessages: const [],
      pinnedDms: const [],
      friends: const [],
      invites: const [],
      appChats: const [],
    );
    await _render(
      tester,
      const Size(400, 860),
      'merged_dms_phone.png',
      server: null,
      room: null,
      accounts: AccountChoices(
        current: '',
        accounts: const [
          AccountInfo(id: '', userId: '@sam:example.org', name: 'Sam'),
          AccountInfo(id: 'w', userId: '@sam:work.example', name: 'Work'),
        ],
        onSwitch: (_) {},
        onAdd: () {},
        listOf: (id) => id == 'w' ? work : null,
        onOpenRoom: (_, _) {},
      ),
    );
  });

  testWidgets('phone: someone calling, over the DMs', (tester) async {
    final client = FakeClient()
      ..rings = const [
        IncomingCall(roomId: '!dm2', caller: '@jonas:example.org', vip: false, untilMs: 0, video: false),
      ];
    await _render(tester, const Size(400, 860), 'call_incoming_phone.png', server: null, room: null, client: client);
  });

  testWidgets('desktop: a DM with a call going, and its call button', (tester) async {
    final client = FakeClient()
      ..calls = const [
        RoomCall(roomId: '!dm2', userIds: ['@jonas:example.org']),
      ];
    await _render(tester, const Size(1100, 640), 'call_dm_desktop.png', server: null, room: '!dm2', client: client);
  });

  testWidgets('desktop: an encrypted DM, with shields and messages that can\'t be read', (tester) async {
    final client = FakeClient()..timelines = {'!dm1': encryptedDmTimeline()};
    await _render(tester, const Size(1000, 600), 'encryption_shields.png', server: null, room: '!dm1', client: client);
  });

  testWidgets('phone: someone signed in to the account', (tester) async {
    final client = FakeClient()..newSessions = const [NewSession(deviceId: 'QWERTYUIOP', name: 'Element on Windows')];
    await _render(tester, const Size(400, 860), 'new_sign_in_phone.png', server: null, room: null, client: client);
  });

  testWidgets('invite to a server', (tester) async {
    await _render(tester, const Size(1100, 700), 'invite_server.png', server: null, room: '!cafe');
  });

  testWidgets('new message: people picked for a group DM', _renderNewMessage);

  testWidgets('create a server', _renderCreateServer);

  testWidgets('create a channel', _renderCreateChannel);

  testWidgets('invite people to a server', _renderInvitePeople);

  testWidgets('server settings', _renderServerSettings);

  testWidgets('server profile: a nickname, banner and bio', _renderServerProfile);

  testWidgets('roles and a role being edited', _renderRoles);

  testWidgets('a private channel opened to a role', _renderPrivateChannel);

  testWidgets('discover', (tester) async {
    tester.view.physicalSize = const Size(1100, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(),
        home: MediaScope(
          cache: MediaCache(FixtureMedia()),
          child: DiscoverScreen(client: FakeClient(), joined: const {'!haven'}, onOpen: (_) {}),
        ),
      ),
    );
    await tester.pump();
    await _settleImages(tester);
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/discover.png'));
  });

  testWidgets('composer: attachments waiting to send', _renderComposer);

  testWidgets('server insights', (tester) async {
    tester.view.physicalSize = const Size(720, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final previous = clock;
    clock = () => DateTime(2026, 12, 17, 15);
    addTearDown(() => clock = previous);
    // A month of a small gaming server: busier at weekends and evenings.
    final messages = [for (var d = 0; d < 30; d++) 20 + (d * 7) % 23 + ((d + 3) % 7 < 2 ? 40 : 0)];
    final hours = [for (var h = 0; h < 24; h++) h < 8 ? h ~/ 2 : (h < 17 ? 8 + h : 60 - (h - 21).abs() * 9)];
    final insights = ServerInsights(
      joins: Uint32List.fromList([
        for (var d = 0; d < 30; d++)
          d % 5 == 0
              ? 3
              : d % 3 == 0
              ? 1
              : 0,
      ]),
      leaves: Uint32List.fromList([
        for (var d = 0; d < 30; d++)
          d % 9 == 4
              ? 2
              : d % 11 == 0
              ? 1
              : 0,
      ]),
      messages: Uint32List.fromList(messages),
      byHour: Uint32List.fromList(hours),
      channels: const [
        ChannelActivity(roomId: '!g', name: 'general', messages: 812, talkers: 23),
        ChannelActivity(roomId: '!l', name: 'looking-for-group', messages: 344, talkers: 17),
        ChannelActivity(roomId: '!c', name: 'clips', messages: 120, talkers: 9),
        ChannelActivity(roomId: '!m', name: 'memes', messages: 61, talkers: 11),
      ],
      members: 48,
      talkersWeek: 19,
      talkersMonth: 31,
      partial: false,
    );
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(),
        home: InsightsScreen(serverName: 'Game Night', load: (_) async => insights),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/server_insights.png'));
  });

  testWidgets('dragging a channel into place', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    void ignore(Object? _, [Object? _, Object? _]) {}
    final theme = _theme().copyWith(platform: TargetPlatform.linux);
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: Scaffold(
          backgroundColor: theme.extension<MiscordColors>()!.chat,
          body: Align(
            alignment: Alignment.topLeft,
            child: Container(
              width: 256,
              color: theme.extension<MiscordColors>()!.sidebar,
              child: ChannelList(
                server: sampleServers.servers.first,
                selected: '!miscord',
                onSelect: ignore,
                activitySelected: false,
                onActivity: () {},
                actions: ServerActions(
                  invite: ignore,
                  createChannel: ignore,
                  createCategory: ignore,
                  deleteChannel: ignore,
                  deleteCategory: ignore,
                  leave: ignore,
                  settings: ignore,
                  editChannel: ignore,
                  editCategory: ignore,
                  arrange: (_, _, {into, before}) async {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await _settleImages(tester);
    final gesture = await tester.startGesture(tester.getCenter(find.text('memes')), kind: PointerDeviceKind.mouse);
    await gesture.moveBy(const Offset(0, -20));
    await tester.pump();
    final target = tester.getRect(find.text('general'));
    await gesture.moveTo(Offset(target.left + 40, target.top + 2));
    await tester.pump();
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/drag_channel.png'));
    await gesture.up();
    await tester.pump();
  });

  testWidgets('channel menu: mark read, mute, notification level', _renderChannelMenu);

  testWidgets('settings: notifications when closed', _renderSettings);

  testWidgets('what\'s new after an update', (tester) async {
    tester.view.physicalSize = const Size(720, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final notes = [(version: '0.9.0', notes: (await tester.runAsync(() => releaseNotes('0.9.0')))!)];
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(onPressed: () => showWhatsNew(context, '0.9.0', notes), child: const Text('go')),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/whats_new.png'));
  });

  testWidgets('settings: grouped into pages', (tester) async {
    tester.view.physicalSize = const Size(720, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AppVersion.debugCurrent = const AppVersion(version: '0.9.0', build: '123', platform: 'Linux x64 (6.12.1)');
    addTearDown(() => AppVersion.debugCurrent = null);
    final appearance = Appearance(const AppearanceSettings());
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(),
        home: AppearanceScope(
          appearance: appearance,
          child: SettingsScreen(
            client: FakeClient(),
            voice: Voice(_NoVoice(), ownId: me),
            recovery: Recovery.enabled,
            onEditProfile: () {},
            onManageEmoji: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/settings_home.png'));

    // Searching finds pages and the settings on them.
    await tester.enterText(find.byKey(const ValueKey('settings-search')), 'noise');
    await tester.pump();
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/settings_search.png'));
    await tester.tap(find.byTooltip('Clear'));
    await tester.pump();

    // A page's own section doesn't repeat its title under the app bar.
    await tester.tap(find.text('Privacy'));
    await tester.pumpAndSettle();
    expect(find.text('Privacy'), findsOneWidget);
    expect(find.text('LINK PREVIEWS'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('About'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('About'));
    await tester.pumpAndSettle();
    expect(find.text('Version 0.9.0 (build 123)'), findsOneWidget);
    expect(find.text('Open-source licences'), findsOneWidget);
  });

  testWidgets('settings: secure backup is there while Miscord still checks for one', (tester) async {
    tester.view.physicalSize = const Size(720, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final recovery in [null, Recovery.unknown]) {
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: _theme(),
          home: AppearanceScope(
            appearance: Appearance(const AppearanceSettings()),
            child: SettingsScreen(
              key: ValueKey(recovery),
              client: FakeClient(),
              voice: Voice(_NoVoice(), ownId: me),
              recovery: recovery,
              onEditProfile: () {},
              onManageEmoji: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Account & security'), 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Account & security'));
      await tester.pumpAndSettle();
      expect(find.text('Secure backup'), findsOneWidget, reason: '$recovery');
      expect(find.text('Checking whether your account has a backup…'), findsOneWidget);
      await tester.tap(find.text('Secure backup'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsNothing, reason: 'nothing to open yet');
    }
  });

  testWidgets('settings: startup and the system tray, where there is none', (tester) async {
    tester.view.physicalSize = const Size(720, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme(),
        home: SettingsPage(
          title: 'Startup & tray',
          children: [TraySection(autostart: _LoginEntry(), live: ValueNotifier(false))],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/settings_tray.png'));
  });

  testWidgets('links and previews', _renderLinks);

  testWidgets('composer: member suggestions', (tester) async {
    await _renderSuggestions(tester, 'Thanks @', 'suggest_members.png');
  });

  testWidgets('composer: emoji suggestions', (tester) async {
    await _renderSuggestions(tester, 'Ship it :ro', 'suggest_emoji.png');
  });

  testWidgets('picture editor: an avatar', (tester) async {
    await _renderEditor(tester, const Size(900, 700), PictureFrame.avatar, 'picture_editor_avatar.png');
  });

  testWidgets('picture editor: toning a banner', (tester) async {
    await _renderEditor(
      tester,
      const Size(900, 760),
      PictureFrame.serverBanner,
      'picture_editor_tone.png',
      tools: {EditTool.tone},
      edit: PictureEdit(
        crop: PictureEdit.fitted(const Size(800, 450), 16 / 9),
        tone: const Tone(brightness: -0.2, contrast: 0.3, saturation: 0.4, vignette: 0.6),
      ),
      tab: 'Tone',
    );
  });

  testWidgets('picture editor: before sending, on a phone', (tester) async {
    await _renderEditor(
      tester,
      const Size(400, 800),
      PictureFrame.message,
      'picture_editor_send.png',
      tools: {EditTool.draw, EditTool.hide},
      edit: const PictureEdit(
        strokes: [
          Stroke(
            points: [Offset(0.2, 0.3), Offset(0.4, 0.45), Offset(0.6, 0.35)],
            color: Color(0xFFF23F43),
            width: 0.012,
          ),
        ],
        hidden: [Hidden(Rect.fromLTWH(0.6, 0.55, 0.25, 0.3)), Hidden(Rect.fromLTWH(0.1, 0.6, 0.2, 0.2), black: true)],
      ),
      tab: 'Hide',
    );
  });
}

Future<void> _renderEditor(
  WidgetTester tester,
  Size size,
  PictureFrame frame,
  String golden, {
  Set<EditTool> tools = const {},
  PictureEdit? edit,
  String? tab,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final image = (await tester.runAsync(() async {
    final codec = await ui.instantiateImageCodec(File('test/fixtures/landscape.png').readAsBytesSync());
    return (await codec.getNextFrame()).image;
  }))!;
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: _theme(),
      home: Scaffold(
        body: PictureEditor(image: image, filename: 'Holiday.png', frame: frame, tools: tools, edit: edit),
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (tab != null) {
    await tester.tap(find.text(tab));
    await tester.pumpAndSettle();
  }
  await expectLater(find.byType(MaterialApp), fitsAndMatchesGolden('goldens/$golden'));
}

/// The launcher icon, without touching this machine's.
class _FixedIcon implements AppIconSetter {
  @override
  Future<AppIcon> current() async => AppIcon.standard;

  @override
  Future<void> set(AppIcon icon) async {}

  @override
  String? get caveat => null;
}

/// Calls that never connect, for the voice settings.
class _StepsFlow implements VerificationFlow {
  @override
  String? get flowId => null;

  _StepsFlow(this.steps);

  @override
  final Stream<VerificationStep> steps;

  @override
  Future<void> accept() async {}

  @override
  Future<void> confirm() async {}

  @override
  Future<void> mismatch() async {}

  @override
  Future<void> compareEmoji() async {}

  @override
  Future<void> scanQr(Uint8List code) async {}

  @override
  Future<void> cancel() async {}
}

class _BoundShortcut extends ChangeNotifier implements GlobalShortcut {
  @override
  String? get trigger => 'Ctrl+Space';

  @override
  String? get error => null;

  @override
  bool get configurable => true;

  @override
  Future<void> bind(ValueChanged<bool> onTalk) async {}

  @override
  Future<void> unbind() async {}

  @override
  Future<void> configure() async {}
}

class _NoVoice implements VoiceBackend {
  final goLives = <GoLive>[];

  @override
  void setGoLive(GoLive goLive) => goLives.add(goLive);

  @override
  Stream<List<RoomCall>> watchCalls() => const Stream.empty();

  @override
  Stream<List<VoiceStatus>> watchVoiceStatuses() => const Stream.empty();

  @override
  Stream<OwnSounds> watchOwnSounds() => const Stream.empty();

  @override
  Future<void> addOwnSound(String name, String emoji, Uint8List data, String filename) async {}

  @override
  Future<void> removeOwnSound(String id) async {}

  @override
  Future<void> setEntranceSound(String? entrance) async {}

  @override
  Future<Uint8List> ownSoundWav(String url) async => Uint8List(0);

  @override
  Future<void> setHand(bool raised) async {}

  @override
  Future<void> setSpeaker(String userId, bool speaking) async {}

  @override
  Future<Uint8List> clipStream(String participant) async => Uint8List(0);

  @override
  Future<void> postClip(String roomId, Uint8List clip, String name) async {}

  @override
  Future<bool> react(String emoji, String name) async => true;

  @override
  Future<void> setVoiceStatus(String roomId, String? status) async {}

  @override
  bool playClip(Int16List samples, int rate, {bool entrance = false}) => false;

  @override
  void playSound(Int16List samples, int rate) {}

  @override
  void stopClips() {}

  @override
  Future<List<CameraDevice>> cameras() async => const [CameraDevice(id: '/dev/video0', name: 'Integrated Camera')];

  @override
  Future<void> startCamera(String? id) async {}

  @override
  void stopCamera() {}

  @override
  Stream<VideoSize> showCamera(BigInt view) => const Stream.empty();

  @override
  Future<void> setCamera(bool on) async {}

  @override
  Stream<ScreenEvent> captureScreen({ShareSource? source}) => const Stream.empty();

  @override
  Future<List<ShareSource>> shareSources() async => const [];

  @override
  Future<Uint8List?> shareSourcePicture(ShareSource source) async => null;

  @override
  Future<void> setCameraBackground(CameraBackground background) async {}

  @override
  Future<Uint8List?> backgroundPreview(String name) async => null;

  @override
  void stopCapturingScreen() {}

  @override
  Stream<VideoSize> showScreen(BigInt view) => const Stream.empty();

  @override
  Future<void> setScreen(bool on) async {}

  @override
  Future<List<SoundApp>> soundApps() async => const [];

  @override
  Future<void> setScreenSound(ScreenSound sound) async {}

  @override
  Stream<VideoSize> showVideo(BigInt view, String trackSid) => const Stream.empty();

  @override
  void hideVideo(BigInt view) {}

  @override
  void videoShownAt(BigInt view, int height) {}

  @override
  Stream<List<RoomCall>> watchSpeakers() => const Stream.empty();

  @override
  Future<void> listenTo(List<String> roomIds) async {}

  @override
  Stream<CallState> join(
    String roomId,
    VoiceSettings settings, {
    required bool muted,
    required bool deafened,
    required List<PersonVolume> people,
    bool video = false,
    bool alongside = false,
  }) => const Stream.empty();

  @override
  Future<void> leave() async {}

  @override
  Future<bool> inCallElsewhere(String roomId) async => false;

  @override
  void setMuted(bool muted) {}

  @override
  void setDeafened(bool deafened) {}

  @override
  void setPerson(PersonVolume person) {}

  @override
  Future<void> setSettings(VoiceSettings settings) async {}

  @override
  void setTalking(bool talking) {}

  @override
  Stream<List<IncomingCall>> watchRings() => const Stream.empty();

  @override
  Future<void> decline(String roomId) async {}

  @override
  void setRinging(bool ringing) {}
}

/// A microphone hearing someone talk at a steady level.
class _SteadyMic implements MicListener {
  @override
  Stream<MicLevel> get levels => Stream.value(const MicLevel(dbfs: -28, speaking: true));

  @override
  void update(VoiceSettings settings) {}

  @override
  void stop() {}
}

/// A verification that stays at [step].
class _StillFlow implements VerificationFlow {
  @override
  String? get flowId => null;

  _StillFlow(this.step);

  final VerificationStep step;

  @override
  Stream<VerificationStep> get steps => Stream.value(step);

  @override
  Future<void> accept() async {}

  @override
  Future<void> confirm() async {}

  @override
  Future<void> mismatch() async {}

  @override
  Future<void> compareEmoji() async {}

  @override
  Future<void> scanQr(Uint8List code) async {}

  @override
  Future<void> cancel() async {}
}

const _verificationEmoji = [
  VerificationEmoji(symbol: '🐶', name: 'Dog'),
  VerificationEmoji(symbol: '🔑', name: 'Key'),
  VerificationEmoji(symbol: '🎸', name: 'Guitar'),
  VerificationEmoji(symbol: '🌵', name: 'Cactus'),
  VerificationEmoji(symbol: '🚀', name: 'Rocket'),
  VerificationEmoji(symbol: '🍄', name: 'Mushroom'),
  VerificationEmoji(symbol: '⚓', name: 'Anchor'),
];

class _SampleExport implements AccountExport {
  @override
  String? get displayName => 'Sam';
  @override
  BigInt get exportedAtMs => BigInt.from(DateTime(2026, 12, 10).millisecondsSinceEpoch);
  @override
  bool get hasKeys => true;
  @override
  List<ExportedRoom> get rooms => const [
    ExportedRoom(id: '!haven', name: 'Nerd Haven', kind: ExportedRoomKind.server, dmWith: []),
    ExportedRoom(id: '!art', name: 'Pixel Art Club', kind: ExportedRoomKind.server, dmWith: []),
    ExportedRoom(id: '!lounge', name: 'Open Lounge', kind: ExportedRoomKind.room, dmWith: []),
    ExportedRoom(id: '!back', name: 'Back Room', kind: ExportedRoomKind.room, dmWith: []),
    ExportedRoom(id: '!dm1', name: 'Mira', kind: ExportedRoomKind.direct, dmWith: ['@mira:old.example']),
    ExportedRoom(id: '!dm2', name: 'Kai', kind: ExportedRoomKind.direct, dmWith: ['@kai:matrix.org']),
  ];
  @override
  int get settings => 14;
  @override
  String get userId => '@sam:old.example';
  @override
  List<ExportedHistory> get histories => const [
    ExportedHistory(roomId: '!dm1', name: 'Mira', direct: true, messages: 2318, complete: true),
    ExportedHistory(roomId: '!dm2', name: 'Kai', direct: true, messages: 412, complete: true),
  ];

  @override
  Future<List<ExportedMessage>> history({required String roomId}) async {
    var n = 0;
    ExportedMessage say(String who, DateTime when, String body, {String? note, String? reply, bool edited = false}) =>
        ExportedMessage(
          id: 'm${n++}',
          sender: who == 'Mira' ? '@mira:old.example' : '@sam:old.example',
          senderName: who,
          timestampMs: when.millisecondsSinceEpoch,
          kind: note == null ? ExportedMessageKind.text : ExportedMessageKind.image,
          body: body,
          note: note,
          replyTo: reply,
          edited: edited,
        );
    return [
      say('Mira', DateTime(2026, 11, 3, 9, 15), 'Are we still on for the hike on Saturday?'),
      say('Mira', DateTime(2026, 11, 3, 9, 16), 'The forecast says sun until about three'),
      say('Sam', DateTime(2026, 11, 3, 9, 40), 'Yes! I found a route that loops past the lake', reply: 'm0'),
      say('Sam', DateTime(2026, 11, 3, 9, 41), '', note: 'Picture: trail-map.png'),
      say('Mira', DateTime(2026, 11, 3, 10, 2), 'Perfect. I\'ll bring the good sandwiches', edited: true),
      say('Sam', DateTime(2026, 11, 4, 18, 30), 'Meet at the bridge at 8?'),
      say('Mira', DateTime(2026, 11, 4, 18, 34), 'See you there'),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _MovingClient extends FakeClient {
  @override
  List<HandoverStep> handoverSteps() => const [
    HandoverStep(roomId: '!haven', name: 'Nerd Haven', kind: ExportedRoomKind.server),
    HandoverStep(roomId: '!general', name: 'general', kind: ExportedRoomKind.room, server: 'Nerd Haven'),
    HandoverStep(roomId: '!games', name: 'games', kind: ExportedRoomKind.room, server: 'Nerd Haven'),
    HandoverStep(roomId: '!lounge', name: 'Open Lounge', kind: ExportedRoomKind.room),
    HandoverStep(roomId: '!dm1', name: 'Mira', kind: ExportedRoomKind.direct),
    HandoverStep(roomId: '!dm2', name: 'Kai', kind: ExportedRoomKind.direct),
  ];

  @override
  Future<HandedOn> handOnRoom({required String roomId, required String to, required bool give}) async =>
      switch (roomId) {
        '!haven' => const HandedOn(reach: HandoverReach.invited(), level: 100, roles: 2),
        '!general' || '!games' => const HandedOn(reach: HandoverReach.invited(), level: 100, roles: 0),
        '!lounge' => const HandedOn(reach: HandoverReach.noPower(), roles: 0),
        _ => const HandedOn(reach: HandoverReach.invited(), level: 100, roles: 0),
      };
}

class _ImportingClient extends FakeClient {
  @override
  Future<int> importAccountProfile({required AccountExport from}) async => 3;
  @override
  Future<int> importAccountSettings({required AccountExport from}) async => 11;
  @override
  Future<ImportedKeys> importAccountKeys({required AccountExport from, required String passphrase}) async =>
      ImportedKeys(new_: BigInt.from(1204), total: BigInt.from(1204));
  @override
  Future<RoomComeback> importAccountRoom({required AccountExport from, required String roomId}) async =>
      switch (roomId) {
        '!haven' || '!art' || '!lounge' => const RoomComeback.joined(),
        '!dm2' => const RoomComeback.joined(),
        _ => const RoomComeback.needsInvite(),
      };
}

/// Opening a voice channel shows it; its Join button joins.
Future<void> _joinVoice(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  // The samples have us in the call already, as if on another device.
  final join = find.widgetWithText(FilledButton, 'Join voice');
  await tester.tap(join.evaluate().isNotEmpty ? join : find.widgetWithText(FilledButton, 'Move here'));
  await tester.pump();
}

/// The header's Threads: its own button, or under More on a narrow phone.
Future<void> _openThreads(WidgetTester t) async {
  final button = find.byTooltip('Threads');
  if (button.evaluate().isNotEmpty) return t.tap(button);
  await t.tap(find.byTooltip('More'));
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
  // Pressed, not just touched, and the menu given its time to close.
  final item = find.ancestor(of: find.text('Threads'), matching: find.byType(PopupMenuItem<VoidCallback>)).first;
  final press = await t.startGesture(t.getCenter(item));
  await t.pump(const Duration(milliseconds: 50));
  await press.up();
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

class _InCall extends _NoVoice {
  @override
  Stream<CallState> join(
    String roomId,
    VoiceSettings settings, {
    required bool muted,
    required bool deafened,
    required List<PersonVolume> people,
    bool video = false,
    bool alongside = false,
  }) => Stream.value(
    CallState(
      roomId: roomId,
      phase: CallPhase.connected,
      encrypted: true,
      audio: true,
      muted: false,
      deafened: false,
      speaking: false,
      speakingOnly: false,
      participants: const [
        CallParticipant(
          userId: '@ann:example.org',
          participant: '@ann:example.org:LAPTOP',
          speaking: true,
          muted: false,
        ),
      ],
      videos: const [],
      camera: false,
      screen: false,
      hands: const [],
      reactions: const [],
      handRaised: false,
    ),
  );
}

class _FakeInk implements InkBackend {
  final heard = StreamController<InkHeard>.broadcast(sync: true);
  final sent = <(CallInk, String?)>[];

  @override
  Future<void> send(CallInk ink, {String? to}) async => sent.add((ink, to));

  @override
  Future<void> sendPicture(String id, Uint8List bytes, {String? to}) async {}

  @override
  Stream<InkHeard> watch() => heard.stream;

  @override
  String? identity() => '$me:PHONE';
}

/// A made-up QR code, 21 modules a side, for the bridge's sign-in.
final _qrModules = [
  for (var y = 0; y < 21; y++)
    for (var x = 0; x < 21; x++)
      (x < 7 && y < 7) || (x > 13 && y < 7) || (x < 7 && y > 13)
          ? (x % 6 == 0 || y % 6 == 0 || (x % 6 > 1 && x % 6 < 5 && y % 6 > 1 && y % 6 < 5))
          : (x * 7 + y * 3) % 5 < 2,
];
