import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/app_icon.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory root;
  late LinuxAppIcon icons;
  late File local;
  const installed =
      '[Desktop Entry]\nType=Application\nName=Miscord\nExec=miscord\nIcon=app.miscord.miscord\n'
      '\n[Desktop Action New]\nName=New\nIcon=other\n';

  setUp(() {
    root = Directory.systemTemp.createTempSync('miscord-icon');
    final bundle = Directory('${root.path}/bundle/data/icons')..createSync(recursive: true);
    for (final icon in AppIcon.values) {
      File('${bundle.path}/${icon.file}').writeAsBytesSync([1, 2, 3]);
    }
    Directory('${root.path}/system/applications').createSync(recursive: true);
    File('${root.path}/system/applications/${LinuxAppIcon.desktopId}').writeAsStringSync(installed);
    icons = LinuxAppIcon(
      environment: {
        'XDG_DATA_HOME': '${root.path}/home',
        'XDG_DATA_DIRS': '${root.path}/system',
        'PATH': Platform.environment['PATH'] ?? '',
      },
      executable: '${root.path}/bundle/miscord',
    );
    local = File('${root.path}/home/applications/${LinuxAppIcon.desktopId}');
  });

  tearDown(() => root.deleteSync(recursive: true));

  test('picking an icon writes a local .desktop that uses a copy of it, and the default removes it', () async {
    expect(await icons.current(), AppIcon.standard);
    await icons.set(AppIcon.ink);
    final written = local.readAsStringSync();
    final copy = '${root.path}/home/miscord/icons/ink.png';
    expect(written, contains('Icon=$copy\n'));
    expect(written, contains('Exec=miscord'));
    expect(written, contains('Icon=other'), reason: 'other groups keep their icons');
    expect(File(copy).existsSync(), isTrue);
    expect(await icons.current(), AppIcon.ink);

    await icons.set(AppIcon.snow);
    expect(await icons.current(), AppIcon.snow);
    expect('\n${local.readAsStringSync()}'.split('\nX-Miscord-Icon=').length, 2, reason: 'marked once');

    await icons.set(AppIcon.standard);
    expect(local.existsSync(), isFalse);
    expect(Directory('${root.path}/home/miscord/icons').existsSync(), isFalse);
  });

  test('a .desktop file of the user\'s own keeps everything but the icon, which comes back', () async {
    local.parent.createSync(recursive: true);
    const theirs = '[Desktop Entry]\nName=My Miscord\nExec=miscord --flag\nIcon=/home/me/mine.png\n';
    local.writeAsStringSync(theirs);
    expect(await icons.current(), AppIcon.standard);
    await icons.set(AppIcon.wax);
    expect(local.readAsStringSync(), contains('Exec=miscord --flag'));
    await icons.set(AppIcon.bumps);
    await icons.set(AppIcon.standard);
    expect(local.readAsStringSync(), theirs);
  });

  group('the Dock and Windows', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const mac = MethodChannel('miscord/appIcon');
    const windows = MethodChannel('miscord/window');
    late List<MethodCall> calls;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      calls = [];
      for (final channel in [mac, windows]) {
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return null;
        });
      }
    });
    tearDown(() {
      for (final channel in [mac, windows]) {
        messenger.setMockMethodCallHandler(channel, null);
      }
    });

    test('macOS gets the picture for the Dock, kept and given again at start; the default clears it', () async {
      final setter = PictureAppIcon(isMac: true);
      expect(await setter.current(), AppIcon.standard);
      await setter.set(AppIcon.snow);
      expect(calls.single.method, 'setDockIcon');
      final png = calls.single.arguments as Uint8List;
      expect(png.sublist(1, 4), 'PNG'.codeUnits);
      expect(await setter.current(), AppIcon.snow);

      calls.clear();
      await PictureAppIcon(isMac: true).restore();
      expect(calls.single.arguments, png);

      calls.clear();
      await setter.set(AppIcon.standard);
      expect(calls.single.arguments, isNull);
      expect(await setter.current(), AppIcon.standard);
      calls.clear();
      await PictureAppIcon(isMac: true).restore();
      expect(calls, isEmpty);
    });

    test('Windows gets the picture and its name, for the window and the shortcuts', () async {
      final setter = PictureAppIcon(isMac: false);
      await setter.set(AppIcon.wax);
      expect(calls.single.method, 'setAppIcon');
      final args = calls.single.arguments as Map;
      expect(args['id'], 'wax');
      expect((args['png'] as Uint8List).length, greaterThan(1000));
      calls.clear();
      await setter.set(AppIcon.standard);
      expect((calls.single.arguments as Map)['png'], isNull);
    });
  });
}
