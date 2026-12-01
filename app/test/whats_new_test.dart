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
    expect(due?.$2, contains('### Formatting'));
    expect(await whatsNewDue(), isNull, reason: 'shown already');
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
    final notes = (await tester.runAsync(() => releaseNotes('0.9.0')))!;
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
