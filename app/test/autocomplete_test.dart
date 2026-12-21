import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/bot_commands.dart';
import 'package:miscord/src/timeline/recent_photos.dart';
import 'package:miscord/src/clock.dart';
import 'package:miscord/src/emoji.dart';
import 'package:miscord/src/rust/api/timeline.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/autocomplete.dart';
import 'package:miscord/src/timeline/composer.dart';
import 'package:miscord/src/timeline/timeline_controller.dart';
import 'package:miscord/src/widgets/emoji_picker.dart';

final _unread = Unread(notifications: BigInt.zero, highlights: BigInt.zero, hasUnread: false);

Member _member(String id, String name) => Member(userId: id, name: name);

Channel _channel(String id, String name) => Channel(
  roomId: id,
  name: name,
  kind: ChannelKind.text,
  joined: true,
  suggested: false,
  via: const ['example.org'],
  unread: _unread,
  notify: NotifyLevel.all,
  private: false,
  announcement: false,
  nsfw: false,
  stage: false,
);

final _members = [
  _member('@mira:example.org', 'Mira'),
  _member('@jonas:example.org', 'Jonas'),
  _member('@sam:example.org', 'Sam Smith'),
  _member('@amira:example.org', 'Amira'),
];

final _channels = [_channel('!dev:example.org', 'miscord-dev'), _channel('!gen:example.org', 'general')];

/// Records what the composer sends.
class _Recorder implements RoomTimeline {
  final drafts = <Draft>[];
  List<String> get sent => [for (final d in drafts) d.text];

  @override
  Stream<List<TimelineDiff>> watch() => const Stream.empty();

  @override
  Stream<List<String>> watchTyping() => const Stream.empty();

  @override
  Future<void> setTyping({required bool typing}) async {}

  @override
  Future<bool> previewsAllowed() async => false;

  @override
  Future<bool> bundledPreviewsAllowed() async => false;

  @override
  Future<void> send({required Draft draft, String? replyTo}) async => drafts.add(draft);

  final edited = <Draft>[];

  @override
  Future<void> edit({required ItemId item, required Draft draft}) async => edited.add(draft);

