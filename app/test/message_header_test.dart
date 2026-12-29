import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/appearance.dart';
import 'package:miscord/src/message_header.dart';
import 'package:miscord/src/profiles.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/screens/message_header_screen.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/message_tile.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _them = '@them:x';

EventEntry _message({SenderTime? localTime, String? senderName = 'Them'}) => EventEntry(
  id: const ItemId.event(r'$m'),
  sender: _them,
  senderName: senderName,
  timestampMs: BigInt.from(DateTime(2026, 12, 11, 21, 40, 5).millisecondsSinceEpoch),
  isOwn: false,
  viewOnce: false,
  editable: false,
  canReply: true,
  highlighted: false,
  content: const EntryContent.text(body: 'hi', emote: false, notice: false, edited: false, emojiOnly: false),
  reactions: const [],
  sendState: const SendState.sent(),
  readBy: const [],
  playing: const [],
  status: const UserStatus(emoji: '🌙', text: 'Up late'),
  localTime: localTime,
);

final _actions = MessageActions(
  onReact: (_, _) {},
  onReply: (_) {},
  onEdit: (_) {},
  onDelete: (_) {},
  onNeedReply: (_) {},
  roomName: (_) => null,
  memberOf: (_) => const Member(
    userId: _them,
    name: 'Them',
    role: MemberRole(name: 'Moderator', rank: 50),
  ),
);

Widget _tile(AppearanceSettings look, {ProfileStore? profiles}) {
  Widget tile = Material(
    child: MessageTile(event: _message(), grouped: false, actions: _actions),
  );
  if (profiles != null) tile = ProfileScope(store: profiles, child: tile);
  return MaterialApp(
    theme: buildTheme(Brightness.dark),
    home: ChatLookOverride(look: look, child: tile),
  );
}

