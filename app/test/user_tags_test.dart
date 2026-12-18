import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/message_tile.dart';
import 'package:miscord/src/user_tags.dart';

const _rust = UserTag(label: 'Knows Rust', color: '#57f287');
const _here = UserTag(label: 'Argumentative', server: '!here:x');

class _Tags {
  final views = StreamController<UserTagsView>.broadcast();
  final saved = <(String, List<UserTag>)>[];
  Object? fail;

  late final store = UserTagStore(views.stream, (userId, tags) async {
    if (fail case final e?) throw e;
    saved.add((userId, tags));
  });

  Future<void> show(Map<String, List<UserTag>> people, {bool locked = false}) async {
    store; // Listening before anything is sent.
    views.add(
      UserTagsView(
        people: [for (final MapEntry(:key, :value) in people.entries) PersonTags(userId: key, tags: value)],
        locked: locked,
      ),
    );
    await Future<void>.delayed(Duration.zero);
  }
}

EventEntry _message() => EventEntry(
  id: const ItemId.event(r'$m'),
  sender: '@them:x',
  senderName: 'Them',
  timestampMs: BigInt.zero,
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
);

Widget _app(UserTagStore store, Widget child, {String? server}) => MaterialApp(
  theme: buildTheme(Brightness.dark),
  home: UserTagScope(
    store: store,
    server: server,
    serverName: 'Here',
    child: Material(child: child),
  ),
);

void main() {
  final actions = MessageActions(
    onReact: (_, _) {},
    onReply: (_) {},
    onEdit: (_) {},
    onDelete: (_) {},
    onNeedReply: (_) {},
    roomName: (_) => null,
  );

  test('a tag kept to a server shows there only', () async {
    final tags = _Tags();
    await tags.show({
      '@them:x': [_rust, _here],
    });
    expect(tags.store.shownIn('@them:x', '!here:x'), [_rust, _here]);
    expect(tags.store.shownIn('@them:x', '!elsewhere:x'), [_rust]);
    expect(tags.store.shownIn('@them:x', null), [_rust]);
    expect(tags.store.all('@nobody:x'), isEmpty);
  });

  test('a save that fails puts the tags back', () async {
    final tags = _Tags()..fail = Exception('offline');
    await tags.show({
      '@them:x': [_rust],
    });
    await expectLater(tags.store.set('@them:x', const []), throwsException);
    expect(tags.store.all('@them:x'), [_rust]);
  });

  testWidgets('our tags show beside their name in a message', (tester) async {
    final tags = _Tags();
    await tester.pumpWidget(
      _app(
        tags.store,
        MessageTile(event: _message(), grouped: false, actions: actions),
        server: '!elsewhere:x',
      ),
    );
    await tester.runAsync(
      () => tags.show({
        '@them:x': [_rust, _here],
      }),
    );
    await tester.pump();
    expect(find.text('Knows Rust'), findsOneWidget);
    expect(find.text('Argumentative'), findsNothing, reason: 'kept to another server');
  });

  testWidgets('the editor adds a tag for this server and takes one off', (tester) async {
    final tags = _Tags();
    await tester.runAsync(
      () => tags.show({
        '@them:x': [_rust],
      }),
    );
    await tester.pumpWidget(
      _app(
        tags.store,
        UserTagEditor(store: tags.store, userId: '@them:x', name: 'Them', server: '!here:x', serverName: 'Here'),
        server: '!here:x',
      ),
    );
    expect(find.text('Everywhere'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove Knows Rust'));
    await tester.enterText(find.byType(TextField), '  Argumentative ');
    await tester.tap(find.byTooltip('Red'));
    await tester.tap(find.text('Only in Here'));
    await tester.pump();
    await tester.tap(find.text('Add tag'));
    await tester.pump();
    expect(find.text('Only in Here'), findsNWidgets(2), reason: 'the new tag says where, beside the switch');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(tags.saved.single.$1, '@them:x');
    expect(tags.saved.single.$2, [const UserTag(label: 'Argumentative', color: '#ed4245', server: '!here:x')]);
  });

  testWidgets('a device without the key says so on the card', (tester) async {
    final tags = _Tags();
    await tester.runAsync(() => tags.show(const {}, locked: true));
    await tester.pumpWidget(_app(tags.store, const UserTagsSection(userId: '@them:x', name: 'Them')));
    expect(find.textContaining('open once this device has their key'), findsOneWidget);
    expect(find.text('Add a tag'), findsNothing);
  });
}
