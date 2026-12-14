import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/appearance.dart';
import 'package:miscord/src/channel_backgrounds.dart';
import 'package:miscord/src/picture_edit/editor.dart';
import 'package:miscord/src/rust/api/types.dart';
import 'package:miscord/src/theme.dart';

const _server = ChannelBackground(url: 'mxc://a/server', toneJson: '{"blur":0.3}');
const _own = ChannelBackground(url: 'mxc://a/own', toneJson: 'null');

void main() {
  setUp(channelBackgrounds.clear);

  test('your own goes over the server\'s, unless only yours or none are shown', () {
    const both = ChannelBackgrounds(own: _own, server: _server);
    const server = ChannelBackgrounds(server: _server);
    expect(shownBackground(both, ShownBackgrounds.all), _own);
    expect(shownBackground(server, ShownBackgrounds.all), _server);
    expect(shownBackground(server, ShownBackgrounds.mine), isNull);
    expect(shownBackground(both, ShownBackgrounds.mine), _own);
    expect(shownBackground(both, ShownBackgrounds.none), isNull);
  });

  test('toning reads from what was saved, nothing from what isn\'t', () {
    expect(backgroundTone(_server).blur, 0.3);
    expect(backgroundTone(_own).isNone, isTrue);
    expect(backgroundTone(const ChannelBackground(url: 'mxc://a/b', toneJson: '{oops')).isNone, isTrue);
  });

  testWidgets('a picture chosen goes up cropped, its toning saved beside it', (tester) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final rendered = <(int, int)>[];
    final before = pictureEncoder;
    addTearDown(() => pictureEncoder = before);
    pictureEncoder = (rgba, w, h) async {
      rendered.add((w, h));
      return (Uint8List.fromList([9]), 'jpg');
    };
    final uploaded = <String>[];
    final saved = <(String, bool, String?, String)>[];
    final calls = BackgroundCalls(
      load: (_) async => const ChannelBackgrounds(),
      set: (room, everyone, url, tone) async => saved.add((room, everyone, url, tone)),
      upload: (data, name) async {
        uploaded.add(name);
        return 'mxc://a/new';
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => editBackground(
              context,
              roomId: '!general',
              roomName: '#general',
              everyone: true,
              calls: calls,
              pickImage: () async => (File('test/fixtures/landscape.png').readAsBytesSync(), 'Hills.png'),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Background for everyone'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('background-choose')));
      for (var i = 0; i < 40 && find.text('Edit background').evaluate().isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tone'));
    await tester.pumpAndSettle();
    // The dim's only for backgrounds.
    await tester.scrollUntilVisible(find.text('Dim'), 60, scrollable: find.byType(Scrollable).last);
    expect(find.text('Dim'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tap(find.byKey(const ValueKey('picture-done')));
      for (var i = 0; i < 40 && saved.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
      }
    });
    await tester.pumpAndSettle();
    expect(rendered.single, (800, 450));
    expect(uploaded, ['Hills.jpg']);
    expect(saved.single.$1, '!general');
    expect(saved.single.$2, isTrue);
    expect(saved.single.$3, 'mxc://a/new');
    expect(jsonDecode(saved.single.$4), isA<Map>());
    expect(channelBackgrounds['!general']!.server!.url, 'mxc://a/new');
    // Shown at once, with a way to tone it or take it off.
    expect(find.text('Remove'), findsOneWidget);
    expect(find.text('Change picture'), findsOneWidget);
  });
}
