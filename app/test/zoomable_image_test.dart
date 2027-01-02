import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:miscord/src/copy_picture.dart';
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

  Future<void> open(
    WidgetTester tester, {
    TargetPlatform platform = TargetPlatform.android,
    List<GalleryItem>? items,
    GalleryActions? actions,
  }) async {
    final cache = MediaCache(_Pictures(png));
    await tester.pumpWidget(
      MediaScope(
        cache: cache,
        child: MaterialApp(
          theme: buildTheme(Brightness.dark).copyWith(platform: platform),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showMediaGallery(context, items ?? [_item('a'), _item('b')], 0, actions: actions),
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

  testWidgets('+ and − zoom about the middle, 0 fits it again, R turns it', (tester) async {
    await open(tester, platform: TargetPlatform.linux);
    await tester.sendKeyEvent(LogicalKeyboardKey.minus);
    await tester.pump();
    expect(scale(tester), 1, reason: 'no smaller than fitting');
    await tester.sendKeyEvent(LogicalKeyboardKey.equal);
    await tester.sendKeyEvent(LogicalKeyboardKey.equal);
    await tester.pump();
    expect(scale(tester), closeTo(2.25, 0.001));
    await tester.sendKeyEvent(LogicalKeyboardKey.digit0);
    await tester.pump();
    expect(scale(tester), 1);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pump();
    expect(tester.widget<RotatedBox>(find.byType(RotatedBox).first).quarterTurns, 1);
  });

  testWidgets('who sent it and when; tapped, the viewer closes and the channel goes to it', (tester) async {
    final shown = <String>[];
    final item = GalleryItem(
      sourceJson: '"mxc://x/a"',
      filename: 'a.jpg',
      eventId: r'$a',
      sender: 'Sam',
      sentAt: BigInt.from(DateTime(2027, 1, 2, 10, 30).millisecondsSinceEpoch),
      alt: 'A blue square',
    );
    await open(
      tester,
      platform: TargetPlatform.linux,
      items: [item],
      actions: GalleryActions(showMessage: shown.add),
    );
    final sentBy = tester.widget<Text>(find.byKey(const ValueKey('gallery sent by'))).data!;
    expect(sentBy, startsWith('Sam · '));
    expect(find.text('A blue square'), findsOneWidget);
    expect(find.byKey(const ValueKey('gallery remix')), findsNothing, reason: 'no remixing offered here');
    await tester.tap(find.byKey(const ValueKey('gallery sent by')));
    await tester.pumpAndSettle();
    expect(shown, [r'$a']);
    expect(find.byType(ZoomableImage), findsNothing);
  });

  testWidgets('Remix is offered for a sent picture where the channel takes one', (tester) async {
    await open(
      tester,
      platform: TargetPlatform.linux,
      items: [GalleryItem(sourceJson: '"mxc://x/a"', filename: 'a.jpg', eventId: r'$a')],
      actions: GalleryActions(remix: (_, _) {}),
    );
    expect(find.byKey(const ValueKey('gallery remix')), findsOneWidget);
  });

  testWidgets('Copy picture puts the picture shown on the clipboard as a PNG', (tester) async {
    final copied = <Uint8List>[];
    pictureCopier = (png) async {
      copied.add(png);
      return true;
    };
    addTearDown(() => pictureCopier = (_) async => false);
    await open(tester, platform: TargetPlatform.linux);
    await tester.tap(find.byTooltip('Copy picture'));
    for (var i = 0; i < 10 && copied.isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(copied, hasLength(1));
    expect(copied.single.sublist(1, 4), 'PNG'.codeUnits);
    await tester.pump();
    expect(find.text('Picture copied'), findsOneWidget);
  });
}
