import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/media.dart';
import 'package:miscord/src/theme.dart';
import 'package:miscord/src/timeline/media_gallery.dart';
import 'package:miscord/src/widgets/zoomable_image.dart';

/// Every attachment is the same 400×300 picture.
class _Pictures implements MediaLoader {
  _Pictures(this.png);

  final Uint8List png;

  @override
  Future<Uint8List> attachment(String sourceJson, int? maxSize) async => png;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<Uint8List> _png() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(const Rect.fromLTWH(0, 0, 400, 300), Paint()..color = const Color(0xff3366cc));
  final image = await recorder.endRecording().toImage(400, 300);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

GalleryItem _item(String id) => GalleryItem(sourceJson: '"mxc://x/$id"', filename: '$id.jpg');

void main() {
  late Uint8List png;
  setUpAll(() async => png = await _png());

  Future<void> open(WidgetTester tester, {TargetPlatform platform = TargetPlatform.android}) async {
    final cache = MediaCache(_Pictures(png));
    await tester.pumpWidget(
      MediaScope(
        cache: cache,
        child: MaterialApp(
          theme: buildTheme(Brightness.dark).copyWith(platform: platform),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showMediaGallery(context, [_item('a'), _item('b')], 0),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    // The picture's decoded off the test's clock.
    for (var i = 0; i < 5 && find.byType(ZoomableImage).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();
  }

  String position(WidgetTester tester) => tester.widget<Text>(find.byKey(const ValueKey('gallery position'))).data!;

  double scale(WidgetTester tester) => tester
      .widget<InteractiveViewer>(find.byType(InteractiveViewer).first)
      .transformationController!
      .value
      .getMaxScaleOnAxis();

  Future<void> doubleTap(WidgetTester tester, Finder f) async {
    await tester.tap(f);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('double-tapped in and out; zoomed in, a drag moves it, not to the next', (tester) async {
    await open(tester);
    expect(position(tester), '1 of 2');
    final picture = find.byType(Image).first;

    await doubleTap(tester, picture);
    expect(scale(tester), closeTo(ZoomableImage.doubleTapScale, 0.01));

    await tester.fling(find.byKey(const ValueKey('gallery pages')), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(position(tester), '1 of 2', reason: 'a drag zoomed in moves the picture');

    await doubleTap(tester, picture);
    expect(scale(tester), closeTo(1, 0.01));
    await tester.fling(find.byKey(const ValueKey('gallery pages')), const Offset(-300, 0), 1000);
    await tester.pumpAndSettle();
    expect(position(tester), '2 of 2');
  });

  testWidgets('a tap on the picture hides the name and buttons, another brings them back', (tester) async {
    await open(tester);
    double shown() => tester
        .widget<AnimatedOpacity>(find.ancestor(of: find.text('a.jpg'), matching: find.byType(AnimatedOpacity)))
        .opacity;
    expect(shown(), 1);
    await tester.tap(find.byType(Image).first);
    // A tap is a tap once it's not the start of a double one.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(shown(), 0);
    expect(find.text('a.jpg'), findsOneWidget, reason: 'still open');
    await tester.tap(find.byType(Image).first);
    // A tap is a tap once it's not the start of a double one.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(shown(), 1);
  });

  testWidgets('swiped down, it closes; a little way, it stays', (tester) async {
    await open(tester);
    await tester.drag(find.byType(Image).first, const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(find.text('a.jpg'), findsOneWidget);

    await tester.fling(find.byType(Image).first, const Offset(0, 300), 1500);
    await tester.pumpAndSettle();
    expect(find.text('a.jpg'), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('with a mouse, a drag down doesn\'t close it', (tester) async {
    await open(tester, platform: TargetPlatform.linux);
    await tester.fling(find.byType(Image).first, const Offset(0, 300), 1500);
    await tester.pumpAndSettle();
    expect(find.text('a.jpg'), findsOneWidget);
  });
}
