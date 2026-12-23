import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/sailfish.dart';

void main() {
  test('the notch becomes top padding in logical pixels, never less than there was', () {
    const data = MediaQueryData(devicePixelRatio: 2.5, padding: EdgeInsets.only(bottom: 4));
    final kept = withSailfishCutout(data, cutoutBottom: 100);
    expect(kept.padding, const EdgeInsets.only(top: 40, bottom: 4));
    expect(kept.viewPadding.top, 40);
    expect(withSailfishCutout(data, cutoutBottom: 0), same(data));
    const more = MediaQueryData(devicePixelRatio: 2.5, padding: EdgeInsets.only(top: 60));
    expect(withSailfishCutout(more, cutoutBottom: 100), same(more));
  });

  test('the version comes from version.json in the bundle the runner names', () async {
    final dir = await Directory.systemTemp.createTemp('sailfish-bundle');
    addTearDown(() => dir.delete(recursive: true));
    await Directory('${dir.path}/flutter_assets').create();
    await File('${dir.path}/flutter_assets/version.json')
        .writeAsString('{"app_name":"miscord","version":"0.48.0","build_number":"4","package_name":"harbour-miscord"}');
    final info = await SailfishPackageInfo(bundleDir: dir.path).getAll();
    expect(
      (info.appName, info.version, info.buildNumber, info.packageName),
      ('miscord', '0.48.0', '4', 'harbour-miscord'),
    );
    final none = await SailfishPackageInfo(bundleDir: '${dir.path}/missing').getAll();
    expect(none.version, '');
  });

  test('secrets are kept in a file only this user can read, and come back', () async {
    final dir = await Directory.systemTemp.createTemp('sailfish-secrets');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/secrets.json');
    final store = SailfishSecrets(file: () async => file);
    await store.write(key: 'a', value: '1', options: const {});
    await store.write(key: 'b', value: '2', options: const {});
    await store.delete(key: 'b', options: const {});
    expect((await file.stat()).modeString(), 'rw-------');
    final again = SailfishSecrets(file: () async => file);
    expect(await again.read(key: 'a', options: const {}), '1');
    expect(await again.containsKey(key: 'b', options: const {}), isFalse);
    expect(await again.readAll(options: const {}), {'a': '1'});
  });
}
