import 'dart:async';
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/call_drawing.dart';
import 'package:miscord/src/rust/api/call_ink.dart';

class _Ink implements InkBackend {
  final heard = StreamController<InkHeard>.broadcast(sync: true);
  final sent = <(CallInk, String?)>[];
  final pictures = <(String, int, String?)>[];

  @override
  Future<void> send(CallInk ink, {String? to}) async => sent.add((ink, to));

  @override
  Future<void> sendPicture(String id, Uint8List bytes, {String? to}) async => pictures.add((id, bytes.length, to));

  @override
  Stream<InkHeard> watch() => heard.stream;

  @override
  String? identity() => '@me:example.org:PHONE';
}

const me = '@me:example.org:PHONE';
const ann = '@ann:example.org:LAPTOP';
const bob = '@bob:example.org:DESK';

CallInk stroke(String on, int id, List<double> points, {bool end = false, String? by}) => CallInk.stroke(
  surface: on,
  id: id,
  color: 0xFFFF0000,
  width: 0.004,
  points: Float32List.fromList(points),
  end: end,
  by: by,
);

void main() {
  test('a line over a screen goes to the others as it is drawn, then fades', () {
    fakeAsync((async) {
      final backend = _Ink();
      final drawing = CallDrawing(backend, clock: () => async.getClock(DateTime(2026)).now());
      final screen = CallDrawing.screenOf(ann);
      drawing.setPen(true);
      drawing.start(screen, const Offset(0.1, 0.1));
      drawing.extend(const Offset(0.2, 0.2));
      drawing.extend(const Offset(0.2, 0.2001)); // Too close to count.
      async.elapse(const Duration(milliseconds: 45));
      expect(backend.sent, hasLength(1), reason: 'points go in batches as it is drawn');
      final (first, _) = backend.sent.single;
      expect((first as CallInk_Stroke).points, [
        closeTo(0.1, 1e-6),
        closeTo(0.1, 1e-6),
        closeTo(0.2, 1e-6),
        closeTo(0.2, 1e-6),
      ]);
      expect(first.end, isFalse);
      drawing.extend(const Offset(1.5, 0.3)); // Off the edge: kept to it.
      drawing.finish();
      final (last, _) = backend.sent.last;
      expect((last as CallInk_Stroke).end, isTrue);
      expect(last.points, [1.0, closeTo(0.3, 1e-6)]);
      expect(last.id, first.id);

      final line = drawing.strokes(screen).single;
      expect(drawing.opacity(screen, line), 1);
      async.elapse(const Duration(milliseconds: 2500));
      expect(drawing.opacity(screen, line), closeTo(0.5, 0.06));
      async.elapse(const Duration(seconds: 1));
      expect(drawing.strokes(screen), isEmpty, reason: 'gone once faded');
      drawing.dispose();
    });
  });

  test("others' lines come in pieces, and boards keep theirs", () {
    fakeAsync((async) {
      final backend = _Ink();
      final drawing = CallDrawing(backend, clock: () => async.getClock(DateTime(2026)).now());
      final board = CallDrawing.boardOf(ann);
      backend.heard.add(
        const InkHeard.ink(
          from: ann,
          ink: CallInk.board(open: true, background: BoardBackground.color(argb: 0xFFFFFFFF)),
        ),
      );
      expect(drawing.boards.single.owner, ann);
      expect(drawing.boards.single.color, const Color(0xFFFFFFFF));
      backend.heard.add(InkHeard.ink(from: bob, ink: stroke(board, 1, [0.1, 0.1])));
      backend.heard.add(InkHeard.ink(from: bob, ink: stroke(board, 1, [0.2, 0.2], end: true)));
      final line = drawing.strokes(board).single;
      expect(line.author, bob);
      expect(line.points, hasLength(2));
      expect(line.points.last.dx, closeTo(0.2, 1e-6));
      async.elapse(const Duration(seconds: 10));
      expect(drawing.strokes(board), hasLength(1), reason: "a board's lines stay");

      // Only the board's owner passes on someone else's line, and only on it.
      backend.heard.add(
        InkHeard.ink(
          from: bob,
          ink: stroke(board, 2, [0.5, 0.5], by: ann),
        ),
      );
      expect(drawing.strokes(board).last.author, bob);
      backend.heard.add(
        InkHeard.ink(
          from: ann,
          ink: stroke(board, 9, [0.5, 0.5], by: bob),
        ),
      );
      expect(drawing.strokes(board).last.author, bob);
      expect(drawing.strokes(board).last.id, 9);

      // Bob clears his; Ann clears her board for everyone.
      backend.heard.add(
        InkHeard.ink(
          from: bob,
          ink: CallInk.clear(surface: board),
        ),
      );
      expect(drawing.strokes(board), isEmpty);
      backend.heard.add(InkHeard.ink(from: bob, ink: stroke(board, 3, [0.5, 0.5])));
      backend.heard.add(
        InkHeard.ink(
          from: ann,
          ink: CallInk.clear(surface: board),
        ),
      );
      expect(drawing.strokes(board), isEmpty);

      // Where someone points, until they stop or go.
      backend.heard.add(
        InkHeard.ink(
          from: bob,
          ink: CallInk.pointer(surface: board, x: 0.4, y: 0.6),
        ),
      );
      expect(drawing.pointers(board), {bob: const Offset(0.4, 0.6)});
      backend.heard.add(const InkHeard.left(identity: bob));
      expect(drawing.pointers(board), isEmpty);

      // Closed, or its owner gone: the board goes.
      backend.heard.add(const InkHeard.ink(from: ann, ink: CallInk.board(open: false)));
      expect(drawing.boards, isEmpty);
      drawing.dispose();
    });
  });

  test("a board's picture shows once it comes, and only the one it says", () {
    final backend = _Ink();
    final drawing = CallDrawing(backend);
    backend.heard.add(
      const InkHeard.ink(
        from: ann,
        ink: CallInk.board(open: true, background: BoardBackground.picture(id: 'p2')),
      ),
    );
    expect(drawing.boards.single.picture, isNull);
    backend.heard.add(InkHeard.picture(from: ann, id: 'p1', bytes: Uint8List(3)));
    backend.heard.add(InkHeard.picture(from: bob, id: 'p2', bytes: Uint8List(4)));
    expect(drawing.boards.single.picture, isNull);
    backend.heard.add(InkHeard.picture(from: ann, id: 'p2', bytes: Uint8List(5)));
    expect(drawing.boards.single.picture, hasLength(5));
    drawing.dispose();
  });

  test('whoever comes into the call is shown our board as it is', () async {
    final backend = _Ink();
    final drawing = CallDrawing(backend);
    await drawing.openBoard(picture: Uint8List(10));
    expect(drawing.boardOpen, isTrue);
    expect(backend.pictures.single.$3, isNull, reason: 'the picture to everyone');
    final id = backend.pictures.single.$1;
    final (open, _) = backend.sent.single;
    expect((open as CallInk_Board).background, BoardBackground.picture(id: id));

    final board = CallDrawing.boardOf(me);
    drawing.setPen(true);
    drawing.start(board, const Offset(0.1, 0.1));
    drawing.extend(const Offset(0.3, 0.3));
    drawing.finish();
    backend.heard.add(InkHeard.ink(from: bob, ink: stroke(board, 4, [0.6, 0.6], end: true)));
    backend.sent.clear();
    backend.pictures.clear();

    backend.heard.add(const InkHeard.joined(identity: ann));
    await pumpEventQueue();
    expect(backend.pictures, [(id, 10, ann)]);
    expect(backend.sent.every((s) => s.$2 == ann), isTrue, reason: 'to them alone');
    expect(backend.sent.first.$1, isA<CallInk_Board>());
    final lines = [for (final (ink, _) in backend.sent.skip(1)) ink as CallInk_Stroke];
    expect([for (final l in lines) l.by], [me, bob]);
    expect([for (final l in lines) l.end], [true, true]);

    await drawing.closeBoard();
    expect(backend.sent.last.$1, const CallInk.board(open: false));
    expect(drawing.boards, isEmpty);
    backend.sent.clear();
    backend.heard.add(const InkHeard.joined(identity: bob));
    await pumpEventQueue();
    expect(backend.sent, isEmpty, reason: 'no board, nothing to show');
    drawing.dispose();
  });
}
