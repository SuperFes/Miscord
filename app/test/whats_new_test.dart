import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/about.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/whats_new.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _release = AppVersion(version: '0.9.0', build: '1', platform: 'Linux x64');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => AppVersion.debugCurrent = null);

  test('the notes show once, on the first launch after an update', () async {
    AppVersion.debugCurrent = _release;
    SharedPreferences.setMockInitialValues({'whatsNew.seen': '0.8.0'});
    final due = await whatsNewDue();
    expect(due?.$1, '0.9.0');
    expect(due?.$2.map((n) => n.version), ['0.9.0']);
    expect(due?.$2.single.notes, contains('### Formatting'));
    expect(await whatsNewDue(), isNull, reason: 'shown already');
  });

  test('skipping versions brings theirs too, newest first', () async {
    AppVersion.debugCurrent = const AppVersion(version: '0.12.1', build: '1', platform: 'Linux x64');
    SharedPreferences.setMockInitialValues({'whatsNew.seen': '0.10.0'});
    expect((await whatsNewDue())?.$2.map((n) => n.version), ['0.12.1', '0.11.0', '0.10.1']);
  });

  test('versions in order, 0.10 after 0.9', () {
    expect(versionAfter('0.10.0', '0.9.0'), isTrue);
    expect(versionAfter('0.9.0', '0.10.0'), isFalse);
    expect(versionAfter('0.12.3', '0.12.3'), isFalse);
    expect(versionAfter('1.0.0', '0.17.0'), isTrue);
  });

  test('the changelog has every version bundled, newest first', () async {
    final all = await allReleaseNotes();
    final versions = all.map((n) => n.version).toList();
    // Newest first, whichever release that is now.
    expect(versions.skip(1).every((v) => versionAfter(versions.first, v)), isTrue);
    expect(
      versions,
      containsAllInOrder([
        '0.24.0',
        '0.23.0',
        '0.22.0',
        '0.21.0',
        '0.20.0',
        '0.19.0',
        '0.18.1',
        '0.18.0',
        '0.17.0',
        '0.12.3',
        '0.10.1',
        '0.9.0',
        '0.8.0',
        '0.4.0',
      ]),
    );
    expect(all.every((n) => !n.notes.contains('Full Changelog')), isTrue, reason: 'that link is the release page\'s');
  });

  testWidgets('the changelog page marks the version running', (tester) async {
    final all = (await tester.runAsync(allReleaseNotes))!;
    final newest = all.first.version;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: ChangelogPage(notes: all, current: newest),
      ),
    );
    expect(find.text('Changelog'), findsOneWidget);
    expect(find.byKey(ValueKey('version-$newest')), findsOneWidget);
    expect(find.text('This version'), findsOneWidget);
    // To the end of the page's own list: its height is an estimate until
    // it's built, and drags can land on the notes' own scrolling parts.
    final list = tester.state<ScrollableState>(find.byType(Scrollable).first).position;
    for (var i = 0; i < 50 && find.byKey(const ValueKey('version-0.4.0')).evaluate().isEmpty; i++) {
      list.jumpTo(list.maxScrollExtent);
      await tester.pump();
    }
    expect(find.byKey(const ValueKey('version-0.4.0')), findsOneWidget);
  });

  test('someone updating from before the notes were kept sees them too', () async {
    AppVersion.debugCurrent = _release;
    SharedPreferences.setMockInitialValues({'place.@sam:example.org': '{}'});
    expect((await whatsNewDue())?.$1, '0.9.0');
  });

  test('a new install has nothing new to show', () async {
    AppVersion.debugCurrent = _release;
    SharedPreferences.setMockInitialValues({});
    expect(await whatsNewDue(), isNull);
    expect((await SharedPreferences.getInstance()).getString('whatsNew.seen'), '0.9.0');
  });

  test('development builds and versions without notes show nothing', () async {
    SharedPreferences.setMockInitialValues({'whatsNew.seen': '0.8.0'});
    AppVersion.debugCurrent = const AppVersion(version: '0.0.0-dev.abc1234', build: '9', platform: 'Linux x64');
    expect(await whatsNewDue(), isNull);
    AppVersion.debugCurrent = const AppVersion(version: '0.8.5', build: '1', platform: 'Linux x64');
    expect(await whatsNewDue(), isNull);
  });

  testWidgets('the card shows the notes', (tester) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final notes = [(version: '0.9.0', notes: (await tester.runAsync(() => releaseNotes('0.9.0')))!)];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) =>
              TextButton(onPressed: () => showWhatsNew(context, '0.9.0', notes), child: const Text('go')),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('What\'s new in 0.9.0'), findsOneWidget);
    expect(find.textContaining('Spoilers', findRichText: true), findsWidgets);
    await tester.tap(find.text('Nice'));
    await tester.pumpAndSettle();
    expect(find.text('What\'s new in 0.9.0'), findsNothing);
  });
}
