import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/sailfish.dart';

void main() {
  fontTests();
  test('the notch becomes top padding in logical pixels, never less than there was', () {
    const data = MediaQueryData(devicePixelRatio: 2.5, padding: EdgeInsets.only(bottom: 4));
    final kept = withSailfishCutout(data, cutoutBottom: 100);
    expect(kept.padding, const EdgeInsets.only(top: 40, bottom: 4));
    expect(kept.viewPadding.top, 40);
    expect(withSailfishCutout(data, cutoutBottom: 0), same(data));
    const more = MediaQueryData(devicePixelRatio: 2.5, padding: EdgeInsets.only(top: 60));
    expect(withSailfishCutout(more, cutoutBottom: 100), same(more));
  });

  test("a remote action's argument is a QString QVariant as QDataStream writes it", () {
    // QDataStream << QVariant(QString("hé")) in Qt 5.
    expect(base64.decode(qVariantString('hé')), [0, 0, 0, 10, 0, 0, 0, 0, 4, 0, 0x68, 0, 0xe9]);
    expect(base64.decode(qVariantString('')), [0, 0, 0, 10, 0, 0, 0, 0, 0]);
  });

  test("the tile names DMs with unreads, then rooms with mentions, muted DMs left out", () {
    Unread unread(int n, int h) => Unread(notifications: BigInt.from(n), highlights: BigInt.from(h), hasUnread: n > 0);
    RoomSummary room(String name, Unread u, {bool muted = false}) => RoomSummary(
      roomId: '!$name',
      name: name,
      unread: u,
      notify: muted ? NotifyLevel.mute : NotifyLevel.all,
      pinned: false,
      memberCount: BigInt.two,
    );
    final list = ServerList(
      servers: const [],
      orphans: [room('lounge', unread(3, 0)), room('ops', unread(1, 1))],
      directMessages: [
        room('mira', unread(2, 0)),
        room('quiet', unread(5, 0), muted: true),
        room('read', unread(0, 0)),
      ],
      closedDirectMessages: const [],
      pinnedDms: const [],
      friends: const [],
      invites: const [],
      appChats: const [],
    );
    expect(coverLines(list), ['mira', 'ops']);
    expect(coverLines(list, max: 1), ['mira']);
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

class _Loader extends FontLoader {
  _Loader(super.family, this.loaded);
  final Map<String, int> loaded;
  int _added = 0;

  @override
  void addFont(Future<ByteData> bytes) => _added++;

  @override
  Future<void> load() async => loaded[family] = _added;
}

void fontTests() {
  test('the generic font names get the phone\'s fonts, those it has', () async {
    final root = Directory.systemTemp.createTempSync('fonts');
    addTearDown(() => root.deleteSync(recursive: true));
    for (final f in ['dejavu/DejaVuSansMono', 'dejavu/DejaVuSansMono-Bold', 'dejavu/DejaVuSerif']) {
      File('${root.path}/$f.ttf')
        ..createSync(recursive: true)
        ..writeAsBytesSync([0]);
    }
    final loaded = <String, int>{};
    await loadSailfishFonts(root: root.path, loader: (family) => _Loader(family, loaded));
    expect(loaded, {'monospace': 2, 'serif': 1}, reason: 'no Sail Sans Pro here, so sans-serif is left alone');
  });
}
