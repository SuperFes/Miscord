import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/screens/pack_browser.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/emotes.dart';

PackImage _img(String code, {bool sticker = false}) =>
    PackImage(shortcode: code, url: 'mxc://x/$code', emoticon: !sticker, sticker: sticker);

ImagePack _pack(String id, String name, List<PackImage> images, {String? room}) =>
    ImagePack(id: id, name: name, roomId: room, stateKey: '', images: images);

final _mine = FoundPack(
  pack: _pack('user', 'Personal', [_img('blob')]),
  roomName: '',
  inServer: false,
  canEdit: true,
  everywhere: true,
  joined: true,
);
final _den = FoundPack(
  pack: _pack('!den|im.ponies.room_emotes|', 'Den emoji', [
    _img('wave'),
    _img('party'),
    _img('hi', sticker: true),
  ], room: '!den'),
  roomName: 'The Den',
  inServer: true,
  canEdit: false,
  everywhere: false,
  joined: true,
);
final _cats = FoundPack(
  pack: _pack('!dm|m.room.image_pack|cats', 'Cats', [_img('meow')], room: '!dm'),
  roomName: 'Mira',
  inServer: false,
  canEdit: false,
  everywhere: false,
  joined: true,
);
const _arcade = PackServer(roomId: '!arcade', name: 'Arcade');

class _Fake {
  final copied = <String>[];
  final packsCopied = <(String, String)>[];
  final everywhere = <(String, bool)>[];

  PackCalls get calls => PackCalls(
    browse: () async => [_mine, _den, _cats],
    at: (link) async {
      if (link.contains('nowhere')) throw Exception('that room keeps its packs to the people in it');
      return [
        FoundPack(
          pack: _pack('!far|im.ponies.room_emotes|', 'Far emoji', [_img('far')], room: '!far'),
          roomName: 'Far Away',
          inServer: true,
          canEdit: false,
          everywhere: false,
          joined: false,
        ),
      ];
    },
    servers: () async => [_arcade],
    serverPack: (room) async => '$room|im.ponies.room_emotes|',
    copyImages: (packId, images) async {
      copied.add('$packId: ${[for (final i in images) i.shortcode].join(' ')}');
      return images.length;
    },
    copyPack: (room, pack) async {
      packsCopied.add((room, pack.name));
      return '$room|im.ponies.room_emotes|copy';
    },
    setEverywhere: (packId, on) async => everywhere.add((packId, on)),
  );
}

Future<void> _show(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(1000, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark).copyWith(platform: TargetPlatform.linux),
      home: child,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('packs by where they are, searchable, and from a link', (tester) async {
    final fake = _Fake();
    await _show(tester, PackBrowser(calls: fake.calls));
    expect(find.text('YOURS'), findsOneWidget);
    expect(find.text('FROM YOUR SERVERS'), findsOneWidget);
    expect(find.text('FROM YOUR ROOMS'), findsOneWidget);
    expect(find.text('The Den · 2 emoji · 1 sticker'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('pack-search')), 'meow');
    await tester.pumpAndSettle();
    expect(find.text('Cats'), findsOneWidget);
    expect(find.text('Den emoji'), findsNothing);

    await tester.enterText(find.byKey(const Key('pack-link')), '#nowhere:x');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.textContaining('keeps its packs to the people in it'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('pack-link')), '#far:x');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('FROM THE LINK'), findsOneWidget);
    expect(find.text('Far emoji'), findsOneWidget);
  });

  testWidgets('a pack: used everywhere, copied to my emoji or a server', (tester) async {
    final fake = _Fake();
    await _show(tester, PackBrowser(calls: fake.calls));
    await tester.tap(find.text('Den emoji'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Use in all my rooms'));
    await tester.pumpAndSettle();
    expect(fake.everywhere, [(_den.pack.id, true)]);

    await tester.tap(find.text('Copy to my emoji'));
    await tester.pumpAndSettle();
    expect(fake.copied, ['user: wave party hi']);
    expect(find.text('Added 3 pictures to your emoji'), findsOneWidget);

    await tester.tap(find.text('Add to a server'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Arcade'));
    await tester.pumpAndSettle();
    expect(fake.packsCopied, [('!arcade', 'Den emoji')]);
  });

  testWidgets('our own pack offers nothing to copy', (tester) async {
    final fake = _Fake();
    await _show(tester, PackBrowser(calls: fake.calls));
    await tester.tap(find.text('Personal'));
    await tester.pumpAndSettle();
    expect(find.text('Copy to my emoji'), findsNothing);
    expect(find.text('Use in all my rooms'), findsNothing);
  });

  testWidgets('stealing an emoji: into my emoji, or a server\'s pack', (tester) async {
    final fake = _Fake();
    final image = _img('wave');
    await _show(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showEmoteCard(context, calls: fake.calls, image: image, pack: _den.pack, where: 'The Den'),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text(':wave:'), findsOneWidget);
    expect(find.text('From Den emoji in The Den'), findsOneWidget);
    expect(find.text('See the whole pack (3)'), findsOneWidget);

    await tester.tap(find.text('Add to my emoji'));
    await tester.pumpAndSettle();
    expect(fake.copied, ['user: wave']);
    expect(find.text(':wave:'), findsNothing, reason: 'closed once added');

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to a server'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Arcade'));
    await tester.pumpAndSettle();
    expect(fake.copied.last, '!arcade|im.ponies.room_emotes|: wave');
  });

  testWidgets('from the card to the whole pack', (tester) async {
    final fake = _Fake();
    await _show(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showEmoteCard(context, calls: fake.calls, image: _img('wave'), pack: _den.pack),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('See the whole pack (3)'));
    await tester.pumpAndSettle();
    expect(find.text('The Den · 2 emoji · 1 sticker'), findsOneWidget, reason: 'where it is, from the browser');
    expect(find.text('Use in all my rooms'), findsOneWidget);
  });

  group('pictures from messages', () {
    test('only plain media can go in a pack', () {
      expect(plainMxc('{"url":"mxc://x/a"}'), 'mxc://x/a');
      expect(plainMxc('{"file":{"url":"mxc://x/a"}}'), isNull);
      expect(plainMxc('nope'), isNull);
    });

    test('a pack\'s own entry, or one made from the message', () {
      final packs = [_den.pack];
      expect(emoteImage(packs, url: 'mxc://x/wave', alt: ':whatever:').shortcode, 'wave');
      final stranger = emoteImage(packs, url: 'mxc://y/z', alt: ':party parrot:');
      expect((stranger.shortcode, stranger.emoticon, stranger.sticker), ('party_parrot', true, false));
      final sticker = stickerImage(packs, url: 'mxc://y/s', body: 'Hello there!', width: 100, height: 80);
      expect(
        (sticker.shortcode, sticker.body, sticker.sticker, sticker.width),
        ('Hello_there', 'Hello there!', true, 100),
      );
      expect(packOf(packs, 'mxc://x/hi')?.name, 'Den emoji');
    });
  });
}
