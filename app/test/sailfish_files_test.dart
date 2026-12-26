import 'dart:io';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/l10n/app_localizations.dart';
import 'package:miscord/src/sailfish_files.dart';
import 'package:miscord/src/theme.dart';

void main() {
  late Directory home;
  setUp(() => home = Directory.systemTemp.createTempSync('sailfish-home'));
  tearDown(() => home.deleteSync(recursive: true));

  File put(String path, {DateTime? at}) {
    final file = File('${home.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync('x');
    if (at != null) file.setLastModifiedSync(at);
    return file;
  }

  test('saving goes to Downloads, under a name nothing has yet', () async {
    put('Downloads/cat.png');
    put('Downloads/cat (2).png');
    final files = SailfishFiles(navigator: () => null, home: home.path);
    final saved = await files.getSaveLocation(options: const SaveDialogOptions(suggestedName: 'cat.png'));
    expect(saved!.path, '${home.path}/Downloads/cat (3).png');
    expect(await freePath(Directory('${home.path}/Downloads'), 'notes'), '${home.path}/Downloads/notes');
  });

  test('a picker offers what its type groups allow', () {
    final images = Accepts([
      const XTypeGroup(label: 'Images', extensions: ['png', '.JPG']),
    ]);
    expect(images('/a/b.png'), isTrue);
    expect(images('/a/b.jpg'), isTrue);
    expect(images('/a/b.pdf'), isFalse);
    final byMime = Accepts([
      const XTypeGroup(mimeTypes: ['video/*']),
    ]);
    expect(byMime('/a/clip.mp4'), isTrue);
    expect(byMime('/a/b.png'), isFalse);
    expect(Accepts(null)('/a/anything.bin'), isTrue);
    expect(
      Accepts([const XTypeGroup(label: 'All')])('/a/anything.bin'),
      isTrue,
      reason: 'a group with nothing in it allows all',
    );
  });

  test('recent pictures and videos are newest first, without hidden folders or other files', () async {
    put('Pictures/Camera/old.jpg', at: DateTime(2026, 1, 1));
    put('Pictures/Camera/new.jpg', at: DateTime(2026, 12, 1));
    put('Videos/clip.mp4', at: DateTime(2026, 6, 1));
    put('Pictures/.thumbnails/t.jpg', at: DateTime(2026, 12, 20));
    put('Pictures/notes.txt', at: DateTime(2026, 12, 20));
    final recent = await recentMedia([
      Directory('${home.path}/Pictures'),
      Directory('${home.path}/Videos'),
    ], Accepts(null));
    expect([for (final f in recent) f.path.split('/').last], ['new.jpg', 'clip.mp4', 'old.jpg']);
  });

  testWidgets('several files are chosen from a folder, in the order picked', (tester) async {
    put('Documents/b.pdf');
    put('Documents/a.txt');
    Directory('${home.path}/Documents/Work').createSync();
    List<String>? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        localizationsDelegates: L.localizationsDelegates,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => picked = await Navigator.push<List<String>>(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    SailfishFilePicker(home: home.path, accepts: Accepts(null), what: PickFor.many, cards: const []),
              ),
            ),
            child: const Text('attach'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('attach'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Documents'));
    // The folder's read for real, a step at a time.
    for (var i = 0; i < 20 && find.text('Work').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
    expect(find.text('Work'), findsOneWidget, reason: 'folders first');
    await tester.tap(find.text('b.pdf'));
    await tester.tap(find.text('a.txt'));
    await tester.pump();
    await tester.tap(find.text('Choose 2'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(picked, ['${home.path}/Documents/b.pdf', '${home.path}/Documents/a.txt']);
  });
}
