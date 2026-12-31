import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/media.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/rust/api/upgrades.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/screens/profile_editor.dart' show ProfileEditor, UnsavedBar;
import 'package:miscord/src/screens/roles_screen.dart';
import 'package:miscord/src/screens/room_settings.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/channel_list.dart';
import 'package:miscord/src/widgets/profile_card.dart' show ProfileCard;
import 'package:miscord/src/widgets/ownership.dart';
import 'package:miscord/src/widgets/server_setup.dart';

import 'screenshots/fake_client.dart';

Future<void> _open(WidgetTester tester, FakeClient client, {String? server = '!haven'}) async {
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
      home: HomeScreen(
        client: client,
        media: FixtureMedia(),
        onSessionChanged: () {},
        onLogout: () {},
        initialServer: server,
      ),
    ),
  );
  await _settle(tester);
}

// Not pumpAndSettle: the typing dots in an open channel never stop.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// The text field in the dialog in front, not the composer behind it.
final _field = find.descendant(of: find.byType(Dialog), matching: find.byType(TextField));

Future<void> _serverMenu(WidgetTester tester) async {
  await tester.tap(find.text('Nerd Haven').first);
  await _settle(tester);
}

void main() {
  settingsTests();

  testWidgets('the rail\'s "+" creates a server and opens its first text channel', (tester) async {
    final client = FakeClient();
    await _open(tester, client, server: null);
    await tester.tap(find.byTooltip('Add a server'));
    await _settle(tester);
    await tester.tap(find.text('Create my own'));
    await _settle(tester);
    expect(find.text('Customize your server'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Sam\'s server'), findsOneWidget);
    await tester.enterText(_field, 'Book Club');
    await tester.tap(find.text('Anyone with the link'));
    await tester.pump();
    await tester.tap(find.text('Create'));
    await _settle(tester);
    expect(client.serverCalls, ['create Book Club link']);
    expect(find.text('Customize your server'), findsNothing);
    // Nerd Haven stands in for the new server: its first text channel opens.
    expect(find.text('Message #welcome'), findsOneWidget);
  });

  testWidgets('a server can start from a template', (tester) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = FakeClient();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: AddServerDialog(client: client, ownerName: 'Sam'),
        ),
      ),
    );
    expect(find.text('START FROM A TEMPLATE'), findsOneWidget);
    await tester.ensureVisible(find.text('Study group'));
    await tester.pump();
    await tester.tap(find.text('Study group'));
    await tester.pump();
    expect(find.textContaining('Study group: #homework-help'), findsOneWidget);
    await tester.tap(find.text('Create'));
    await tester.pump();
    expect(client.serverCalls, ['create Sam\'s server invite from study']);
  });

  testWidgets('an icon goes along with the new server', (tester) async {
    final client = FakeClient();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: AddServerDialog(client: client, ownerName: 'Sam', pickImage: () async => (_png, 'icon.png')),
        ),
      ),
    );
    await tester.tap(find.text('Create my own'));
    await tester.pump();
    await tester.tap(find.byKey(const Key('server-icon')));
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);
    await tester.tap(find.text('Create'));
    await tester.pump();
    expect(client.serverCalls, ['create Sam\'s server invite icon.png']);
  });

  testWidgets('joining by a link from the same dialog', (tester) async {
    final client = FakeClient();
    await _open(tester, client, server: null);
    await tester.tap(find.byTooltip('Add a server'));
    await _settle(tester);
    await tester.tap(find.text('Join a server'));
    await _settle(tester);
    await tester.enterText(_field, ' https://matrix.to/#/#haven:example.org ');
    await tester.tap(find.text('Join server'));
    await _settle(tester);
    expect(client.serverCalls, ['join https://matrix.to/#/#haven:example.org']);
  });

  testWidgets('creating text channels from the menu and category "+"', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    await _serverMenu(tester);
    await tester.tap(find.text('Create channel'));
    await _settle(tester);
    expect(find.text('in Community'), findsNothing);
    // Names stay as typed, capitals and spaces too.
    await tester.enterText(_field, 'Book Talk');
    await tester.pump();
    expect(find.widgetWithText(TextField, 'Book Talk'), findsOneWidget);
    await tester.tap(find.text('Create channel').last);
    await _settle(tester);
    expect(client.serverCalls, ['channel !haven - Book Talk text']);

    await tester.tap(find.byTooltip('Create channel').first);
    await _settle(tester);
    expect(find.text('in Community'), findsOneWidget);
    await tester.tap(find.text('Voice'));
    await tester.pump();
    await tester.enterText(_field, 'Study Room');
    await tester.pump();
    await tester.tap(find.text('Create channel').last);
    await _settle(tester);
    expect(client.serverCalls.last, 'channel !haven !community Study Room voice');
  });

  testWidgets('a temporary channel, for as long as picked', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    await _serverMenu(tester);
    await tester.tap(find.text('Create channel'));
    await _settle(tester);
    await tester.enterText(_field, 'game night');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const ValueKey('channel-lasts')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('channel-lasts')));
    await _settle(tester);
    await tester.tap(find.text('4 hours').last);
    await _settle(tester);
    await tester.tap(find.text('Create channel').last);
    await _settle(tester);
    expect(client.serverCalls, ['channel !haven - game night text temporary']);
  });

  testWidgets('creating a category', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    await _serverMenu(tester);
    await tester.tap(find.text('Create category'));
    await _settle(tester);
    await tester.enterText(_field, 'Events');
    await tester.pump();
    await tester.tap(find.text('Create category').last);
    await _settle(tester);
    expect(client.serverCalls, ['category !haven Events']);
  });

  testWidgets('a channel can be left: at once when it stays listed, asking first when it\'s private', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    await tester.tap(find.text('showcase'), buttons: kSecondaryButton);
    await _settle(tester);
    await tester.tap(find.text('Leave channel'));
    await _settle(tester);
    expect(client.dmCalls, ['leave !showcase']);
    expect(find.textContaining('Left #showcase'), findsOneWidget);

    await tester.tap(find.text('miscord-dev'), buttons: kSecondaryButton);
    await _settle(tester);
    await tester.tap(find.text('Leave channel'));
    await _settle(tester);
    expect(find.textContaining('you\'ll need to be added again'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Leave channel'));
    await _settle(tester);
    expect(client.dmCalls, ['leave !showcase', 'leave !miscord']);
  });

  testWidgets('deleting a channel or category asks first', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    await tester.tap(find.text('showcase'), buttons: kSecondaryButton);
    await _settle(tester);
    await tester.tap(find.text('Delete channel'));
    await _settle(tester);
    expect(find.textContaining('delete #showcase'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await _settle(tester);
    expect(client.serverCalls, isEmpty);

    await tester.tap(find.text('showcase'), buttons: kSecondaryButton);
    await _settle(tester);
    await tester.tap(find.text('Delete channel'));
    await _settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete channel'));
    await _settle(tester);
    expect(client.serverCalls, ['delete channel !community !showcase']);

    await tester.tap(find.text('Projects'), buttons: kSecondaryButton);
    await _settle(tester);
    await tester.tap(find.text('Delete category'));
    await _settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Delete category'));
    await _settle(tester);
    expect(client.serverCalls.last, 'delete category !haven !projects');
  });

  testWidgets('leaving a server closes it', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    await _serverMenu(tester);
    await tester.tap(find.text('Leave server'));
    await _settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Leave server'));
    await _settle(tester);
    expect(client.serverCalls, ['leave !haven']);
    expect(find.byType(ChannelList), findsNothing);
  });

  testWidgets('servers we can\'t manage have no management entries', (tester) async {
    final client = FakeClient();
    await _open(tester, client, server: '!rust');
    await tester.tap(find.text('Rustaceans').first);
    await _settle(tester);
    expect(find.text('Leave server'), findsOneWidget);
    expect(find.text('Invite people'), findsNothing);
    expect(find.text('Create channel'), findsNothing);
  });

  testWidgets('inviting people one by one, with the link for open servers', (tester) async {
    final client = FakeClient()..inviteLink = 'https://matrix.to/#/!haven:example.org?via=example.org';
    await _open(tester, client);
    await _serverMenu(tester);
    await tester.tap(find.text('Invite people'));
    await _settle(tester);
    expect(find.text('Invite friends to Nerd Haven'), findsOneWidget);
    expect(find.text('https://matrix.to/#/!haven:example.org?via=example.org'), findsOneWidget);
    await tester.enterText(_field, 'lena');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Invite'));
    await tester.pump();
    expect(find.text('Invited'), findsOneWidget);
    expect(client.serverCalls, ['invite !haven @lena:example.org']);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.tap(find.text('Copy'));
    await tester.pump();
    expect(find.text('Copied'), findsOneWidget);
    expect(copied, client.inviteLink);
  });

  testWidgets('anyone in an open server can copy its link, from its menu or its icon', (tester) async {
    final client = FakeClient()..inviteLink = 'https://matrix.to/#/!rust:example.org';
    await _open(tester, client, server: '!rust');
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.tap(find.text('Rustaceans').first);
    await _settle(tester);
    await tester.tap(find.text('Copy server link'));
    await _settle(tester);
    expect(copied, [client.inviteLink]);
    expect(find.text('Link to Rustaceans copied'), findsOneWidget);

    // Right-clicking its icon on the rail.
    await tester.tap(find.byTooltip('Rustaceans'), buttons: kSecondaryButton);
    await _settle(tester);
    expect(find.text('Invite people'), findsNothing);
    await tester.tap(find.text('Copy server link'));
    await _settle(tester);
    expect(copied, [client.inviteLink, client.inviteLink]);
  });

  testWidgets('our own card and the profile editor show our pictures', (tester) async {
    await _open(tester, FakeClient());
    bool loadsPictures(Finder page) {
      final image = find.descendant(of: page, matching: find.byType(MxcImage)).evaluate();
      return image.isNotEmpty && image.every((e) => MediaScope.maybeOf(e) != null);
    }

    await tester.tap(find.text('Sam').last);
    await _settle(tester);
    expect(loadsPictures(find.byType(ProfileCard)), isTrue);
    await tester.tap(find.text('Edit profile').last);
    await _settle(tester);
    expect(loadsPictures(find.byType(ProfileEditor)), isTrue);
  });

  testWidgets('an invite-only server has no link to copy', (tester) async {
    await _open(tester, FakeClient());
    await tester.tap(find.byTooltip('Pixel Studio'), buttons: kSecondaryButton);
    await _settle(tester);
    expect(find.text('Copy server link'), findsNothing);
  });

  testWidgets('an invite-only server says so instead of offering a link', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    await _serverMenu(tester);
    await tester.tap(find.text('Invite people'));
    await _settle(tester);
    expect(find.text('Only people you invite can join Nerd Haven.'), findsOneWidget);
  });

  testWidgets('private channels and categories from the create dialogs', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    await _serverMenu(tester);
    await tester.tap(find.text('Create channel'));
    await _settle(tester);
    await tester.enterText(_field, 'secret');
    await tester.tap(find.text('Private channel'));
    await tester.pump();
    await tester.tap(find.text('Create channel').last);
    await _settle(tester);
    await _serverMenu(tester);
    await tester.tap(find.text('Create category'));
    await _settle(tester);
    await tester.enterText(_field, 'Staff');
    await tester.tap(find.text('Private category'));
    await tester.pump();
    await tester.tap(find.text('Create category').last);
    await _settle(tester);
    expect(client.serverCalls, ['channel !haven - secret text private', 'category !haven Staff private']);
  });

  testWidgets('a private channel has a lock, and people are added to it', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    final locked = find.byWidgetPredicate((w) => w is ChannelIcon && w.private);
    expect(locked, findsOneWidget);
    expect(find.ancestor(of: locked, matching: find.byType(ChannelRow)), findsOneWidget);
    await tester.tap(find.text('miscord-dev').first, buttons: kSecondaryButton);
    await _settle(tester);
    await tester.tap(find.text('Add members'));
    await _settle(tester);
    expect(find.text('Add members to #miscord-dev'), findsOneWidget);
    expect(find.text('Only people you add can see #miscord-dev.'), findsOneWidget);
    await tester.enterText(_field, 'lena');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Add'));
    await tester.pump();
    expect(find.text('Added'), findsOneWidget);
    expect(client.serverCalls, ['add !miscord @lena:example.org']);
  });

  testWidgets('people are invited to a channel, with a link that lands in it', (tester) async {
    final client = FakeClient()..inviteLink = 'https://matrix.to/#/!haven:example.org?via=example.org';
    await _open(tester, client);
    await tester.tap(find.text('ask-for-help'), buttons: kSecondaryButton);
    await _settle(tester);
    await tester.tap(find.text('Invite people'));
    await _settle(tester);
    expect(find.text('Invite friends to #ask-for-help'), findsOneWidget);
    expect(find.text('OR SEND A LINK TO #ASK-FOR-HELP'), findsOneWidget);
    expect(
      find.text('https://matrix.to/#/!haven:example.org?via=example.org&com.miscord.channel=%21help'),
      findsOneWidget,
    );
    await tester.enterText(_field, 'lena');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Invite'));
    await tester.pump();
    expect(find.text('Invited'), findsOneWidget);
    expect(client.serverCalls, ['invite !haven !help @lena:example.org']);
  });

  testWidgets('without the power to invite, a channel offers no invites', (tester) async {
    await _open(tester, _NoInvitesClient());
    await tester.tap(find.text('ask-for-help'), buttons: kSecondaryButton);
    await _settle(tester);
    expect(find.text('Invite people'), findsNothing);
  });

  testWidgets('public channels have no lock and no Add members', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    await tester.tap(find.text('ask-for-help'), buttons: kSecondaryButton);
    await _settle(tester);
    expect(find.text('Add members'), findsNothing);
  });
}

