import 'dart:io';
import 'dart:ui' as ui;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/media.dart';
import 'package:miscord/src/rust/api/types.dart' show CodeCard, LinkPreview, PostCard, StreamSource;

/// Hands out the animated fixture for every thumbnail, noting what was asked.
class _GifMedia implements MediaLoader {
  final asked = <bool>[];

  @override
  Future<Uint8List> thumbnail(String mxc, int size, {bool animated = false}) async {
    asked.add(animated);
    return File('test/fixtures/animated.gif').readAsBytes();
  }

  @override
  Future<Uint8List> attachment(String sourceJson, int? maxSize) => throw UnimplementedError();

  @override
  Future<void> save(String sourceJson, String path, {void Function(int, int?)? onProgress}) =>
      throw UnimplementedError();

  @override
  Future<LinkPreview?> linkPreview(String url) async => null;

  @override
  Future<CodeCard?> codeCard(String url) async => null;

  @override
  Future<PostCard?> postCard(String url) async => null;

  @override
  Future<StreamSource?> stream(String sourceJson) async => null;
}

void main() {
  testWidgets('animated pictures rest on their first frame until played', (tester) async {
    final media = _GifMedia();
    final cache = MediaCache(media);
    final play = ValueNotifier(false);
    await tester.pumpWidget(
      MediaScope(
        cache: cache,
        child: ValueListenableBuilder(
          valueListenable: play,
          builder: (_, playing, _) => Playing(
            play: playing,
            child: const Center(
              child: SizedBox.square(
                dimension: 64,
                child: MxcImage(mxc: 'mxc://example.org/gif', size: 64, placeholder: SizedBox()),
              ),
            ),
          ),
        ),
      ),
    );
    // Decoding happens outside the fake clock.
    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150)));
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    ui.Image? frame() => tester.widget<RawImage>(find.byType(RawImage)).image;

    await settle();
    expect(media.asked, [true]);
    final first = frame();
    expect(first, isNotNull);
    await settle();
    expect(frame()!.isCloneOf(first!), isTrue, reason: 'still without Playing');

    play.value = true;
    await tester.pump();
    await settle();
    expect(frame()!.isCloneOf(first), isFalse, reason: 'moves while Playing');
  });

  testWidgets('hovering plays what is under the pointer', (tester) async {
    late bool playing;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: HoverPlay(
            child: SizedBox.square(
              dimension: 40,
              child: Builder(
                builder: (context) {
                  playing = Playing.of(context);
                  return const SizedBox();
                },
              ),
            ),
          ),
        ),
      ),
    );
    expect(playing, isFalse);
    final mouse = await tester.createGesture(kind: ui.PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(find.byType(HoverPlay)));
    await tester.pump();
    expect(playing, isTrue);
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(playing, isFalse);
  });

  testWidgets('a picture that has come in shows from the first frame, without its placeholder', (tester) async {
    final cache = MediaCache(_GifMedia());
    Widget avatar(Key key) => MediaScope(
      cache: cache,
      child: Center(
        child: MxcImage(key: key, mxc: 'mxc://example.org/me', size: 40, placeholder: const Text('A')),
      ),
    );
    // Shown already somewhere, such as the user panel.
    await tester.runAsync(
      () =>
          cache.thumbnail('mxc://example.org/me', MediaCache.bucket(40, tester.view.devicePixelRatio), animated: true),
    );

    // A new message's avatar: a fresh widget for the same picture.
    await tester.pumpWidget(Directionality(textDirection: TextDirection.ltr, child: avatar(const ValueKey(2))));
    expect(find.text('A'), findsNothing);
    expect(find.byType(Image), findsOneWidget);
  });
}
