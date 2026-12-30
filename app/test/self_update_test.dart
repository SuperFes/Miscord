import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/about.dart';
import 'package:miscord/src/self_update.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/updates.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _url = 'https://github.com/SuperFes/Miscord/releases/download/v0.20.0';

Update _update({bool sums = true, String arch = 'x86_64'}) => Update(
  version: '0.20.0',
  page: 'https://github.com/SuperFes/Miscord/releases/tag/v0.20.0',
  notes: '',
  assets: {
    'Miscord-0.20.0-$arch.AppImage': '$_url/Miscord-0.20.0-$arch.AppImage',
    'Miscord-0.20.0-windows-x64.zip': '$_url/Miscord-0.20.0-windows-x64.zip',
    if (sums) 'SHA256SUMS': '$_url/SHA256SUMS',
    if (sums) 'SHA256SUMS.sig': '$_url/SHA256SUMS.sig',
  },
);

/// An AppImage running from a folder of its own, and a release whose new
/// one is [fresh].
({SelfUpdate self, File running, List<String> restarted}) _setUp(
  Directory dir, {
  List<int> fresh = const [1, 2, 3, 4],
  String? sum,
}) {
  final running = File('${dir.path}/Miscord.AppImage')..writeAsBytesSync([9, 9]);
  final restarted = <String>[];
  final self = SelfUpdate(
    signed: (sums, signature) => true,
    appImage: running.path,
    arch: 'x86_64',
    fetch: (url) async => '${sum ?? sha256.convert(fresh)}  Miscord-0.20.0-x86_64.AppImage\nabc  other.apk\n',
    download: (url, sink, progress, cancel) async {
      sink.add(fresh.sublist(0, 2));
      progress(2, fresh.length);
      sink.add(fresh.sublist(2));
      progress(fresh.length, fresh.length);
    },
    restarter: (path) async => restarted.add(path),
    renamed: (_) async => fail('named Miscord.AppImage, it keeps its name'),
  );
  return (self: self, running: running, restarted: restarted);
}

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('self-update'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('a checksum is found by name in the release\'s listing', () {
    const sums = 'aa11  Miscord-0.20.0-x86_64.AppImage\nBB22 *Miscord-0.20.0-aarch64.AppImage\n';
    expect(expectedSum(sums, 'Miscord-0.20.0-x86_64.AppImage'), 'aa11');
    expect(expectedSum(sums, 'Miscord-0.20.0-aarch64.AppImage'), 'bb22');
    expect(expectedSum(sums, 'Miscord-0.20.0-windows-x64.zip'), isNull);
  });

  test('the new AppImage starts without the old one\'s paths', () {
    final env = cleanEnvironment({
      'APPDIR': '/tmp/.mount_Miscabc',
      'APPIMAGE': '/home/me/Miscord.AppImage',
      'OWD': '/home/me',
      'HOME': '/home/me',
      'XDG_DATA_DIRS': '/tmp/.mount_Miscabc/usr/share:/usr/share',
      'GTK_PATH': '/tmp/.mount_Miscabc/usr/lib/gtk-3.0',
    });
    expect(env, {'HOME': '/home/me', 'XDG_DATA_DIRS': '/usr/share'});
  });

  test('only an AppImage with a file for this machine updates itself', () {
    expect(SelfUpdate(appImage: '/a/Miscord.AppImage', arch: 'x86_64').canUpdate(_update()), isTrue);
    expect(SelfUpdate(appImage: '/a/Miscord.AppImage', arch: 'aarch64').canUpdate(_update()), isFalse);
    expect(SelfUpdate(appImage: null, arch: 'x86_64').canUpdate(_update()), isFalse, reason: 'Windows, a package');
  });

  test('the new AppImage replaces the running one, runnable, and a restart opens it', () async {
    final (:self, :running, :restarted) = _setUp(dir);
    final seen = <SelfUpdateState>[];
    self.addListener(() => seen.add(self.state));
    await self.start(_update());
    expect(self.state, isA<SelfUpdateReady>());
    expect(running.readAsBytesSync(), [1, 2, 3, 4]);
    expect(running.statSync().modeString(), 'rwxr-xr-x');
    expect(dir.listSync(), hasLength(1), reason: 'no download left beside it');
    expect(
      [
        for (final s in seen)
          if (s is SelfUpdateDownloading) s.progress,
      ],
      [null, 0.5, 1.0],
    );

    var quit = false;
    await self.restart(quit: () async => quit = true);
    expect(restarted, [running.path]);
    expect(quit, isTrue);
  });

  test('pressing Update again once it\'s downloaded doesn\'t fetch it again', () async {
    var downloads = 0;
    final running = File('${dir.path}/Miscord.AppImage')..writeAsBytesSync([9, 9]);
    final self = SelfUpdate(
      signed: (sums, signature) => true,
      appImage: running.path,
      arch: 'x86_64',
      fetch: (url) async => '${sha256.convert([1, 2])}  Miscord-0.20.0-x86_64.AppImage\n',
      download: (url, sink, progress, cancel) async {
        downloads++;
        sink.add([1, 2]);
      },
      restarter: (_) async {},
    );
    await self.start(_update());
    await self.start(_update());
    expect(downloads, 1);
    expect(self.state, isA<SelfUpdateReady>());
  });

  test('one named as a release takes the new release\'s name, and a restart opens that', () async {
    final old = File('${dir.path}/Miscord-0.19.0-x86_64.AppImage')..writeAsBytesSync([9, 9]);
    final restarted = <String>[];
    final renamed = <String>[];
    final self = SelfUpdate(
      signed: (sums, signature) => true,
      appImage: old.path,
      arch: 'x86_64',
      fetch: (url) async => '${sha256.convert([1, 2])}  Miscord-0.20.0-x86_64.AppImage\n',
      download: (url, sink, progress, cancel) async => sink.add([1, 2]),
      restarter: (path) async => restarted.add(path),
      renamed: (path) async => renamed.add(path),
    );
    await self.start(_update());
    expect(self.state, isA<SelfUpdateReady>());
    final fresh = File('${dir.path}/Miscord-0.20.0-x86_64.AppImage');
    expect(fresh.readAsBytesSync(), [1, 2]);
    expect(old.existsSync(), isFalse, reason: 'the old one goes');
    expect(renamed, [fresh.path], reason: 'the menu entry follows it');
    expect(dir.listSync(), hasLength(1));
    await self.restart(quit: () async {});
    expect(restarted, [fresh.path]);
  });

  test('installed on Windows: the new installer, checked, runs quietly on restart', () async {
    final fresh = [5, 6, 7, 8];
    final ran = <String>[];
    var quit = 0;
    final self = SelfUpdate(
      signed: (sums, signature) => true,
      appImage: null,
      windowsApp: r'C:\Users\sam\AppData\Local\Programs\Miscord',
      fetch: (url) async => '${sha256.convert(fresh)}  Miscord-0.20.0-windows-x64-setup.exe\n',
      download: (url, sink, progress, cancel) async {
        expect(url.path, endsWith('/Miscord-0.20.0-windows-x64-setup.exe'));
        sink.add(fresh);
      },
      installer: (setup) async => ran.add(setup),
    );
    final update = Update(
      version: '0.20.0',
      page: '',
      notes: '',
      assets: {
        'Miscord-0.20.0-windows-x64-setup.exe': '$_url/Miscord-0.20.0-windows-x64-setup.exe',
        'SHA256SUMS': '$_url/SHA256SUMS',
        'SHA256SUMS.sig': '$_url/SHA256SUMS.sig',
      },
    );
    expect(self.canUpdate(update), isTrue);
    expect(self.canUpdate(_update()), isFalse, reason: 'the zip alone is downloaded by hand');
    await self.start(update);
    expect(self.state, isA<SelfUpdateReady>());
    await self.restart(quit: () async => quit++);
    expect(ran.single, endsWith('Miscord-0.20.0-windows-x64-setup.exe'));
    expect(File(ran.single).readAsBytesSync(), fresh);
    expect(quit, 1);
    File(ran.single).deleteSync();
  });

  test('on Sailfish OS: the new RPM, checked, goes to Downloads and is handed to the installer', () async {
    final fresh = [3, 1, 4, 1];
    final opened = <String>[];
    var quit = 0;
    final downloads = '${dir.path}/Downloads';
    final self = SelfUpdate(
      signed: (sums, signature) => true,
      appImage: null,
      windowsApp: null,
      sailfishDownloads: downloads,
      fetch: (url) async => '${sha256.convert(fresh)}  Miscord-0.20.0-sailfish-aarch64.rpm\n',
      download: (url, sink, progress, cancel) async {
        expect(url.path, endsWith('/Miscord-0.20.0-sailfish-aarch64.rpm'));
        sink.add(fresh);
      },
      installer: (rpm) async => opened.add(rpm),
    );
    final update = Update(
      version: '0.20.0',
      page: '',
      notes: '',
      assets: {
        'Miscord-0.20.0-sailfish-aarch64.rpm': '$_url/Miscord-0.20.0-sailfish-aarch64.rpm',
        'SHA256SUMS': '$_url/SHA256SUMS',
        'SHA256SUMS.sig': '$_url/SHA256SUMS.sig',
      },
    );
    expect(self.installs, isTrue);
    expect(self.canUpdate(update), isTrue);
    expect(self.canUpdate(_update()), isFalse, reason: 'a release without an RPM is downloaded by hand');
    await self.start(update);
    expect(self.state, isA<SelfUpdateReady>());
    await self.restart(quit: () async => quit++);
    expect(opened.single, '$downloads/Miscord-0.20.0-sailfish-aarch64.rpm');
    expect(File(opened.single).readAsBytesSync(), fresh);
    expect(Directory(downloads).listSync().map((f) => f.path), [opened.single], reason: 'nothing left half done');
    expect(quit, 0, reason: "the installer's own step closes Miscord, once it's installed");
  });

  test('an AppImage keeps a name of its own', () {
    expect(placeFor('/a/Miscord.AppImage', 'Miscord-0.20.0-x86_64.AppImage'), '/a/Miscord.AppImage');
    expect(placeFor('/a/chat-0.1.AppImage', 'Miscord-0.20.0-x86_64.AppImage'), '/a/chat-0.1.AppImage');
    expect(
      placeFor('/a/Miscord-0.19.0-x86_64.AppImage', 'Miscord-0.20.0-x86_64.AppImage'),
      '/a/Miscord-0.20.0-x86_64.AppImage',
    );
    expect(
      placeFor('/a/Miscord-0.19.0-x86_64-profile.AppImage', 'Miscord-0.20.0-x86_64-profile.AppImage'),
      '/a/Miscord-0.20.0-x86_64-profile.AppImage',
    );
    expect(
      placeFor('/a/Miscord-0.20.0-rc1-aarch64.AppImage', 'Miscord-0.20.0-aarch64.AppImage'),
      '/a/Miscord-0.20.0-aarch64.AppImage',
    );
  });

  group('signed', () {
    SelfUpdate make(File running, {required Signed signed, required List<String> fetched}) => SelfUpdate(
      appImage: running.path,
      arch: 'x86_64',
      fetch: (url) async {
        fetched.add(url.pathSegments.last);
        return url.path.endsWith('.sig')
            ? 'c2lnbmF0dXJl\n'
            : '${sha256.convert(const [1, 2, 3, 4])}  Miscord-0.20.0-x86_64.AppImage\n';
      },
      download: (url, sink, progress, cancel) async => sink.add(const [1, 2, 3, 4]),
      signed: signed,
      restarter: (_) async {},
      renamed: (_) async {},
    );

    test('the checksums are checked against the release\'s signature first', () async {
      final running = File('${dir.path}/Miscord.AppImage')..writeAsBytesSync([9, 9]);
      final seen = <(String, String)>[];
      final fetched = <String>[];
      final self = make(
        running,
        fetched: fetched,
        signed: (sums, signature) {
          seen.add((sums, signature));
          return true;
        },
      );
      await self.start(_update());
      expect(self.state, isA<SelfUpdateReady>());
      expect(fetched, ['SHA256SUMS', 'SHA256SUMS.sig']);
      expect(seen.single.$1, contains('Miscord-0.20.0-x86_64.AppImage'));
      expect(seen.single.$2, 'c2lnbmF0dXJl\n');
    });

    test('a release whose signature isn\'t ours isn\'t put in place', () async {
      final running = File('${dir.path}/Miscord.AppImage')..writeAsBytesSync([9, 9]);
      final self = make(running, fetched: [], signed: (sums, signature) => false);
      await self.start(_update());
      expect(self.state, isA<SelfUpdateFailed>());
      expect(running.readAsBytesSync(), [9, 9]);
    });

    test('nor is one without a signature', () async {
      final running = File('${dir.path}/Miscord.AppImage')..writeAsBytesSync([9, 9]);
      final u = _update();
      final self = make(running, fetched: [], signed: (sums, signature) => fail('nothing to check'));
      await self.start(
        Update(version: u.version, page: u.page, notes: u.notes, assets: {...u.assets}..remove('SHA256SUMS.sig')),
      );
      expect(self.state, isA<SelfUpdateFailed>());
      expect(running.readAsBytesSync(), [9, 9]);
    });
  });

  group('by its pieces', () {
    Update withPieces() {
      final u = _update();
      return Update(
        version: u.version,
        page: u.page,
        notes: u.notes,
        assets: {...u.assets, 'Miscord-0.20.0-x86_64.AppImage.zsync': '$_url/Miscord-0.20.0-x86_64.AppImage.zsync'},
      );
    }

    SelfUpdate make(File running, List<int> fresh, {required Pieces pieces, required List<String> whole}) => SelfUpdate(
      appImage: running.path,
      arch: 'x86_64',
      fetch: (url) async => '${sha256.convert(fresh)}  Miscord-0.20.0-x86_64.AppImage\n',
      download: (url, sink, progress, cancel) async {
        whole.add(url.toString());
        sink.add(fresh);
      },
      pieces: pieces,
      signed: (sums, signature) => true,
      restarter: (_) async {},
      renamed: (_) async {},
    );

    test('the running AppImage gives what it has, only the rest is downloaded', () async {
      final running = File('${dir.path}/Miscord.AppImage')..writeAsBytesSync([9, 9]);
      const fresh = [1, 2, 3, 4];
      final whole = <String>[];
      final asked = <(String, String)>[];
      final self = make(
        running,
        fresh,
        whole: whole,
        pieces: (control, seed, out, progress, cancel) async {
          asked.add((control.toString(), seed));
          progress(1, 2);
          File(out).writeAsBytesSync(fresh);
          progress(2, 2);
        },
      );
      await self.start(withPieces());
      expect(self.state, isA<SelfUpdateReady>());
      expect(asked, [('$_url/Miscord-0.20.0-x86_64.AppImage.zsync', running.resolveSymbolicLinksSync())]);
      expect(whole, isEmpty);
      expect(running.readAsBytesSync(), fresh);
    });

    test('when pieces fail, it\'s downloaded whole', () async {
      final running = File('${dir.path}/Miscord.AppImage')..writeAsBytesSync([9, 9]);
      const fresh = [1, 2, 3, 4];
      final whole = <String>[];
      final self = make(
        running,
        fresh,
        whole: whole,
        pieces: (control, seed, out, progress, cancel) async {
          File(out).writeAsBytesSync([7]);
          throw Exception('no ranges');
        },
      );
      await self.start(withPieces());
      expect(self.state, isA<SelfUpdateReady>());
      expect(whole, ['$_url/Miscord-0.20.0-x86_64.AppImage']);
      expect(running.readAsBytesSync(), fresh);
    });

    test('what pieces put together is still checked against the release\'s checksum', () async {
      final running = File('${dir.path}/Miscord.AppImage')..writeAsBytesSync([9, 9]);
      final self = make(
        running,
        const [1, 2, 3, 4],
        whole: [],
        pieces: (control, seed, out, progress, cancel) async => File(out).writeAsBytesSync([6, 6, 6]),
      );
      await self.start(withPieces());
      expect(self.state, isA<SelfUpdateFailed>());
      expect(running.readAsBytesSync(), [9, 9]);
    });

    test('without a piece list, pieces aren\'t tried', () async {
      final running = File('${dir.path}/Miscord.AppImage')..writeAsBytesSync([9, 9]);
      final whole = <String>[];
      final self = make(
        running,
        const [1, 2, 3, 4],
        whole: whole,
        pieces: (control, seed, out, progress, cancel) async => fail('no .zsync in the release'),
      );
      await self.start(_update());
      expect(self.state, isA<SelfUpdateReady>());
      expect(whole, hasLength(1));
    });
  });

  test('a download that doesn\'t match its checksum is thrown away', () async {
    final (:self, :running, :restarted) = _setUp(dir, sum: 'deadbeef');
    await self.start(_update());
    expect(self.state, isA<SelfUpdateFailed>());
    expect((self.state as SelfUpdateFailed).reason, contains('checksum'));
    expect(running.readAsBytesSync(), [9, 9], reason: 'the running one is left alone');
    expect(dir.listSync(), hasLength(1));
    await self.restart(quit: () async => fail('nothing to restart into'));
    expect(restarted, isEmpty);
  });

  test('a release without checksums isn\'t put in place', () async {
    final (:self, :running, restarted: _) = _setUp(dir);
    await self.start(_update(sums: false));
    expect(self.state, isA<SelfUpdateFailed>());
    expect(running.readAsBytesSync(), [9, 9]);
  });

  test('the release\'s files come with an update, and are kept with it', () async {
    final body = jsonEncode([
      {
        'tag_name': 'v0.20.0',
        'html_url': 'https://github.com/SuperFes/Miscord/releases/tag/v0.20.0',
        'body': '',
        'assets': [
          {'name': 'SHA256SUMS', 'browser_download_url': '$_url/SHA256SUMS'},
        ],
      },
    ]);
    SharedPreferences.setMockInitialValues({});
    const current = AppVersion(version: '0.19.0', build: '1', platform: 'Linux x64');
    final update = await UpdateCheck(fetch: (_) async => body).check(current, now: true);
    expect(update!.assets, {'SHA256SUMS': '$_url/SHA256SUMS'});
    expect(Update.fromJson(jsonDecode(jsonEncode(update.toJson())) as Map<String, Object?>).assets, update.assets);
  });

  testWidgets('the banner updates in place: Update, how far it\'s got, then Restart', (tester) async {
    late SelfUpdate self;
    late File running;
    await tester.runAsync(() async {
      (:self, :running, restarted: _) = _setUp(dir);
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: UpdateBanner(update: _update(), onDismiss: () {}, self: self),
        ),
      ),
    );
    expect(find.text('Update'), findsOneWidget);
    expect(find.text('Download'), findsNothing);
    await tester.runAsync(() => self.start(_update()));
    await tester.pump();
    expect(find.text('Restart to update'), findsOneWidget);
    expect(running.existsSync(), isTrue);
  });
}