/// Nerd Haven for a member who may not invite anyone.
class _NoInvitesClient extends FakeClient {
  @override
  Stream<ServerList> watchServers() {
    final haven = sampleServers.servers.first;
    return Stream.value(
      ServerList(
        servers: [
          Server(
            spaceId: haven.spaceId,
            name: haven.name,
            avatarUrl: haven.avatarUrl,
            channels: haven.channels,
            categories: haven.categories,
            unread: haven.unread,
            muted: haven.muted,
            canManage: false,
            canInvite: false,
            shareable: haven.shareable,
            joinRequests: 0,
            bannerUrl: haven.bannerUrl,
            accentColor: haven.accentColor,
          ),
          ...sampleServers.servers.skip(1),
        ],
        orphans: sampleServers.orphans,
        directMessages: sampleServers.directMessages,
        closedDirectMessages: sampleServers.closedDirectMessages,
        pinnedDms: sampleServers.pinnedDms,
        friends: const [],
        invites: sampleServers.invites,
        appChats: const [],
      ),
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

Future<void> _settingsPage(
  WidgetTester tester,
  FakeClient client,
  SettingsKind kind, {
  VoidCallback? onDelete,
  String? serverId,
  VoidCallback? onAddMembers,
  ChannelPlaces? places,
  List<(String, String)> welcomeChoices = const [],
}) async {
  tester.view.physicalSize = const Size(900, 2100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: MediaScope(
        cache: MediaCache(FixtureMedia()),
        child: RoomSettingsScreen(
          client: client,
          roomId: '!haven',
          kind: kind,
          serverId: serverId,
          onDelete: onDelete,
          onAddMembers: onAddMembers,
          places: places,
          welcomeChoices: welcomeChoices,
          pickImage: () async => (_png, 'new.png'),
        ),
      ),
    ),
  );
  await tester.pump();
}

void settingsTests() {
  testWidgets('a room on an older version can be upgraded, once confirmed', (tester) async {
    final client = FakeClient()
      ..roomUpgradeInfo = const RoomUpgrade(version: '10', recommended: '12', canUpgrade: true, successorJoined: false);
    await _settingsPage(tester, client, SettingsKind.textChannel);
    await tester.pumpAndSettle();
    expect(find.text('Upgrade to room version 12'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('upgrade-room')));
    await tester.tap(find.byKey(const ValueKey('upgrade-room')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Upgrade'));
    await tester.pumpAndSettle();
    expect(client.upgradeCalls, ['upgrade !haven 12']);
  });

  testWidgets('no upgrade is offered without the power, or a newer version', (tester) async {
    final client = FakeClient()
      ..roomUpgradeInfo = const RoomUpgrade(
        version: '10',
        recommended: '12',
        canUpgrade: false,
        successorJoined: false,
      );
    await _settingsPage(tester, client, SettingsKind.textChannel);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('upgrade-room')), findsNothing);
  });

  testWidgets('a channel moves to the category picked in its settings', (tester) async {
    final moves = <String?>[];
    await _settingsPage(
      tester,
      FakeClient(),
      SettingsKind.textChannel,
      places: ChannelPlaces(
        current: '!general',
        categories: const [('!general', 'General'), ('!games', 'Games')],
        top: true,
        move: (into) async => moves.add(into),
      ),
    );
    expect(find.text('General'), findsOneWidget);
    await tester.tap(find.text('General'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Games').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(moves, ['!games']);
    // Where it is now, with nothing left to save.
    expect(find.text('Games'), findsOneWidget);
    expect(tester.getTopLeft(find.byType(UnsavedBar)).dy, greaterThan(1500));

    await tester.tap(find.text('Games'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No category').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(moves, ['!games', null]);
  });

  testWidgets('a channel without categories to move to has no picker', (tester) async {
    await _settingsPage(tester, FakeClient(), SettingsKind.textChannel);
    expect(find.text('Category'), findsNothing);
  });

  testWidgets('server settings save only what changed', (tester) async {
    final client = FakeClient();
    await _settingsPage(tester, client, SettingsKind.server);
    expect(tester.getTopLeft(find.byType(UnsavedBar)).dy, greaterThan(1500));
    // Before the unsaved-changes bar comes up over the bottom of the page.
    await tester.ensureVisible(find.text('Change icon'));
    await tester.tap(find.text('Change icon'));
    await tester.pump();
    await tester.ensureVisible(find.widgetWithText(TextField, 'Nerd Haven'));
    await tester.enterText(find.widgetWithText(TextField, 'Nerd Haven'), 'Nerd Heaven');
    await tester.pump();
    await tester.ensureVisible(find.text('Anyone with the link'));
    await tester.tap(find.text('Anyone with the link'));
    await tester.pump();
    expect(find.textContaining('Ones that already are stay that way'), findsOneWidget);
    // The bar slides up first.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Save changes'));
    await tester.pump();
    expect(client.dmCalls, ['rename !haven Nerd Heaven']);
    expect(client.serverCalls, ['icon !haven new.png', 'access !haven link']);
    await tester.pump(const Duration(milliseconds: 300));
    // Saved: no more unsaved changes, and what was saved stays shown.
    final page = find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.text('Change icon'), -200, scrollable: page);
    expect(find.widgetWithText(TextField, 'Nerd Heaven'), findsOneWidget);
    expect(tester.getTopLeft(find.byType(UnsavedBar)).dy, greaterThan(1500));
  });

  testWidgets('back with changes unsaved asks before throwing them away', (tester) async {
    final client = FakeClient();
    await _settingsPage(tester, client, SettingsKind.server);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard your changes?'), findsNothing, reason: 'nothing changed yet');
    await tester.ensureVisible(find.widgetWithText(TextField, 'Nerd Haven'));
    await tester.enterText(find.widgetWithText(TextField, 'Nerd Haven'), 'Nerd Heaven');
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard your changes?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('unsaved-keep')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Nerd Heaven'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('unsaved-discard')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Nerd Haven'), findsOneWidget);
    expect(client.dmCalls, isEmpty);
  });

  testWidgets('a server\'s welcome channel and default notifications', (tester) async {
    final client = FakeClient();
    await _settingsPage(
      tester,
      client,
      SettingsKind.server,
      welcomeChoices: const [('!general', 'general'), ('!rules', 'rules')],
    );
    await tester.scrollUntilVisible(find.text('The first channel'), 200, scrollable: _page);
    await tester.ensureVisible(find.text('The first channel'));
    await tester.pump();
    await tester.tap(find.text('The first channel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('#rules').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Each member\'s own default'), 200, scrollable: _page);
    await tester.ensureVisible(find.text('Each member\'s own default'));
    await tester.pump();
    await tester.tap(find.text('Each member\'s own default'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Only @mentions').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pump();
    expect(client.serverCalls, ['welcome !haven !rules', 'default notify !haven mentions']);
  });

  testWidgets('an owner hands the server on, stepping down', (tester) async {
    final client = FakeClient();
    await _settingsPage(tester, client, SettingsKind.server);
    await tester.scrollUntilVisible(find.text('Transfer ownership'), 200, scrollable: _page);
    await tester.ensureVisible(find.text('Transfer ownership'));
    await tester.pump();
    await tester.tap(find.text('Transfer ownership'));
    await tester.pumpAndSettle();
    // Everyone but us, to search.
    expect(find.text('Sam'), findsNothing);
    await tester.enterText(find.widgetWithText(TextField, 'Search members'), 'jon');
    await tester.pump();
    expect(find.text('Mira'), findsNothing);
    await tester.tap(find.text('Jonas'));
    await tester.pump();
    expect(find.text('Step down'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Transfer ownership'));
    await tester.pumpAndSettle();
    expect(client.serverCalls, ['hand over !haven @jonas:example.org stepping down']);
    // Stepped down, the page closes.
    expect(find.byType(RoomSettingsScreen), findsNothing);
  });

  testWidgets('a creator can\'t step down, and only owners see ownership', (tester) async {
    final client = FakeClient()..roomSettingsValue = _withOwner(FakeClient().roomSettingsValue, creator: true);
    await _settingsPage(tester, client, SettingsKind.server, onDelete: () {});
    await tester.scrollUntilVisible(find.text('Transfer ownership'), 200, scrollable: _page);
    await tester.ensureVisible(find.text('Transfer ownership'));
    await tester.pump();
    await tester.tap(find.text('Transfer ownership'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kai'));
    await tester.pump();
    expect(find.text('Step down'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Transfer ownership'));
    await tester.pumpAndSettle();
    expect(client.serverCalls, ['hand over !haven @kai:example.org']);
    expect(find.byType(RoomSettingsScreen), findsOneWidget);

    final member = FakeClient()..roomSettingsValue = _withOwner(FakeClient().roomSettingsValue, owner: false);
    await tester.pumpWidget(const SizedBox());
    await _settingsPage(tester, member, SettingsKind.server, onDelete: () {});
    await tester.drag(_page, const Offset(0, -5000));
    await tester.pump();
    expect(find.text('Each member\'s own default'), findsOneWidget);
    expect(find.text('Transfer ownership'), findsNothing);
    expect(find.text('Delete server'), findsNothing);
  });

  testWidgets('deleting a server needs its name typed', (tester) async {
    tester.view.physicalSize = const Size(900, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    bool? answer;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => answer = await confirmServerDeletion(context, name: 'Nerd Haven'),
            child: const Text('Delete'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    final delete = find.widgetWithText(FilledButton, 'Delete server');
    expect(tester.widget<FilledButton>(delete).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'Nerd Haven');
    await tester.pump();
    await tester.tap(delete);
    await tester.pumpAndSettle();
    expect(answer, isTrue);
  });

  testWidgets('a server\'s banner and accent colour', (tester) async {
    final client = FakeClient();
    await _settingsPage(tester, client, SettingsKind.server);
    await tester.ensureVisible(find.text('Upload banner'));
    await tester.tap(find.text('Upload banner'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.ensureVisible(find.byTooltip('#eb459e'));
    await tester.tap(find.byTooltip('#eb459e'));
    await tester.pump();
    await tester.tap(find.text('Save changes'));
    await tester.pump();
    expect(client.serverCalls, ['banner !haven new.png', 'accent !haven #eb459e']);
  });

  testWidgets('a server\'s tag is changed and removed', (tester) async {
    final client = FakeClient();
    await _settingsPage(tester, client, SettingsKind.server);
    final page = find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(find.byTooltip('Rocket'), 200, scrollable: page);
    final letters = find.widgetWithText(TextField, 'NERD');
    // Only letters and digits.
    await tester.enterText(letters, 'H!Q 2');
    await tester.pump();
    expect(find.widgetWithText(TextField, 'HQ2'), findsOneWidget);
    await tester.tap(find.byTooltip('Rocket'));
    await tester.tap(find.byTooltip('App accent'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Save changes'));
    await tester.pump();
    expect(client.serverCalls, ['tag !haven HQ2 rocket ']);

    await tester.enterText(find.widgetWithText(TextField, 'HQ2'), '');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Save changes'));
    await tester.pump();
    expect(client.serverCalls.last, 'tag !haven none');
  });

  testWidgets('a server can let people ask to join', (tester) async {
    final client = FakeClient();
    await _settingsPage(tester, client, SettingsKind.server);
    await tester.ensureVisible(find.text('Anyone can ask to join'));
    await tester.tap(find.text('Anyone can ask to join'));
    await tester.pump();
    // Its channels stay encrypted, so there's nothing to warn about.
    expect(find.textContaining('Ones that already are stay that way'), findsNothing);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Save changes'));
    await tester.pump();
    expect(client.serverCalls, ['access !haven knock']);
  });

  testWidgets('a server gets an address on our homeserver', (tester) async {
    final client = FakeClient();
    await _settingsPage(tester, client, SettingsKind.server);
    expect(find.text(':example.org'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'name'), '#Haven');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Save changes'));
    await tester.pump();
    expect(client.serverCalls, ['address !haven haven']);
  });

  testWidgets('reset puts things back', (tester) async {
    final client = FakeClient();
    await _settingsPage(tester, client, SettingsKind.server);
    await tester.enterText(find.widgetWithText(TextField, 'Programming, games and whatever else'), '');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(find.widgetWithText(TextField, 'Programming, games and whatever else'), findsOneWidget);
    expect(client.serverCalls, isEmpty);
  });

  testWidgets('a channel page has a name and topic, and can delete', (tester) async {
    var deleted = false;
    final client = FakeClient()
      ..roomSettingsValue = const RoomSettings(
        name: 'general',
        open: false,
        knock: false,
        encrypted: true,
        listed: false,
        canRename: true,
        canChangeTopic: false,
        canChangeAvatar: true,
        canChangeAccess: true,
        private: false,
        canInvite: true,
        roles: [],
        canChangeLook: true,
        linkPreviews: true,
        canChangeLinkPreviews: true,
        canChangeBackground: true,
        canChangeAddress: true,
        slowMode: 0,
        canChangeSlowMode: true,
        voiceKbps: 0,
        streamKbps: 0,
        owner: false,
        creator: false,
      );
    await _settingsPage(tester, client, SettingsKind.textChannel, onDelete: () => deleted = true);
    expect(find.text('Who can join'.toUpperCase()), findsNothing);
    expect(find.text('Change icon'), findsNothing);
    expect(find.text('You don\'t have permission to change this.'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'general'), 'General Chat');
    await tester.pump();
    expect(find.widgetWithText(TextField, 'General Chat'), findsOneWidget);
    // The bar slides up first.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Save changes'));
    await tester.pump();
    expect(client.dmCalls, ['rename !haven General Chat']);
    await tester.tap(find.text('Delete channel'));
    await tester.pump();
    expect(deleted, isTrue);
  });

  testWidgets('a channel gets slow mode, and becomes an announcement channel', (tester) async {
    final client = FakeClient()
      ..overridesNow = const ChannelOverrides(
        overrides: [
          ChannelOverride(roleId: '!role-mod', allow: [Permission.sendMessages], deny: []),
        ],
        canEdit: true,
      );
    await _settingsPage(tester, client, SettingsKind.textChannel, serverId: '!haven');
    await tester.scrollUntilVisible(find.text('Off'), 200, scrollable: _page);
    await tester.ensureVisible(find.text('Off'));
    await tester.pump();
    await tester.tap(find.text('Off'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('30 seconds').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Announcement channel'), 200, scrollable: _page);
    await tester.ensureVisible(find.text('Announcement channel'));
    await tester.pump();
    await tester.tap(find.text('Announcement channel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(client.serverCalls, ['slow mode !haven 30s']);
    final saved = {for (final o in client.savedOverrides.single) o.roleId: 'allow ${o.allow} deny ${o.deny}'};
    expect(saved, {
      '!role-mod': 'allow [Permission.sendMessages] deny []',
      'everyone': 'allow [] deny [Permission.sendMessages]',
    }, reason: 'the role allowed to post keeps it');
  });

  testWidgets("a voice channel's call quality, and a server's limit on it", (tester) async {
    final client = FakeClient();
    await _settingsPage(tester, client, SettingsKind.voiceChannel, serverId: '!haven');
    expect(find.text('Slow mode'), findsNothing, reason: 'a text channel thing');
    await tester.scrollUntilVisible(find.text('Standard (about 32 kbps)'), 200, scrollable: _page);
    await tester.ensureVisible(find.text('Standard (about 32 kbps)'));
    await tester.pump();
    await tester.tap(find.text('Standard (about 32 kbps)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('128 kbps').last);
    await tester.pumpAndSettle();
    // A shared screen goes at what its sharer picks, up to this.
    await tester.tap(find.text('No limit'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10 Mbps').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(client.serverCalls, contains('quality !haven 128kbps 10000kbps'));

    // A server offers ceilings, none by default.
    await tester.pumpWidget(const SizedBox());
    await _settingsPage(tester, FakeClient(), SettingsKind.server);
    await tester.scrollUntilVisible(find.text('CALL QUALITY'), 200, scrollable: _page);
    await tester.scrollUntilVisible(find.textContaining("server's bandwidth"), 200, scrollable: _page);
    expect(find.text('No limit'), findsNWidgets(2));
    expect(find.text('128 kbps'), findsNothing);
  });

  testWidgets('a channel is made private from its settings, and a private one adds members', (tester) async {
    RoomSettings channel({required bool private, List<String> roles = const []}) => RoomSettings(
      name: 'plans',
      open: false,
      knock: false,
      encrypted: true,
      listed: false,
      canRename: true,
      canChangeTopic: true,
      canChangeAvatar: true,
      canChangeAccess: true,
      private: private,
      canInvite: true,
      roles: roles,
      canChangeLook: true,
      linkPreviews: true,
      canChangeLinkPreviews: true,
      canChangeBackground: true,
      canChangeAddress: true,
      slowMode: 0,
      canChangeSlowMode: true,
      voiceKbps: 0,
      streamKbps: 0,
      owner: false,
      creator: false,
    );
    final client = FakeClient()..roomSettingsValue = channel(private: false);
    await _settingsPage(tester, client, SettingsKind.textChannel, serverId: '!haven');
    expect(find.text('Add members'), findsNothing);
    expect(find.text('Roles that can see it'), findsNothing);
    await tester.tap(find.text('Private channel'));
    await tester.pump();
    expect(find.textContaining('People already in it keep it'), findsOneWidget);
    // Roles can be let in, too.
    expect(find.text('Roles that can see it'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'Moderator'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Save changes'));
    await tester.pump();
    expect(client.serverCalls, ['private !haven true !role-mod']);

    // A private channel's roles change by themselves.
    client
      ..serverCalls.clear()
      ..roomSettingsValue = channel(private: true, roles: ['!role-mod']);
    await tester.pumpWidget(const SizedBox());
    await _settingsPage(tester, client, SettingsKind.textChannel, serverId: '!haven');
    await tester.tap(find.widgetWithText(FilterChip, 'Event Host'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Save changes'));
    await tester.pump();
    expect(client.serverCalls, ['private !haven true !role-mod,!role-host']);

    var adding = false;
    client.roomSettingsValue = channel(private: true);
    await tester.pumpWidget(const SizedBox());
    await _settingsPage(tester, client, SettingsKind.category, serverId: '!haven', onAddMembers: () => adding = true);
    expect(find.text('Private category'), findsOneWidget);
    await tester.tap(find.text('Add members'));
    expect(adding, isTrue);
  });

  testWidgets('the server menu opens its settings', (tester) async {
    final client = FakeClient();
    await _open(tester, client);
    await _serverMenu(tester);
    await tester.tap(find.text('Server settings'));
    await _settle(tester);
    expect(find.byType(RoomSettingsScreen), findsOneWidget);
    expect(find.text('Overview'), findsOneWidget);
    // Roles are a page of their own.
    // Held on to, since Overview scrolls out of the list on the way.
    final page = find.byWidget(
      tester.widget(find.ancestor(of: find.text('Overview'), matching: find.byType(Scrollable)).first),
    );
    await tester.scrollUntilVisible(find.text('Roles'), 200, scrollable: page);
    await tester.dragFrom(const Offset(700, 450), const Offset(0, -300));
    await tester.pump();
    await tester.tap(find.text('Roles'));
    await _settle(tester);
    expect(find.byType(RolesScreen), findsOneWidget);
    expect(find.text('Event Host'), findsOneWidget);
  });
}

RoomSettings _withOwner(RoomSettings s, {bool owner = true, bool creator = false}) => RoomSettings(
  name: s.name,
  topic: s.topic,
  avatarUrl: s.avatarUrl,
  open: s.open,
  knock: s.knock,
  encrypted: s.encrypted,
  listed: s.listed,
  canRename: s.canRename,
  canChangeTopic: s.canChangeTopic,
  canChangeAvatar: s.canChangeAvatar,
  canChangeAccess: s.canChangeAccess,
  private: s.private,
  canInvite: s.canInvite,
  roles: s.roles,
  tag: s.tag,
  canChangeLook: s.canChangeLook,
  linkPreviews: s.linkPreviews,
  canChangeLinkPreviews: s.canChangeLinkPreviews,
  canChangeBackground: s.canChangeBackground,
  canChangeAddress: s.canChangeAddress,
  slowMode: s.slowMode,
  canChangeSlowMode: s.canChangeSlowMode,
  voiceKbps: s.voiceKbps,
  streamKbps: s.streamKbps,
  owner: owner,
  creator: creator,
);

/// The settings page's own list, for scrolling to what it hasn't built yet.
final _page = find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first;