  @override
  void dispose() {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('triggers', () {
    Trigger? at(String text) => findTrigger(text, text.length);

    test('open after a space or at the start', () {
      expect(at('@mi'), const Trigger(TriggerKind.user, 0, 'mi'));
      expect(at('hi #gen'), const Trigger(TriggerKind.channel, 3, 'gen'));
      expect(at('nice :fi'), const Trigger(TriggerKind.emoji, 5, 'fi'));
      expect(at('@'), const Trigger(TriggerKind.user, 0, ''));
    });

    test('stay closed inside words, times and smileys', () {
      expect(at('mail@example'), isNull);
      expect(at('at 10:30'), isNull);
      expect(at('hi :)'), isNull);
      expect(at('hi :f'), isNull, reason: 'emoji need two letters');
      expect(at('@mira done'), isNull, reason: 'a space ends the word');
    });

    test('follow the cursor', () {
      expect(findTrigger('@mi and more', 3), const Trigger(TriggerKind.user, 0, 'mi'));
      expect(at('/sh'), const Trigger(TriggerKind.command, 0, 'sh'));
      expect(at('/me waves'), isNull);
      expect(at('a /me'), isNull);
    });
  });

  test('members rank by name start, then word start, then anywhere', () {
    final names = [
      for (final s in suggestionsFor(const Trigger(TriggerKind.user, 0, 'mi'), members: _members))
        (s as UserSuggestion).member.name,
    ];
    expect(names, ['Mira', 'Sam Smith', 'Amira'], reason: 'a name start first; Smith and Amira contain it');
    final bySurname = suggestionsFor(const Trigger(TriggerKind.user, 0, 'smi'), members: _members);
    expect((bySurname.single as UserSuggestion).member.name, 'Sam Smith');
    expect(suggestionsFor(const Trigger(TriggerKind.user, 0, ''), members: _members), hasLength(4));
  });

  test('@room comes first, for those who may notify the room', () {
    List<Suggestion> users(String q, {bool may = true}) =>
        suggestionsFor(Trigger(TriggerKind.user, 0, q), members: _members, canMentionRoom: may);
    expect(users('').first, isA<RoomMentionSuggestion>());
    expect(users('every').single, isA<RoomMentionSuggestion>(), reason: 'Discord\'s @everyone finds it');
    expect(users('ro').first, isA<RoomMentionSuggestion>());
    expect(users('mi').whereType<RoomMentionSuggestion>(), isEmpty);
    expect(users('', may: false).whereType<RoomMentionSuggestion>(), isEmpty);
  });

  test('roles we may mention come before people, coloured, with how many they notify', () {
    const mods = ServerRole(
      id: '!mods',
      name: 'Moderators',
      color: '#3ba55d',
      permissions: [],
      members: ['@kai:example.org', '@mira:example.org'],
      everyone: false,
      mentionable: true,
      pickable: false,
    );
    final found = suggestionsFor(const Trigger(TriggerKind.user, 0, 'mo'), members: _members, roles: const [mods]);
    expect((found.first as RoleSuggestion).role.id, '!mods');
    final picked = PickedMention.role(mods);
    expect((picked.text, picked.href), ('@Moderators', 'miscord-role:!mods'));
    expect(
      suggestionsFor(const Trigger(TriggerKind.user, 0, 'mi'), members: _members, roles: const [mods]).first,
      isA<UserSuggestion>(),
    );
  });

  test('channels match by name', () {
    final found = suggestionsFor(const Trigger(TriggerKind.channel, 0, 'dev'), channels: _channels);
    expect((found.single as ChannelSuggestion).channel.name, 'miscord-dev');
  });

  test('emoji search puts exact shortcodes first', () {
    expect(searchEmoji('joy').first.emoji, '😂');
    expect(searchEmoji('thumbsup').first.name, 'thumbs up');
    expect(searchEmoji('fire').first.emoji, '🔥');
    expect(searchEmoji('heart').first.name, 'red heart');
    expect(searchEmoji('tada').first.emoji, '🎉');
    expect(emojiForShortcode('FIRE')?.emoji, '🔥');
    expect(searchEmoji('zzzzqq'), isEmpty);
  });

  test('picked mentions say where they go', () {
    expect(PickedMention.user(_members[0]).href, 'https://matrix.to/#/@mira:example.org');
    final channel = PickedMention.channel(_channels[0]);
    expect(channel.text, '#miscord-dev');
    expect(channel.href, 'https://matrix.to/#/!dev:example.org?via=example.org');
  });

  group("bots' commands", () {
    BotCommandInfo command(String bot, String name, {String description = ''}) =>
        BotCommandInfo(bot: bot, name: name, usage: '/$name {sides}', description: description, arguments: const []);

    test("follow Miscord's own, each said to be whose", () {
      final bots = botSuggestions([
        command('@dice:x.org', 'dice', description: 'Rolls dice'),
        command('@quiz:x.org', 'spoil'),
      ], nameOf: (id) => id == '@dice:x.org' ? 'Dicebot' : 'Quiz');
      final found = suggestionsFor(const Trigger(TriggerKind.command, 0, 'spo'), botCommands: bots);
      expect([for (final s in found.cast<CommandSuggestion>()) s.name], ['spoiler', 'spoil']);
      final dice = suggestionsFor(const Trigger(TriggerKind.command, 0, 'di'), botCommands: bots).single;
      expect((dice as CommandSuggestion).description, 'Rolls dice · Dicebot');
      expect(dice.usage, '/dice {sides}');
    });

    test('two bots with one name are each /name@bot', () {
      final bots = botSuggestions([command('@a:x.org', 'roll'), command('@b:x.org', 'roll')]);
      expect([for (final b in bots) b.name], ['roll@a', 'roll@b']);
      expect(bots.first.usage, '/roll@a {sides}');
    });
  });

  group('composer', () {
    late _Recorder timeline;
    late TimelineController controller;

    const mods = ServerRole(
      id: '!mods',
      name: 'Moderators',
      color: '#3ba55d',
      permissions: [],
      members: ['@kai:example.org', '@mira:example.org'],
      everyone: false,
      mentionable: true,
      pickable: false,
    );

    Future<void> pump(WidgetTester tester, {bool canPost = true, int slowMode = 0}) async {
      timeline = _Recorder();
      controller = TimelineController(timeline)..roles = const [mods];
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          // Desktop, where Enter sends.
          theme: ThemeData(platform: TargetPlatform.linux, extensions: const [MiscordColors.dark]),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: Composer(
                controller: controller,
                roomName: 'dev',
                onError: (e) => fail(e),
                members: _members,
                channels: _channels,
                roles: const [mods],
                canPost: canPost,
                slowMode: slowMode,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(TextField));
    }

    testWidgets('picks a member with the keyboard and sends a mention', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), 'hey @mi');
      await tester.pump();
      expect(find.text('MEMBERS'), findsOneWidget);
      expect(find.text('Amira'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(find.text('MEMBERS'), findsNothing);
      final field = tester.widget<TextField>(find.byType(TextField)).controller!;
      expect(field.text, 'hey @Mira ');

      await tester.enterText(find.byType(TextField), '${field.text}look');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(timeline.sent, ['hey @Mira look']);
      expect(timeline.drafts.single.mentions, {'@Mira': 'https://matrix.to/#/@mira:example.org'});
    });

    Future<void> phone(WidgetTester tester, {PhotoLibrary? photos}) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      timeline = _Recorder();
      controller = TimelineController(timeline);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.android),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: Composer(
                controller: controller,
                roomName: 'general',
                members: _members,
                photoLibrary: photos,
                onError: (e) => fail(e),
              ),
            ),
          ),
        ),
      );
    }

    double boxHeight(WidgetTester tester) => tester.getSize(find.byType(TextField)).height;

    testWidgets('on a phone, the buttons stay round the box, and the emoji sits level with the text', (tester) async {
      await phone(tester);
      expect(find.byTooltip('Upload a file'), findsOneWidget);
      expect(find.byTooltip('Emoji'), findsOneWidget);
      expect(find.byIcon(Icons.send_rounded), findsOneWidget);
      expect(boxHeight(tester), 44);
      expect(tester.getCenter(find.byTooltip('Emoji')).dy, tester.getCenter(find.byType(TextField)).dy);
      expect(tester.getCenter(find.byIcon(Icons.send_rounded)).dy, tester.getCenter(find.byType(TextField)).dy);

      await tester.enterText(find.byType(TextField), 'a message');
      await tester.pump();
      expect(find.byTooltip('Upload a file'), findsOneWidget, reason: 'nothing folds away any more');
      expect(boxHeight(tester), 44);
    });

    testWidgets('on a phone, the text takes the box\'s width, its last line clear of the emoji', (tester) async {
      await phone(tester);
      // The test font's letters are as wide as they're high, 15, and
      // spaced 0.5 apart. The box is 400 - 2×10 - 2×(46 + 8) - 2 = 270 wide,
      // its text 240, and the emoji takes the last 46 of that.
      await tester.enterText(find.byType(TextField), 'a' * 12);
      await tester.pump();
      expect(boxHeight(tester), 44, reason: '186 wide: clear of the emoji');

      await tester.enterText(find.byType(TextField), 'a' * 13);
      await tester.pump();
      expect(boxHeight(tester), 66, reason: 'under the emoji, which moves down a line');

      await tester.enterText(find.byType(TextField), 'a' * 17);
      await tester.pump();
      expect(boxHeight(tester), 64, reason: 'two lines, the second short and beside the emoji');
      expect(tester.takeException(), isNull);
    });

    testWidgets('on a phone, emoji open where the keyboard goes, and Back puts them away', (tester) async {
      await phone(tester);
      await tester.tap(find.byTooltip('Emoji'));
      await tester.pump();
      expect(find.byTooltip('Keyboard'), findsOneWidget);
      expect(find.byType(EmojiGrid), findsOneWidget);
      expect(tester.getBottomLeft(find.byType(EmojiGrid)).dy, 800, reason: 'down to the bottom, in its place');

      await tester.tap(find.byWidgetPredicate((w) => w is EmojiGlyph && w.emoji == '😀').first);
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text, '😀');
      expect(find.byType(EmojiGrid), findsOneWidget, reason: 'open for more');

      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(EmojiGrid), findsNothing);
      expect(find.byTooltip('Emoji'), findsOneWidget);

      // Tapping the box hands back to the keyboard.
      await tester.tap(find.byTooltip('Emoji'));
      await tester.pump();
      await tester.tap(find.byType(TextField).first);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(EmojiGrid), findsNothing);
    });

    testWidgets('on a phone, a long message can be written full screen', (tester) async {
      await phone(tester);
      await tester.enterText(find.byType(TextField), 'one');
      await tester.pump();
      expect(find.byKey(const ValueKey('full screen')), findsNothing, reason: 'not for a line');

      await tester.enterText(find.byType(TextField), 'one\ntwo\nthree');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('full screen')));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Back to the chat'), findsOneWidget);
      expect(find.text('one\ntwo\nthree'), findsOneWidget, reason: 'the same text, and the box behind is out of sight');

      await tester.tap(find.byTooltip('Send').last);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Back to the chat'), findsNothing);
      expect(timeline.sent, ['one\ntwo\nthree']);
    });

    testWidgets('writing full screen, @ suggests members, and picking one stays there', (tester) async {
      await phone(tester);
      await tester.enterText(find.byType(TextField), 'one\ntwo\nthree');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('full screen')));
      await tester.pumpAndSettle();

      final full = find.byType(TextField).last;
      await tester.enterText(full, 'one\ntwo\nthree @mi');
      await tester.pump();
      expect(find.byType(SuggestionList), findsOneWidget);
      expect(find.descendant(of: find.byType(SuggestionList), matching: find.text('Mira')), findsOneWidget);

      await tester.tap(find.descendant(of: find.byType(SuggestionList), matching: find.text('Mira')));
      await tester.pump();
      expect(find.byType(SuggestionList), findsNothing);
      expect(find.byTooltip('Back to the chat'), findsOneWidget, reason: 'still writing full screen');
      expect(tester.widget<TextField>(full).controller!.text, startsWith('one\ntwo\nthree '));
      expect(tester.widget<TextField>(full).focusNode!.hasFocus, isTrue);
    });

    testWidgets('on a phone, + opens the camera and recent photos where the keyboard goes', (tester) async {
      final photos = _Photos();
      await phone(tester, photos: photos);
      await tester.tap(find.byTooltip('Upload a file'));
      await tester.pumpAndSettle();
      expect(find.text('Allow photos'), findsOneWidget, reason: 'asked for only now');
      await tester.tap(find.text('Allow photos'));
      await tester.pumpAndSettle();
      final beach = find.descendant(of: find.byType(RecentPhotos), matching: find.bySemanticsLabel('beach.jpg'));
      expect(beach, findsOneWidget);
      expect(find.text('0:07'), findsOneWidget, reason: "a video's length");

      await tester.tap(beach);
      await tester.pumpAndSettle();
      expect(controller.attachments.single.path, '/cache/beach.jpg');
      expect(controller.attachments.single.name, 'beach.jpg');
      await tester.tap(beach);
      await tester.pumpAndSettle();
      expect(controller.attachments, hasLength(1), reason: 'once');

      await tester.tap(find.text('Camera'));
      await tester.pumpAndSettle();
      expect(controller.attachments.last.path, '/cache/camera/shot.jpg');
    });

    testWidgets('with only some photos allowed, more can be picked', (tester) async {
      final photos = _Photos()..given = PhotoAccess.some;
      await phone(tester, photos: photos);
      await tester.tap(find.byTooltip('Upload a file'));
      await tester.pumpAndSettle();
      expect(find.text('Only the photos you picked'), findsOneWidget);
      await tester.tap(find.text('Pick more'));
      await tester.pumpAndSettle();
      expect(photos.asked, 1);
    });

    testWidgets('where we may not post, the box says so', (tester) async {
      timeline = _Recorder();
      controller = TimelineController(timeline);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [MiscordColors.dark]),
          home: Scaffold(
            body: Composer(controller: controller, roomName: 'news', onError: (e) => fail(e), canPost: false),
          ),
        ),
      );
      expect(find.text('You can\'t post in #news. Only some roles can.'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('timed out, the box says until when', (tester) async {
      timeline = _Recorder();
      controller = TimelineController(timeline);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [MiscordColors.dark]),
          home: Scaffold(
            body: Composer(
              controller: controller,
              roomName: 'news',
              onError: (e) => fail(e),
              timedOutUntil: DateTime(2030, 1, 2, 14, 5),
            ),
          ),
        ),
      );
      expect(find.textContaining('You\'re timed out until'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('slow mode holds the next message back, and counts down', (tester) async {
      var now = DateTime(2026, 11, 30, 12);
      clock = () => now;
      addTearDown(() => clock = DateTime.now);
      await pump(tester, slowMode: 10);
      await tester.enterText(find.byType(TextField), 'first');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(timeline.sent, ['first']);
      expect(find.textContaining('Slow mode is on: you can send again in 0:'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'second');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(timeline.sent, ['first'], reason: 'held back');
      now = now.add(const Duration(seconds: 11));
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('Slow mode is on'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(timeline.sent, ['first', 'second']);
    });

    testWidgets('picks a role, which goes with its members and colour', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), 'help @mod');
      await tester.pump();
      expect(find.text('Notify the 2 people with this role'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(timeline.sent, ['help @Moderators']);
      final draft = timeline.drafts.single;
      expect(draft.mentions, {'@Moderators': 'miscord-role:!mods'});
      expect(draft.roles.keys, ['!mods']);
      expect(draft.roles['!mods']!.members, mods.members);
      expect(draft.roles['!mods']!.color, '#3ba55d');
    });

    testWidgets('Ctrl+B bolds what\'s selected, sent as Markdown', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), 'very important');
      final field = tester.widget<TextField>(find.byType(TextField)).controller!;
      field.selection = const TextSelection(baseOffset: 5, extentOffset: 14);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(field.text, 'very **important**');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(timeline.sent, ['very **important**']);
    });

    testWidgets('editing a message keeps its mentions', (tester) async {
      await pump(tester);
      controller.edit(
        EventEntry(
          id: const ItemId.event(r'$mine'),
          sender: '@sam:example.org',
          timestampMs: BigInt.zero,
          isOwn: true,
          viewOnce: false,
          editable: true,
          canReply: true,
          highlighted: false,
          content: const EntryContent.text(
            body: 'ask Mira in #general',
            html:
                'ask <a href="https://matrix.to/#/@mira:example.org">Mira</a> in '
                '<a href="https://matrix.to/#/!general:example.org">#general</a>',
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
      );
      tester.testTextInput.log.clear();
      await tester.pump();
      // The field keeps the keyboard, so typing goes on at once.
      expect(tester.testTextInput.log.map((c) => c.method), isNot(contains('TextInput.clearClient')));
      expect(tester.testTextInput.hasAnyClients, isTrue);
      final field = tester.widget<TextField>(find.byType(TextField)).controller!;
      expect(field.text, 'ask @Mira in #general');
      await tester.enterText(find.byType(TextField), '${field.text} today');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(timeline.edited.single.text, 'ask @Mira in #general today');
      expect(timeline.edited.single.mentions, {
        '@Mira': 'https://matrix.to/#/@mira:example.org',
        '#general': 'https://matrix.to/#/!general:example.org',
      });
    });

    testWidgets('an emote opens for editing as /me, and a leading slash stays text', (tester) async {
      EventEntry entry(String body, {bool emote = false}) => EventEntry(
        id: const ItemId.event(r'$mine'),
        sender: '@sam:example.org',
        timestampMs: BigInt.zero,
        isOwn: true,
        viewOnce: false,
        editable: true,
        canReply: true,
        highlighted: false,
        content: EntryContent.text(body: body, emote: emote, notice: false, edited: false, emojiOnly: false),
        reactions: const [],
        sendState: const SendState.sent(),
        readBy: const [],
        playing: const [],
      );
      await pump(tester);
      final field = tester.widget<TextField>(find.byType(TextField)).controller!;
      controller.edit(entry('waves', emote: true));
      await tester.pump();
      expect(field.text, '/me waves');
      controller.edit(null);
      await tester.pump();
      controller.edit(entry('/etc/hosts is the file'));
      await tester.pump();
      expect(field.text, '//etc/hosts is the file');
    });

    testWidgets('a / lists the commands, and picking one fills it in', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), '/');
      await tester.pump();
      expect(find.text('COMMANDS'), findsOneWidget);
      expect(find.text('/shrug message'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '/m');
      await tester.pump();
      expect(find.text('/shrug message'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      final field = tester.widget<TextField>(find.byType(TextField)).controller!;
      expect(field.text, '/me ');
      expect(find.text('COMMANDS'), findsNothing);
      await tester.enterText(find.byType(TextField), '/me waves');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(timeline.sent, ['/me waves'], reason: 'the core makes it an emote');
    });

    testWidgets('escape closes the list for that word', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), '#ge');
      await tester.pump();
      expect(find.text('general'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.text('general'), findsNothing);
      await tester.enterText(find.byType(TextField), '#gen');
      await tester.pump();
      expect(find.text('general'), findsNothing);
    });

    testWidgets('a closed :shortcode: becomes its emoji', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), 'nice :fire:');
      await tester.pump();
      final field = tester.widget<TextField>(find.byType(TextField)).controller!;
      expect(field.text, 'nice 🔥');
      await tester.enterText(find.byType(TextField), 'ratio 10:30:');
      await tester.pump();
      expect(field.text, 'ratio 10:30:', reason: 'not a shortcode');
    });

    testWidgets('tapping an emoji suggestion inserts it', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), 'so :tad');
      await tester.pump();
      await tester.tap(find.text(':tada:'));
      await tester.pump();
      final field = tester.widget<TextField>(find.byType(TextField)).controller!;
      expect(field.text, 'so 🎉 ');
    });

    testWidgets('the room\'s custom emoji come first and go out with the message', (tester) async {
      await pump(tester);
      controller.packs = const [
        ImagePack(
          id: 'p',
          name: 'Haven',
          stateKey: '',
          images: [
            PackImage(shortcode: 'tada_cat', url: 'mxc://x/cat', emoticon: true, sticker: false),
            PackImage(shortcode: 'fire', url: 'mxc://x/fire', emoticon: true, sticker: false),
          ],
        ),
      ];
      await tester.enterText(find.byType(TextField), 'so :tad');
      await tester.pump();
      // The name, and the image's stand-in while it loads.
      expect(find.text(':tada_cat:'), findsNWidgets(2));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final field = tester.widget<TextField>(find.byType(TextField)).controller!;
      expect(field.text, 'so :tada_cat: ');

      // A custom :fire: isn't turned into the standard one.
      await tester.enterText(find.byType(TextField), '${field.text}and :fire:');
      await tester.pump();
      expect(field.text, 'so :tada_cat: and :fire:');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(timeline.sent, ['so :tada_cat: and :fire:']);
      expect(timeline.drafts.single.emotes, {'tada_cat': 'mxc://x/cat', 'fire': 'mxc://x/fire'});
    });
  });
}

/// A phone's photos: none allowed until asked.
class _Photos implements PhotoLibrary {
  PhotoAccess given = PhotoAccess.none;
  var asked = 0;

  @override
  Future<PhotoAccess> access() async => given;

  @override
  Future<PhotoAccess> ask() async {
    asked++;
    if (given == PhotoAccess.none) given = PhotoAccess.all;
    return given;
  }

  @override
  Future<List<LibraryItem>> recent({int limit = 60}) async => const [
    LibraryItem(uri: 'content://media/1', name: 'beach.jpg'),
    LibraryItem(uri: 'content://media/2', name: 'clip.mp4', video: true, duration: Duration(seconds: 7)),
  ];

  @override
  Future<Uint8List?> thumbnail(String uri, {int size = 256}) async => null;

  @override
  Future<String> copy(String uri) async => uri.endsWith('1') ? '/cache/beach.jpg' : '/cache/clip.mp4';

  @override
  Future<String?> camera() async => '/cache/camera/shot.jpg';
}
