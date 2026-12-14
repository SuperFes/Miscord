import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/media.dart';
import 'package:miscord/src/rust/api/timeline_types.dart';
import 'package:miscord/src/screens/emoji_manager.dart';
import 'package:miscord/src/theme.dart';

import 'screenshots/fake_client.dart';

final _png = File('test/fixtures/avatar3.png').readAsBytesSync();

Future<FakeClient> _open(
  WidgetTester tester, {
  int files = 1,
  List<(Uint8List, String)>? picked,
  Future<PackFileRead> Function(Uint8List, String)? readPack,
  Future<Uint8List?> Function(Uint8List)? webCopy,
}) async {
  tester.view.physicalSize = const Size(900, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final client = FakeClient();
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: MediaScope(
        cache: MediaCache(FixtureMedia()),
        child: EmojiManager(
          client: client,
          source: const ServerEmoji('!haven', 'Nerd Haven'),
          pickImages: () async => picked ?? [for (var i = 0; i < files; i++) (_png, 'Party Parrot $i.png')],
          readPack: readPack,
          webCopy: webCopy,
          pickImage: () async => (_png, 'icon.png'),
        ),
      ),
    ),
  );
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return client;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('several pictures go up at once, each named from its file', (tester) async {
    final client = await _open(tester, files: 3);
    await tester.tap(find.text('Upload'));
    await _settle(tester);
    expect(find.text('Add 3 emoji'), findsOneWidget);
    // Two the same can't both go in.
    await tester.enterText(find.widgetWithText(TextField, 'party_parrot_2'), 'party_parrot_0');
    await tester.pump();
    expect(find.text('Already used above'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'party_parrot_0').last, 'parrot');
    await tester.pump();
    await tester.tap(find.text('Add 3'));
    await _settle(tester);
    expect(client.packCalls, ['add !haven|m.room.image_pack| party_parrot_0,party_parrot_1,parrot']);
  });

  testWidgets('pictures are renamed, packs renamed and given icons', (tester) async {
    final client = await _open(tester);
    await tester.tap(find.byTooltip('Rename :blobmira:'));
    await _settle(tester);
    await tester.enterText(find.byType(TextField), 'mira_blob');
    await tester.tap(find.text('Save'));
    await _settle(tester);

    await tester.tap(find.byTooltip('Pack options').first);
    await _settle(tester);
    await tester.tap(find.text('Rename pack'));
    await _settle(tester);
    await tester.enterText(find.byType(TextField), 'Haven classics');
    await tester.tap(find.text('Save'));
    await _settle(tester);

    await tester.tap(find.byTooltip('Pack options').first);
    await _settle(tester);
    await tester.tap(find.text('Change icon'));
    await _settle(tester);
    expect(client.packCalls, [
      'rename !haven|m.room.image_pack| blobmira mira_blob',
      'name !haven|m.room.image_pack| Haven classics',
      'icon !haven|m.room.image_pack| icon.png',
    ]);
  });

  testWidgets('a server\'s pack can be used in all our rooms', (tester) async {
    final client = await _open(tester);
    await tester.tap(find.text('Use in all your rooms').first);
    await _settle(tester);
    expect(client.packCalls, ['everywhere !haven|m.room.image_pack| true']);
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile).first).value, isTrue);
  });

  testWidgets('a zip of pictures goes up as a pack of its own, named as it came', (tester) async {
    final client = await _open(
      tester,
      picked: [
        (Uint8List.fromList([0x50, 0x4B, 3, 4]), 'blobcats.zip'),
      ],
      readPack: (data, name) async => PackFileRead(
        name: 'blobcats',
        pictures: [
          NewPackImage(shortcode: 'blobcat_heart', data: _png, filename: 'a1.png'),
          NewPackImage(shortcode: 'blobcat_wave', data: _png, filename: 'a2.png'),
        ],
        skipped: const ['readme.md: not a PNG, JPEG, GIF or WebP picture'],
      ),
    );
    await tester.tap(find.text('Upload'));
    await _settle(tester);
    expect(find.text('Add 2 emoji'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'blobcat_heart'), findsOneWidget);
    expect(find.text('A new pack'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'blobcats'), 'Blob cats');
    await tester.pump();
    await tester.tap(find.text('Add 2'));
    await _settle(tester);
    expect(client.packCalls, ['new pack !haven Blob cats blobcat_heart,blobcat_wave']);
    expect(find.textContaining('Left out readme.md'), findsOneWidget);
  });

  testWidgets('a pack already on Matrix is copied, not uploaded again', (tester) async {
    final client = await _open(
      tester,
      picked: [(Uint8List.fromList('{}'.codeUnits), 'doggos.json')],
      readPack: (data, name) async => const PackFileRead(
        name: 'Doggos',
        pictures: [],
        onMatrix: ImagePack(
          id: '',
          name: 'Doggos',
          stateKey: '',
          images: [PackImage(shortcode: 'wave', url: 'mxc://a.b/1', emoticon: false, sticker: true)],
        ),
        skipped: [],
      ),
    );
    await tester.tap(find.text('Upload'));
    await _settle(tester);
    expect(find.text('Add "Doggos"?'), findsOneWidget);
    await tester.tap(find.text('Add'));
    await _settle(tester);
    expect(client.packCalls, ['copy pack !haven Doggos']);
  });

  testWidgets('a file that isn\'t a pack says so', (tester) async {
    final client = await _open(
      tester,
      picked: [(Uint8List.fromList('{}'.codeUnits), 'notes.json')],
      readPack: (data, name) async => throw Exception("notes.json isn't an emoji pack Miscord knows"),
    );
    await tester.tap(find.text('Upload'));
    await _settle(tester);
    expect(find.textContaining("Couldn't read notes.json"), findsOneWidget);
    expect(client.packCalls, isEmpty);
  });

  group('pictures other apps may not show', () {
    // A TIFF's first bytes: Miscord shows it, other apps mostly don't.
    final tiff = Uint8List.fromList([0x49, 0x49, 0x2A, 0x00, ...List.filled(32, 0)]);

    testWidgets('can go up as a WebP copy', (tester) async {
      final copied = <Uint8List>[];
      final client = await _open(
        tester,
        picked: [(tiff, 'Scan.tiff')],
        webCopy: (data) async {
          copied.add(data);
          return _png;
        },
      );
      await tester.tap(find.text('Upload'));
      await _settle(tester);
      expect(find.text('Add a WebP copy instead?'), findsOneWidget);
      expect(find.textContaining('TIFF, which Miscord shows'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('webp-copies')));
      await _settle(tester);
      await tester.tap(find.text('Add'));
      await _settle(tester);
      expect(copied, [tiff]);
      expect(client.addedFiles, ['Scan.webp']);
    });

    testWidgets('or as they are, and what every app shows isn\'t asked about', (tester) async {
      final client = await _open(
        tester,
        picked: [(tiff, 'Scan.tiff'), (_png, 'Parrot.png')],
        webCopy: (_) async => fail('no copy wanted'),
      );
      await tester.tap(find.text('Upload'));
      await _settle(tester);
      expect(find.textContaining('Scan.tiff is TIFF'), findsOneWidget);
      await tester.tap(find.text('Keep as it is'));
      await _settle(tester);
      await tester.tap(find.text('Add 2'));
      await _settle(tester);
      expect(client.packCalls, ['add !haven|m.room.image_pack| scan,parrot']);
    });
  });
}
