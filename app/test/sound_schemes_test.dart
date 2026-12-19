import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/rust/frb_generated.dart';
import 'package:miscord/src/sound_schemes.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/widgets/sound_scheme_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The core's side: what it was told, and sounds as bytes.
class _Core implements RustLibApi {
  String scheme = 'classic';
  final own = <String, Uint8List?>{};

  @override
  void crateApiCallsSetSoundScheme({required String scheme}) => this.scheme = scheme;

  @override
  void crateApiCallsSetOwnSound({required String sound, Uint8List? wav}) => own[sound] = wav;

  @override
  Future<Uint8List> crateApiCallsOwnSoundFile({required List<int> data, required String filename}) async {
    if (!filename.endsWith('.mp3')) throw Exception('not a sound');
    return Uint8List.fromList([82, 73, 70, 70, ...data]);
  }

  @override
  Uint8List crateApiCallsSoundWav({required String sound, String? scheme}) {
    final ownWav = own[sound];
    if (ownWav != null) return ownWav;
    return this.scheme == 'silent' ? Uint8List(0) : Uint8List.fromList([1, 2, 3]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final core = _Core();
  setUpAll(() => RustLib.initMock(api: core));
  late Directory folder;
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    folder = Directory.systemTemp.createTempSync('miscord-sounds');
    soundFoldersForTests = folder;
    core
      ..scheme = 'classic'
      ..own.clear();
    soundScheme.value = SoundScheme.classic;
    ownSounds.value = const {};
  });
  tearDown(() {
    soundFoldersForTests = null;
    folder.deleteSync(recursive: true);
  });

  // Real files don't finish under the test's clock: tap where the clock is
  // real, wait for them, then draw.
  Future<void> tapWithFiles(WidgetTester tester, Finder target, bool Function() done) async {
    await tester.runAsync(() async {
      await tester.tap(target);
      for (var i = 0; i < 100 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pumpAndSettle();
  }

  Future<List<(MiscordSound, SoundScheme?)>> open(WidgetTester tester, {String pickName = 'bonk.mp3'}) async {
    final heard = <(MiscordSound, SoundScheme?)>[];
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SoundSchemeSettings(
              pick: () async => (data: Uint8List.fromList([9, 9]), name: pickName),
              preview: (sound, {scheme}) => heard.add((sound, scheme)),
            ),
          ),
        ),
      ),
    );
    return heard;
  }

  testWidgets('picking a scheme tells the core and is kept; each can be heard first', (tester) async {
    final heard = await open(tester);
    await tester.tap(find.byTooltip('Hear Retro'));
    expect(heard.single, (MiscordSound.joined, SoundScheme.retro), reason: "heard, but not picked");
    expect(core.scheme, 'classic');

    await tester.tap(find.text('Retro'));
    await tester.pump();
    expect(core.scheme, 'retro');
    expect((await SharedPreferences.getInstance()).getString('sound_scheme'), 'retro');

    // The next start.
    core.scheme = 'classic';
    soundScheme.value = SoundScheme.classic;
    await tester.runAsync(loadSoundScheme);
    expect(core.scheme, 'retro');
    expect(soundScheme.value, SoundScheme.retro);
  });

  testWidgets('a sound of our own, kept for the next start, and back to the scheme\'s', (tester) async {
    await open(tester);
    await tester.tap(find.text('Each sound'));
    await tester.pumpAndSettle();
    final joins = find.ancestor(of: find.text('Someone joins a call'), matching: find.byType(ListTile));
    await tapWithFiles(
      tester,
      find.descendant(of: joins, matching: find.text('Use your own')),
      () => ownSounds.value.isNotEmpty,
    );
    expect(core.own['joined'], [82, 73, 70, 70, 9, 9]);
    expect(find.descendant(of: joins, matching: find.text('Your own sound')), findsOneWidget);
    expect(File('${folder.path}/sounds/joined.wav').existsSync(), isTrue);

    core.own.clear();
    await tester.runAsync(loadSoundScheme);
    expect(core.own['joined'], [82, 73, 70, 70, 9, 9], reason: 'told again as the app starts');

    await tapWithFiles(
      tester,
      find.descendant(of: joins, matching: find.byTooltip("Back to the scheme's sound")),
      () => !File('${folder.path}/sounds/joined.wav').existsSync(),
    );
    expect(core.own.containsKey('joined') && core.own['joined'] == null, isTrue);
    expect(File('${folder.path}/sounds/joined.wav').existsSync(), isFalse);
    expect(find.descendant(of: joins, matching: find.text('Your own sound')), findsNothing);
  });

  testWidgets('a file that isn\'t a sound says so', (tester) async {
    await open(tester, pickName: 'notes.txt');
    await tester.tap(find.text('Each sound'));
    await tester.pumpAndSettle();
    final joins = find.ancestor(of: find.text('Someone joins a call'), matching: find.byType(ListTile));
    await tapWithFiles(
      tester,
      find.descendant(of: joins, matching: find.text('Use your own')),
      () => find.byType(SnackBar).evaluate().isNotEmpty,
    );
    expect(find.textContaining("Couldn't use that sound"), findsOneWidget);
    expect(ownSounds.value, isEmpty);
  });

  test("a Linux notification plays the desktop's sound in Classic, ours otherwise, none when silent", () async {
    expect(await notificationSound(mention: false), (file: null, silent: false));

    await chooseSoundScheme(SoundScheme.crisp);
    final crisp = await notificationSound(mention: true);
    expect(crisp.silent, isFalse);
    expect(File(crisp.file!).readAsBytesSync(), [1, 2, 3]);
    expect(crisp.file, contains('mention-crisp'));

    await chooseSoundScheme(SoundScheme.silent);
    expect(await notificationSound(mention: false), (file: null, silent: true));

    // Our own plays even in Classic, and even silent.
    await useOwnSound(MiscordSound.message, Uint8List.fromList([7]), 'ding.mp3');
    final own = await notificationSound(mention: false);
    expect(File(own.file!).readAsBytesSync(), [82, 73, 70, 70, 7]);
  });
}
