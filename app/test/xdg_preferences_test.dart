import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/xdg_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('miscord-prefs'));
  tearDown(() => dir.delete(recursive: true));

  test('settings are kept in the config file and read back', () async {
    final file = File('${dir.path}/config/settings.json');
    final store = XdgPreferences(file: file);
    await store.setValue('String', 'flutter.appearance.theme', 'nord');
    await store.setValue('StringList', 'flutter.list', ['a', 'b']);
    await store.setValue('Bool', 'flutter.on', true);
    final again = XdgPreferences(file: file);
    expect(await again.getAll(), {
      'flutter.appearance.theme': 'nord',
      'flutter.list': ['a', 'b'],
      'flutter.on': true,
    });
    await again.remove('flutter.on');
    expect(jsonDecode(await file.readAsString()), {
      'flutter.appearance.theme': 'nord',
      'flutter.list': ['a', 'b'],
    });
    expect(File('${file.path}.new').existsSync(), isFalse);
  });

  test('the old shared_preferences file is moved across once', () async {
    final legacy = File('${dir.path}/data/shared_preferences.json');
    await legacy.create(recursive: true);
    await legacy.writeAsString('{"flutter.appearance.shape": "clipped", "flutter.last": ["x"]}');
    final file = File('${dir.path}/config/settings.json');
    final store = XdgPreferences(file: file, legacy: legacy);
    expect(await store.getAll(), {
      'flutter.appearance.shape': 'clipped',
      'flutter.last': ['x'],
    });
    expect(legacy.existsSync(), isFalse);
    expect(file.existsSync(), isTrue);
  });

  test('a damaged file starts over', () async {
    final file = File('${dir.path}/settings.json');
    await file.writeAsString('{not json');
    expect(await XdgPreferences(file: file).getAll(), isEmpty);
  });

  test('SharedPreferences works on top of it', () async {
    final file = File('${dir.path}/settings.json');
    SharedPreferencesStorePlatform.instance = XdgPreferences(file: file);
    // ignore: invalid_use_of_visible_for_testing_member
    SharedPreferences.resetStatic();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('appearance.theme', 'dracula');
    expect(jsonDecode(await file.readAsString()), {'flutter.appearance.theme': 'dracula'});
  });
}