void main() {
  group('a layout', () {
    test('comes back as it was saved', () {
      final layout = HeaderLayout.cozy
          .moved(HeaderLayout.cozy.pieces.indexOf(HeaderPiece.time), 0)
          .withShown(HeaderPiece.role, false)
          .withShown(HeaderPiece.pronouns, true)
          .withStamp(StampStyle.relative);
      expect(layout.pieces.first, HeaderPiece.time);
      expect(HeaderLayout.decode(layout.encode(), HeaderLayout.cozy), layout);
    });

    test('takes pieces added since where they belong, and drops ones it no longer knows', () {
      final saved = '{"pieces":["time","-role","name","holograms"],"time":"date"}';
      final layout = HeaderLayout.decode(saved, HeaderLayout.cozy);
      final at = layout.pieces.indexOf;
      expect(at(HeaderPiece.time), lessThan(at(HeaderPiece.role)));
      expect(at(HeaderPiece.role), lessThan(at(HeaderPiece.name)));
      expect(at(HeaderPiece.serverTag), at(HeaderPiece.name) + 1, reason: 'beside the name, as it was');
      expect(layout.pieces.toSet(), HeaderPiece.values.toSet());
      expect(layout.shows(HeaderPiece.role), isFalse);
      expect(layout.shows(HeaderPiece.pronouns), isFalse, reason: 'off by default');
      expect(layout.shows(HeaderPiece.tags), isTrue);
      expect(layout.stamp, StampStyle.date);
      expect(HeaderLayout.decode('nonsense', HeaderLayout.compact), HeaderLayout.compact);
    });

    test('always shows the name', () {
      expect(HeaderLayout.cozy.withShown(HeaderPiece.name, false).shows(HeaderPiece.name), isTrue);
      expect(HeaderLayout.decode('{"pieces":["-name"]}', HeaderLayout.cozy).shows(HeaderPiece.name), isTrue);
    });

    test('moves a piece to where it lands', () {
      final layout = HeaderLayout.cozy.moved(0, 2);
      expect(layout.pieces.take(3), [HeaderPiece.serverTag, HeaderPiece.pronouns, HeaderPiece.name]);
    });
  });

  testWidgets('without a name of their own on the message, the room\'s name for them', (tester) async {
    // A bridge's users: the timeline may not have their profiles.
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Material(
          child: MessageTile(event: _message(senderName: null), grouped: false, actions: _actions),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Them'), findsWidgets);
    expect(find.text('them'), findsNothing, reason: 'not their ID');
  });

  testWidgets('times are written as asked', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    final now = DateTime(2026, 12, 11, 22);
    final evening = DateTime(2026, 12, 11, 21, 40, 5);
    String stamp(DateTime time, StampStyle style, [ClockLook clock = const ClockLook(style: ClockStyle.h12)]) =>
        formatStampAs(context, time, style, clock, now: now);
    expect(stamp(evening, StampStyle.time), '9:40 PM');
    expect(stamp(evening, StampStyle.time, const ClockLook(style: ClockStyle.h24)), '21:40');
    expect(stamp(evening, StampStyle.time, const ClockLook(style: ClockStyle.h24, seconds: true)), '21:40:05');
    expect(stamp(evening, StampStyle.time, const ClockLook(style: ClockStyle.h12, seconds: true)), '9:40:05 PM');
    expect(stamp(evening, StampStyle.relative), '19 minutes ago');
    expect(stamp(now.subtract(const Duration(seconds: 20)), StampStyle.relative), 'Just now');
    expect(stamp(DateTime(2026, 12, 10, 9), StampStyle.relative), 'Yesterday at 9:00 AM');
    expect(stamp(evening, StampStyle.day), '9:40 PM');
    expect(stamp(evening, StampStyle.date), '12/11/2026, 9:40 PM');
  });

  testWidgets('the header shows the pieces chosen, in their order', (tester) async {
    final layout = HeaderLayout.cozy
        .moved(HeaderLayout.cozy.pieces.indexOf(HeaderPiece.time), 0) // the time first
        .withShown(HeaderPiece.role, false)
        .withShown(HeaderPiece.pronouns, true)
        .withStamp(StampStyle.time);
    final profiles = ProfileStore.fixed(const [
      UserCard(links: [], playing: [], userId: _them, pronouns: 'he/him', themeColors: []),
    ]);
    addTearDown(profiles.dispose);
    await tester.pumpWidget(
      _tile(
        AppearanceSettings(
          cozyHeader: layout,
          clock: const ClockLook(style: ClockStyle.h24),
        ),
        profiles: profiles,
      ),
    );
    expect(find.text('Moderator'), findsNothing);
    expect(find.text('he/him'), findsOneWidget);
    expect(find.text('🌙 Up late'), findsOneWidget);
    expect(tester.getTopLeft(find.text('21:40')).dx, lessThan(tester.getTopLeft(find.text('Them')).dx));

    await tester.pumpWidget(
      _tile(AppearanceSettings(cozyHeader: HeaderLayout.cozy.withShown(HeaderPiece.status, false))),
    );
    expect(find.text('Moderator'), findsOneWidget);
    expect(find.text('🌙 Up late'), findsNothing, reason: 'their status, turned off');
  });

  testWidgets('their time shows where they were somewhere else, and not where they were here', (tester) async {
    final sent = DateTime(2026, 12, 11, 21, 40, 5);
    final ours = sent.timeZoneOffset.inMinutes;
    final layout = HeaderLayout.cozy.withShown(HeaderPiece.localTime, true);
    Widget tile(SenderTime time) => MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: ChatLookOverride(
        look: AppearanceSettings(
          cozyHeader: layout,
          clock: const ClockLook(style: ClockStyle.h24),
        ),
        child: Material(
          child: MessageTile(
            event: _message(localTime: time),
            grouped: false,
            actions: _actions,
          ),
        ),
      ),
    );

    // Nine hours ahead of us: 06:40 the next morning, there.
    await tester.pumpWidget(tile(SenderTime(offsetMinutes: ours + 540, zone: 'Far_Away/City')));
    expect(find.text('Sat 06:40 their time'), findsOneWidget);
    final tip = tester.widget<Tooltip>(
      find.ancestor(of: find.text('Sat 06:40 their time'), matching: find.byType(Tooltip)).first,
    );
    expect(tip.message, contains('Far Away/City'));

    await tester.pumpWidget(tile(SenderTime(offsetMinutes: ours - 30)));
    expect(find.text('21:10 their time'), findsOneWidget, reason: 'the same day there');

    await tester.pumpWidget(tile(SenderTime(offsetMinutes: ours, zone: 'Here/Too')));
    expect(find.textContaining('their time'), findsNothing, reason: 'nothing to add');
  });

  test('a layout saved before their time was a piece takes it, off, beside the time', () {
    final layout = HeaderLayout.decode(
      '{"pieces":["name","server_tag","-pronouns","role","tags","time","status"],"time":"day"}',
      HeaderLayout.cozy,
    );
    expect(layout.pieces.indexOf(HeaderPiece.localTime), layout.pieces.indexOf(HeaderPiece.time) + 1);
    expect(layout.shows(HeaderPiece.localTime), isFalse);
    expect(SenderClock.offsetLabel(345), 'UTC+5:45');
    // The label came later still: shown, after the role.
    expect(layout.pieces.indexOf(HeaderPiece.memberLabel), layout.pieces.indexOf(HeaderPiece.role) + 1);
    expect(layout.shows(HeaderPiece.memberLabel), isTrue);
    expect(
      HeaderLayout.decode('{"pieces":["time","name"]}', HeaderLayout.compact).shows(HeaderPiece.memberLabel),
      isFalse,
    );
    expect(SenderClock.offsetLabel(-360), 'UTC−6');
  });

  testWidgets('compact keeps the time in a column of its own only when it comes first', (tester) async {
    await tester.pumpWidget(_tile(const AppearanceSettings(density: MessageDensity.compact)));
    final time = find.byType(MessageStamp);
    expect(tester.getTopLeft(time).dx, lessThan(tester.getTopLeft(find.text('Them')).dx));
    expect(find.text('Moderator'), findsNothing, reason: 'off in compact to begin with');

    await tester.pumpWidget(
      _tile(AppearanceSettings(density: MessageDensity.compact, compactHeader: HeaderLayout.compact.moved(0, 2))),
    );
    expect(tester.getTopLeft(time).dx, greaterThan(tester.getTopLeft(find.text('Them')).dx));
  });

  testWidgets('flair turned off isn\'t shown', (tester) async {
    final profiles = ProfileStore.fixed(const [
      UserCard(
        links: [],
        playing: [],
        userId: _them,
        themeColors: [],
        nameColor: NameColor(onDark: '#ff0000'),
        serverTag: WornTag(
          serverId: '!s:x',
          tag: ServerTag(text: 'GG', colors: []),
        ),
      ),
    ]);
    addTearDown(profiles.dispose);
    final plain = MessageActions(
      onReact: (_, _) {},
      onReply: (_) {},
      onEdit: (_) {},
      onDelete: (_) {},
      onNeedReply: (_) {},
      roomName: (_) => null,
    );
    Widget app(Set<Flair> hidden) => MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: ChatLookOverride(
        look: AppearanceSettings(hiddenFlair: hidden),
        child: ProfileScope(
          store: profiles,
          child: Material(
            child: MessageTile(event: _message(), grouped: false, actions: plain),
          ),
        ),
      ),
    );
    Color? nameColor() => tester.widget<Text>(find.text('Them')).style?.color;

    await tester.pumpWidget(app(const {}));
    expect(find.text('GG'), findsOneWidget);
    final picked = nameColor();

    await tester.pumpWidget(app(const {Flair.serverTags, Flair.nameColors}));
    expect(find.text('GG'), findsNothing);
    expect(nameColor(), isNot(picked));
  });

  testWidgets('the page saves what\'s switched and moved, and puts it back', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final appearance = Appearance();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: AppearanceScope(
          appearance: appearance,
          child: MessageHeaderScreen(appearance: appearance),
        ),
      ),
    );
    Finder row(String label) => find.ancestor(of: find.text(label), matching: find.byType(Row)).first;

    await tester.tap(find.descendant(of: row('Pronouns'), matching: find.byType(Switch)));
    await tester.pump();
    expect(appearance.value.cozyHeader.shows(HeaderPiece.pronouns), isTrue);

    await tester.tap(find.descendant(of: row('Time'), matching: find.byTooltip('Move')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Move to the start'));
    await tester.pumpAndSettle();
    expect(appearance.value.cozyHeader.pieces.first, HeaderPiece.time);

    await tester.tap(find.text('How long ago'));
    await tester.tap(find.text('24-hour'));
    await tester.pump();
    expect(appearance.value.cozyHeader.stamp, StampStyle.relative);
    expect(appearance.value.clock.style, ClockStyle.h24);

    await tester.tap(find.text('Compact'));
    await tester.pump();
    await tester.tap(find.descendant(of: row('Role'), matching: find.byType(Switch)));
    await tester.pump();
    expect(appearance.value.compactHeader.shows(HeaderPiece.role), isTrue);
    expect(appearance.value.cozyHeader.shows(HeaderPiece.role), isTrue, reason: 'each has its own');

    await tester.tap(find.text('Reset'));
    await tester.pump();
    expect(appearance.value.compactHeader, HeaderLayout.compact);
    expect(appearance.value.cozyHeader.pieces.first, HeaderPiece.time, reason: 'only the one shown is reset');

    final prefs = await SharedPreferences.getInstance();
    expect(
      HeaderLayout.decode(prefs.getString('appearance.header_cozy'), HeaderLayout.cozy),
      appearance.value.cozyHeader,
    );
  });

  test('the header follows the account to other devices', () async {
    SharedPreferences.setMockInitialValues({});
    final layout = HeaderLayout.cozy.withShown(HeaderPiece.tags, false);
    final mine = Appearance(
      AppearanceSettings(
        cozyHeader: layout,
        clock: const ClockLook(style: ClockStyle.h24, seconds: true),
        hiddenFlair: const {Flair.nameplates},
      ),
    );
    final other = Appearance();
    await other.applySynced(mine.synced);
    expect(other.value.cozyHeader, layout);
    expect(other.value.clock.style, ClockStyle.h24);
    expect(other.value.clock.seconds, isTrue);
    expect(other.value.hiddenFlair, {Flair.nameplates});
  });
}
