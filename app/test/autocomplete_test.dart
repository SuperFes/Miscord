import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/emoji.dart';
import 'package:miscord/src/rust/api/timeline.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/autocomplete.dart';
import 'package:miscord/src/timeline/composer.dart';
import 'package:miscord/src/timeline/mentions.dart';
import 'package:miscord/src/timeline/timeline_controller.dart';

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
  final sent = <String>[];
  final emotes = <Map<String, String>>[];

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
  Future<void> send({required String markdown, String? replyTo, required Map<String, String> emotes}) async {
    sent.add(markdown);
    this.emotes.add(emotes);
  }

  final edited = <String>[];

  @override
  Future<void> edit({required ItemId item, required String markdown, required Map<String, String> emotes}) async =>
      edited.add(markdown);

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

  test('picked mentions become matrix.to links, except in code', () {
    final mentions = [
      PickedMention.user(_members[2]),
      PickedMention.user(_member('@sam2:example.org', 'Sam')),
      PickedMention.channel(_channels[0]),
    ];
    expect(
      linkMentions('@Sam Smith and @Sam, see #miscord-dev but not `@Sam`', mentions),
      '[Sam Smith](https://matrix.to/#/@sam:example.org) and [Sam](https://matrix.to/#/@sam2:example.org), '
      'see [#miscord-dev](https://matrix.to/#/!dev:example.org?via=example.org) but not `@Sam`',
    );
    expect(linkMentions('@Samuel', mentions), '@Samuel', reason: 'only whole names');
    expect(
      linkMentions('@Odd [name]', [PickedMention.user(_member('@o:x', 'Odd [name]'))]),
      r'[Odd \[name\]](https://matrix.to/#/@o:x)',
    );
  });

  test('mentions are read from HTML bodies', () {
    expect(
      htmlMentions(
        '<a href="https://matrix.to/#/@mira:example.org">Mira</a>: see '
        '<a href="https://matrix.to/#/%23dev%3Aexample.org?via=x">#dev &amp; co</a> '
        '<a href="https://example.org">site</a>',
      ),
      [(text: 'Mira', target: '@mira:example.org'), (text: '#dev & co', target: '#dev:example.org')],
    );
    expect(htmlMentions(null), isEmpty);
  });

  group('composer', () {
    late _Recorder timeline;
    late TimelineController controller;

    Future<void> pump(WidgetTester tester) async {
      timeline = _Recorder();
      controller = TimelineController(timeline);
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
      expect(timeline.sent, ['hey [Mira](https://matrix.to/#/@mira:example.org) look']);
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
      expect(timeline.edited, [
        'ask [Mira](https://matrix.to/#/@mira:example.org) in [#general](https://matrix.to/#/!general:example.org) today',
      ]);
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
      expect(timeline.emotes, [
        {'tada_cat': 'mxc://x/cat', 'fire': 'mxc://x/fire'},
      ]);
    });
  });
}
