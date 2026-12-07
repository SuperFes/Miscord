import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/incoming.dart';
import 'package:miscord/src/last_place.dart';
import 'package:miscord/src/links.dart';
import 'package:miscord/src/screens/home_screen.dart';
import 'package:miscord/src/session_store.dart';
import 'package:miscord/src/share_accounts.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/message_list.dart';
import 'package:miscord/src/timeline/room_view.dart';
import 'package:miscord/src/widgets/account_switcher.dart';
import 'package:miscord/src/widgets/share_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'screenshots/fake_client.dart';

class _Places implements PlaceStore {
  _Places(this.recent);

  List<String> recent;

  @override
  Future<Place?> load() async => null;

  @override
  Future<void> save(Place place) async {}

  @override
  Future<Map<String, ReadingPosition>> loadPositions() async => {};

  @override
  Future<void> savePositions(Map<String, ReadingPosition> positions) async {}

  @override
  Future<List<String>> loadRecent() async => recent;

  @override
  Future<void> saveRecent(List<String> recent) async => this.recent = recent;
}

Future<void> _open(WidgetTester tester, {List<String> recent = const [], AccountChoices? accounts}) async {
  tester.view.physicalSize = const Size(400, 800);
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
        places: _Places(recent),
        accounts: accounts,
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

String? _openRoom(WidgetTester tester) {
  final view = find.byType(RoomView);
  return view.evaluate().isEmpty ? null : tester.widget<RoomView>(view).roomId;
}

/// What's in the message box.
String _draft(WidgetTester tester) => tester.widget<TextField>(find.byType(TextField).last).controller!.text;

void main() {
  setUp(() {
    readingPositions.clear();
    stagedShares.value = const {};
    ShareAccounts.off.value = const {};
    SharedPreferences.setMockInitialValues({});
  });

  /// Two accounts signed in, the first open; what's handed to the second.
  final shared = <(String, IncomingShare)>[];
  AccountChoices twoAccounts() => AccountChoices(
    current: 'one',
    accounts: const [
      AccountInfo(id: 'one', userId: '@me:example.org', name: 'Me'),
      AccountInfo(id: 'two', userId: '@work:example.com', name: 'Work'),
    ],
    onSwitch: (_) {},
    onAdd: () {},
    listOf: (id) => id == 'two' ? sampleServers : null,
    onShare: (account, share) => shared.add((account, share)),
  );

  test('a Direct Share target of another account\'s carries the account in its ID', () {
    const target = ShareTarget(
      roomId: '!dm1:example.com',
      account: 'two',
      accountLabel: '@work:example.com',
      name: 'Mira',
      color: Colors.red,
    );
    expect(target.toMap()['id'], 'two !dm1:example.com');
    expect(target.toMap()['room'], '!dm1:example.com');
    expect(target.toMap()['long'], 'Mira · @work:example.com');
    final back = IncomingShare.fromMap({'text': 'hi', 'room': 'two !dm1:example.com'});
    expect((back.account, back.roomId), ('two', '!dm1:example.com'));
    final plain = IncomingShare.fromMap({'text': 'hi', 'room': '!dm1:example.com'});
    expect((plain.account, plain.roomId), (null, '!dm1:example.com'), reason: 'shortcuts from before');
  });

  testWidgets('with two accounts, a share can go to either; the other one\'s opens it there', (tester) async {
    shared.clear();
    await _open(tester, accounts: twoAccounts());
    IncomingHub.instance.deliver(const IncomingShare(text: 'for work'));
    await _settle(tester);
    expect(find.byKey(const ValueKey('share-as-one')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('share-as-two')));
    await _settle(tester);
    await tester.tap(find.text('showcase'));
    await _settle(tester);
    expect(find.byType(SharePicker), findsNothing);
    expect(_openRoom(tester), isNull, reason: 'not in the open account');
    expect(shared.single.$1, 'two');
    expect(
      (shared.single.$2.roomId, shared.single.$2.account, shared.single.$2.text),
      ('!showcase', 'two', 'for work'),
    );
  });

  testWidgets('an account turned off in Settings isn\'t offered; with one left, no choice shows', (tester) async {
    shared.clear();
    await ShareAccounts.set('two', false);
    await _open(tester, accounts: twoAccounts());
    IncomingHub.instance.deliver(const IncomingShare(text: 'just here'));
    await _settle(tester);
    expect(find.byType(SharePicker), findsOneWidget);
    expect(find.byKey(const ValueKey('share-as-two')), findsNothing);
    expect(find.byKey(const ValueKey('share-as-one')), findsNothing);
    await tester.tap(find.byTooltip('Cancel'));
    await _settle(tester);
  });

  testWidgets('a Direct Share target of another account\'s goes to that account', (tester) async {
    shared.clear();
    await _open(tester, accounts: twoAccounts());
    IncomingHub.instance.deliver(const IncomingShare(text: 'straight there', roomId: '!dm1', account: 'two'));
    await _settle(tester);
    expect(find.byType(SharePicker), findsNothing);
    expect(shared.single.$1, 'two');
    expect(shared.single.$2.roomId, '!dm1');
  });

  test('a share from the platform: its text, else the subject when nothing else came', () {
    final link = IncomingShare.fromMap({'text': 'https://example.org/a', 'subject': 'A page', 'files': []});
    expect(link.text, 'https://example.org/a');
    final titled = IncomingShare.fromMap({'subject': 'Just a title'});
    expect(titled.text, 'Just a title');
    final photo = IncomingShare.fromMap({
      'subject': 'IMG_1.jpg',
      'room': '!dm1',
      'files': [
        {'path': '/cache/shared/1/IMG_1.jpg', 'name': 'IMG_1.jpg'},
        {'name': 'no path'},
      ],
    });
    expect(photo.text, isNull);
    expect([for (final f in photo.files) f.name], ['IMG_1.jpg']);
    expect(photo.roomId, '!dm1');
    expect(const IncomingShare(text: '  ').isEmpty, isTrue);
  });

  test('share targets are conversations, recent ones first; no servers or voice channels', () {
    final targets = shareTargets(sampleServers);
    expect(targets.where((t) => t.name == 'Rustaceans'), isEmpty);
    expect(targets.where((t) => t.name == 'Lounge'), isEmpty);
    final rows = browseTargets(targets, ['!welcome', '!rustaceans', '!dm1']);
    expect([for (final t in rows.take(2)) t.name], ['welcome', 'Mira']);
    expect(recentShown(targets, ['!welcome', '!rustaceans', '!dm1']), 2);
    expect(rows.where((t) => t.name == 'Mira'), hasLength(1));
  });

  testWidgets('sharing text asks where, then waits in that conversation\'s message box', (tester) async {
    await _open(tester, recent: ['!dm1']);
    IncomingHub.instance.deliver(const IncomingShare(text: 'look at this https://example.org'));
    await _settle(tester);
    expect(find.byType(SharePicker), findsOneWidget);
    expect(find.text('look at this https://example.org'), findsOneWidget);
    expect(find.text('RECENT'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'show');
    await tester.pump();
    await tester.tap(find.text('showcase'));
    await _settle(tester);
    expect(find.byType(SharePicker), findsNothing);
    expect(_openRoom(tester), '!showcase');
    expect(_draft(tester), 'look at this https://example.org');
    expect(stagedShares.value, isEmpty);
  });

  testWidgets('a Direct Share target goes straight to its conversation', (tester) async {
    await _open(tester);
    IncomingHub.instance.deliver(const IncomingShare(text: 'for you', roomId: '!dm1'));
    await _settle(tester);
    expect(find.byType(SharePicker), findsNothing);
    expect(_openRoom(tester), '!dm1');
    expect(_draft(tester), 'for you');
  });

  testWidgets('cancelling a share leaves nothing behind', (tester) async {
    await _open(tester);
    IncomingHub.instance.deliver(const IncomingShare(text: 'never mind'));
    await _settle(tester);
    await tester.tap(find.byTooltip('Cancel'));
    await _settle(tester);
    expect(find.byType(SharePicker), findsNothing);
    expect(_openRoom(tester), isNull);
    expect(stagedShares.value, isEmpty);
  });

  testWidgets('a link opened from another app shows the room, even before the list came', (tester) async {
    // Waits in the hub until someone signed in listens.
    IncomingHub.instance.deliver(IncomingLink(MatrixLink.parse('matrix:roomid/showcase')!));
    await _open(tester);
    await _settle(tester);
    expect(_openRoom(tester), '!showcase');
  });
}
