import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/about.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/updates.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _current = AppVersion(version: '0.9.0', build: '1', platform: 'Linux x64');

String _releases(List<(String, {bool draft})> tags) => jsonEncode([
  for (final (tag, :draft) in tags)
    {
      'tag_name': tag,
      'draft': draft,
      'prerelease': true,
      'html_url': 'https://github.com/SuperFes/Miscord/releases/tag/$tag',
      'body': '### Calls\n- Calls on $tag',
    },
]);

/// Counts its fetches and answers with [body].
class _GitHub {
  _GitHub(this.body);

  String body;
  var asked = 0;

  Future<String> call(Uri url) async {
    asked++;
    return body;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    updateStatus.clear();
  });

  test('which versions are newer', () {
    expect(isNewer('0.10.0', '0.9.1'), isTrue);
    expect(isNewer('0.9.1', '0.9.0'), isTrue);
    expect(isNewer('0.9.0', '0.9.0'), isFalse);
    expect(isNewer('0.8.0', '0.9.0'), isFalse);
    expect(isNewer('1.0.0', '1.0.0-beta.2'), isTrue);
    expect(isNewer('1.0.0-beta.2', '1.0.0'), isFalse);
    expect(isNewer('1.0.0-beta.3', '1.0.0-beta.2'), isTrue);
  });

  test('asks GitHub at most once a day, skipping drafts', () async {
    var now = DateTime(2026, 12, 1, 9);
    final github = _GitHub(_releases([('v0.11.0', draft: true), ('v0.10.0', draft: false), ('v0.9.0', draft: false)]));
    final check = UpdateCheck(fetch: github.call, now: () => now);

    final update = await check.check(_current);
    expect(update?.version, '0.10.0');
    expect(update?.page, 'https://github.com/SuperFes/Miscord/releases/tag/v0.10.0');
    expect(update?.notes, contains('Calls on v0.10.0'));

    now = now.add(const Duration(hours: 5));
    expect((await check.check(_current))?.version, '0.10.0', reason: 'remembered');
    expect(github.asked, 1);

    now = now.add(const Duration(hours: 20));
    github.body = _releases([('v0.10.1', draft: false)]);
    expect((await check.check(_current))?.version, '0.10.1');
    expect(github.asked, 2);
  });

  test('nothing when this is the latest, dismissed, turned off or a development build', () async {
    final github = _GitHub(_releases([('v0.9.0', draft: false)]));
    expect(await UpdateCheck(fetch: github.call).check(_current), isNull);

    github.body = _releases([('v0.10.0', draft: false)]);
    final check = UpdateCheck(fetch: github.call);
    final update = (await check.check(_current, now: true))!;
    await UpdateCheck.dismiss(update);
    expect(await check.check(_current), isNull);
    expect((await check.check(_current, now: true))?.version, '0.10.0', reason: 'asked for by hand');

    await UpdateCheck.setEnabled(false);
    expect(await check.check(_current, now: true), isNull);
    await UpdateCheck.setEnabled(true);

    const dev = AppVersion(version: '0.0.0-dev.abc1234', build: '5', platform: 'Linux x64');
    expect(await check.check(dev, now: true), isNull);
  });

  testWidgets('the banner says what\'s out, with its notes', (tester) async {
    var dismissed = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: UpdateBanner(
            update: const Update(version: '0.10.0', page: 'https://example.org', notes: '### Calls\n- Video calls'),
            onDismiss: () => dismissed = true,
          ),
        ),
      ),
    );
    expect(find.text('Miscord 0.10.0 is out.'), findsOneWidget);
    await tester.tap(find.text('What\'s new'));
    await tester.pumpAndSettle();
    expect(find.text('What\'s new in 0.10.0'), findsOneWidget);
    expect(find.textContaining('Video calls', findRichText: true), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Not now'));
    expect(dismissed, isTrue);
  });

  testWidgets('About checks now, and the check can be turned off', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AppVersion.debugCurrent = _current;
    addTearDown(() => AppVersion.debugCurrent = null);
    final github = _GitHub(_releases([('v0.10.0', draft: false)]));
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: AboutSection(updates: UpdateCheck(fetch: github.call)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check now'));
    await tester.pumpAndSettle();
    expect(find.text('Miscord 0.10.0 is out.'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget, reason: 'right here, not only in a banner elsewhere');
    expect(find.textContaining('banner at the top'), findsNothing);

    await tester.tap(find.text('Check for updates'));
    await tester.pumpAndSettle();
    expect(await UpdateCheck.enabled(), isFalse);
  });

  testWidgets('leaving About and coming back keeps what the check found', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AppVersion.debugCurrent = _current;
    addTearDown(() => AppVersion.debugCurrent = null);
    final github = _GitHub(_releases([('v0.10.0', draft: false)]));
    Widget about(bool shown) => MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Scaffold(
        body: shown ? AboutSection(updates: UpdateCheck(fetch: github.call)) : const Text('elsewhere'),
      ),
    );
    await tester.pumpWidget(about(true));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check now'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(about(false));
    await tester.pumpAndSettle();
    await tester.pumpWidget(about(true));
    await tester.pumpAndSettle();
    expect(find.text('Miscord 0.10.0 is out.'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
    expect(github.asked, 1, reason: 'not asked again');
  });

  test('the daily check\'s find is offered in About too', () {
    const update = Update(version: '0.10.0', page: 'p', notes: '', assets: {});
    updateStatus.heard(update);
    expect(updateStatus.found?.version, '0.10.0');
    expect(updateStatus.status, 'Miscord 0.10.0 is out.');
  });
}
