import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/downloads.dart';
import 'package:miscord/src/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const channel = MethodChannel('miscord/downloads');
  late List<MethodCall> calls;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'pickFolder' => {'tree': 'content://tree/primary%3AMusic', 'name': 'Music'},
        'toDownloads' => 'Download/Miscord',
        'toFolder' => 'Music',
        _ => null,
      };
    });
  });

  Future<(DownloadPlace, String?)?> ask(WidgetTester tester, String choice) async {
    (DownloadPlace, String?)? chosen;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => chosen = await askDownloadPlace(context),
            child: const Text('save'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();
    expect(find.text('Where should downloads go?'), findsOneWidget);
    await tester.tap(find.text(choice));
    await tester.pumpAndSettle();
    return chosen;
  }

  testWidgets('the first download asks where; Download/Miscord is kept for next time', (tester) async {
    expect(await downloadPlace(), isNull);
    expect(await ask(tester, 'Download/Miscord'), (DownloadPlace.downloads, null));
    expect(await downloadPlace(), (DownloadPlace.downloads, null));
  });

  testWidgets('a folder is picked with Android\'s picker and kept', (tester) async {
    expect(await ask(tester, 'A folder you pick'), (DownloadPlace.folder, 'content://tree/primary%3AMusic'));
    expect(calls.single.method, 'pickFolder');
    expect(await downloadPlace(), (DownloadPlace.folder, 'content://tree/primary%3AMusic'));
  });

  testWidgets('dismissed, nothing is kept', (tester) async {
    expect(await ask(tester, 'Cancel'), isNull);
    expect(await downloadPlace(), isNull);
  });

  test('a file goes where downloads go, with its type', () async {
    expect(
      await placeDownload(place: DownloadPlace.downloads, file: '/cache/a/photo.jpg', name: 'photo.jpg'),
      'Download/Miscord',
    );
    expect(calls.last.method, 'toDownloads');
    expect((calls.last.arguments as Map)['mime'], 'image/jpeg');
    await placeDownload(place: DownloadPlace.folder, tree: 'content://tree/x', file: '/cache/b/notes', name: 'notes');
    expect(calls.last.method, 'toFolder');
    expect((calls.last.arguments as Map)['tree'], 'content://tree/x');
    expect((calls.last.arguments as Map)['mime'], 'application/octet-stream');
    await placeDownload(place: DownloadPlace.ask, file: '/cache/c/song.mp3', name: 'song.mp3');
    expect(calls.last.method, 'saveAs');
  });
}
