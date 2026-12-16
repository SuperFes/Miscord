import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'rust/api/call_ink.dart';
import 'rust/api/client.dart';

/// What [CallDrawing] asks of the core; a fake in tests.
abstract interface class InkBackend {
  Future<void> send(CallInk ink, {String? to});
  Future<void> sendPicture(String id, Uint8List bytes, {String? to});
  Stream<InkHeard> watch();

  /// Our participant in the call.
  String? identity();
}

class RustInkBackend implements InkBackend {
  RustInkBackend(this.client);

  final MiscordClient client;

  @override
  Future<void> send(CallInk ink, {String? to}) => client.sendCallInk(ink: ink, to: to);

  @override
  Future<void> sendPicture(String id, Uint8List bytes, {String? to}) =>
      client.sendBoardPicture(id: id, bytes: bytes, to: to);

  @override
  Stream<InkHeard> watch() => client.watchCallInk();

  @override
  String? identity() => client.callIdentity();
}

/// One line someone drew.
class InkStroke {
  InkStroke({required this.author, required this.id, required this.color, required this.width});

  /// Their participant.
  final String author;
  final int id;
  final Color color;

  /// As a fraction of what's drawn on's width.
  final double width;

  /// Fractions of what's drawn on, 0 to 1.
  final points = <Offset>[];

  /// When it was finished; null while it's being drawn.
  DateTime? ended;
}

/// Someone's board: what it's drawn on.
@immutable
class InkBoard {
  const InkBoard({required this.owner, this.color, this.pictureId, this.picture});

  /// Their participant.
  final String owner;

  /// A plain background, when it's that.
  final Color? color;

  /// The picture it's drawn on, once it's come.
  final String? pictureId;
  final Uint8List? picture;

  InkBoard withPicture(Uint8List bytes) => InkBoard(owner: owner, color: color, pictureId: pictureId, picture: bytes);
}

/// The colours to draw in, one each by default.
const inkColors = <Color>[
  Color(0xFFFF4D4D),
  Color(0xFFFFB020),
  Color(0xFF3DDC84),
  Color(0xFF3FA9F5),
  Color(0xFFB57BFF),
  Color(0xFFFFFFFF),
  Color(0xFF111111),
];

/// What a board can be drawn on, besides a picture.
const boardColors = <Color>[Color(0xFFFFFFFF), Color(0xFF1E1F22), Color(0xFF16324F), Color(0xFF1F3B2D)];

/// Drawing in the call we're in: over a shared screen, where the lines go
/// a few seconds after they're finished, or on a board someone opens, where
/// they stay until it's cleared or closed. What we draw goes to the others
/// as we draw it; nothing's kept after the call.
class CallDrawing extends ChangeNotifier {
  CallDrawing(this._backend, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now {
    _me = _backend.identity() ?? '';
    _sub = _backend.watch().listen(_heard, onError: (Object e) => debugPrint('drawing: $e'));
  }

  final InkBackend _backend;
  final DateTime Function() _clock;
  late final String _me;
  StreamSubscription<InkHeard>? _sub;

  /// How long a line over a screen stays, and how long it takes to go.
  static const stays = Duration(seconds: 2);
  static const fades = Duration(seconds: 1);

  /// Our participant.
  String get me => _me;

  /// Fires when what's shown changes shape: a board opened, closed or its
  /// picture come, or the pen taken out or put away; not with every line.
  final layout = _Signal();

  void _laidOut() => layout.fire();

  /// Lines on each surface (`screen:<identity>`, `board:<identity>`).
  final _strokes = <String, List<InkStroke>>{};

  /// Where each of us points, on each surface.
  final _pointers = <String, Map<String, Offset>>{};

  /// Boards open, by owner.
  final _boards = <String, InkBoard>{};

  /// Our own pictures by id, to send whoever comes.
  Uint8List? _ownPicture;

  /// Whether our pen is out: touching a screen or board draws.
  bool _pen = false;
  bool get pen => _pen;

  Color _color = inkColors.first;
  Color get color => _color;

  int _nextId = 1;
  InkStroke? _drawing;
  String? _drawingOn;
  var _unsent = <Offset>[];
  Timer? _flush;
  Timer? _fading;

  static String screenOf(String identity) => 'screen:$identity';
  static String boardOf(String identity) => 'board:$identity';

  /// The boards open, ours first.
  List<InkBoard> get boards => [
    ?_boards[_me],
    for (final b in _boards.values)
      if (b.owner != _me) b,
  ];

  bool get boardOpen => _boards.containsKey(_me);

  List<InkStroke> strokes(String on) => _strokes[on] ?? const [];
  Map<String, Offset> pointers(String on) => _pointers[on] ?? const {};

  /// How much of [stroke] shows on [on] now: over a screen it goes after a
  /// while; on a board it stays.
  double opacity(String on, InkStroke stroke) {
    final ended = stroke.ended;
    if (ended == null || on.startsWith('board:')) return 1;
    final gone = _clock().difference(ended) - stays;
    if (gone <= Duration.zero) return 1;
    return (1 - gone.inMicroseconds / fades.inMicroseconds).clamp(0, 1);
  }

  void setPen(bool on) {
    if (_pen == on) return;
    _pen = on;
    if (!on) finish();
    notifyListeners();
    _laidOut();
  }

  void setColor(Color color) {
    _color = color;
    notifyListeners();
  }

  /// Starts a line on [on] at [at], a fraction of it.
  void start(String on, Offset at) {
    finish();
    final stroke = InkStroke(author: _me, id: _nextId++, color: _color, width: 0.004)..points.add(_clamp(at));
    (_strokes[on] ??= []).add(stroke);
    _drawing = stroke;
    _drawingOn = on;
    _unsent = [stroke.points.first];
    _flush = Timer.periodic(const Duration(milliseconds: 40), (_) => _send(end: false));
    notifyListeners();
  }

  /// Carries the line on to [at].
  void extend(Offset at) {
    final stroke = _drawing;
    if (stroke == null) return;
    final p = _clamp(at);
    if (stroke.points.isNotEmpty && (stroke.points.last - p).distance < 0.0015) return;
    stroke.points.add(p);
    _unsent.add(p);
    if (_unsent.length >= 200) _send(end: false);
    notifyListeners();
  }

  /// Finishes the line being drawn.
  void finish() {
    final stroke = _drawing;
    if (stroke == null) return;
    _flush?.cancel();
    _flush = null;
    stroke.ended = _clock();
    _send(end: true);
    _drawing = null;
    _drawingOn = null;
    _fade();
    notifyListeners();
  }

  void _send({required bool end}) {
    final stroke = _drawing;
    final on = _drawingOn;
    if (stroke == null || on == null || (_unsent.isEmpty && !end)) return;
    final points = _unsent;
    _unsent = [];
    unawaited(_backend.send(_strokeInk(on, stroke, points, end: end)).catchError((Object e) => debugPrint('ink: $e')));
  }

  CallInk _strokeInk(String on, InkStroke stroke, List<Offset> points, {required bool end, String? by}) =>
      CallInk.stroke(
        surface: on,
        id: stroke.id,
        color: stroke.color.toARGB32(),
        width: stroke.width,
        points: Float32List.fromList([
          for (final p in points) ...[p.dx, p.dy],
        ]),
        end: end,
        by: by,
      );

  /// Where we point on [on], or that we've stopped.
  void point(String on, Offset? at) {
    final p = at == null ? null : _clamp(at);
    _setPointer(on, _me, p);
    unawaited(
      _backend.send(CallInk.pointer(surface: on, x: p?.dx, y: p?.dy)).catchError((Object e) => debugPrint('ink: $e')),
    );
  }

  /// Takes our lines off [on]; on our own board, everyone's.
  void clear(String on) {
    finish();
    if (on == boardOf(_me)) {
      _strokes.remove(on);
    } else {
      _strokes[on]?.removeWhere((s) => s.author == _me);
    }
    unawaited(_backend.send(CallInk.clear(surface: on)).catchError((Object e) => debugPrint('ink: $e')));
    notifyListeners();
  }

  /// Opens our board on [color], or on [picture] (PNG or JPEG), or changes
  /// what it's on.
  Future<void> openBoard({Color? color, Uint8List? picture}) async {
    final id = picture == null ? null : 'p${_clock().microsecondsSinceEpoch}';
    _ownPicture = picture;
    _boards[_me] = InkBoard(
      owner: _me,
      color: picture == null ? (color ?? boardColors.first) : null,
      pictureId: id,
      picture: picture,
    );
    notifyListeners();
    _laidOut();
    if (picture != null && id != null) await _backend.sendPicture(id, picture);
    await _backend.send(_boardInk(_boards[_me]!));
  }

  CallInk _boardInk(InkBoard board) => CallInk.board(
    open: true,
    background: switch (board) {
      InkBoard(:final pictureId?) => BoardBackground.picture(id: pictureId),
      _ => BoardBackground.color(argb: (board.color ?? boardColors.first).toARGB32()),
    },
  );

  /// Closes our board, for everyone.
  Future<void> closeBoard() async {
    finish();
    _boards.remove(_me);
    _strokes.remove(boardOf(_me));
    _ownPicture = null;
    notifyListeners();
    _laidOut();
    await _backend.send(const CallInk.board(open: false));
  }

  void _heard(InkHeard heard) {
    switch (heard) {
      case InkHeard_Ink(:final from, :final ink):
        _ink(from, ink);
      case InkHeard_Picture(:final from, :final id, :final bytes):
        final board = _boards[from];
        if (board != null && board.pictureId == id) {
          _boards[from] = board.withPicture(bytes);
          notifyListeners();
          _laidOut();
        }
      case InkHeard_Joined(:final identity):
        unawaited(_catchUp(identity));
      case InkHeard_Left(:final identity):
        _boards.remove(identity);
        _strokes.remove(boardOf(identity));
        for (final p in _pointers.values) {
          p.remove(identity);
        }
        notifyListeners();
        _laidOut();
    }
  }

  void _ink(String from, CallInk ink) {
    switch (ink) {
      case CallInk_Stroke(
        surface: final on,
        :final id,
        :final color,
        :final width,
        :final points,
        :final end,
        :final by,
      ):
        // Only a board's owner passes on others' lines, and only on it.
        final author = by != null && on == boardOf(from) ? by : from;
        final list = _strokes[on] ??= [];
        var stroke = list.where((s) => s.author == author && s.id == id).firstOrNull;
        if (stroke == null) {
          if (list.length >= 2000) list.removeAt(0);
          stroke = InkStroke(author: author, id: id, color: Color(color), width: width);
          list.add(stroke);
        }
        for (var i = 0; i + 1 < points.length; i += 2) {
          stroke.points.add(Offset(points[i], points[i + 1]));
        }
        if (stroke.points.length > 20000) stroke.points.removeRange(0, stroke.points.length - 20000);
        if (end) {
          stroke.ended = _clock();
          _fade();
        }
        notifyListeners();
      case CallInk_Pointer(surface: final on, :final x, :final y):
        _setPointer(on, from, x == null || y == null ? null : Offset(x, y));
      case CallInk_Clear(surface: final on):
        if (on == boardOf(from)) {
          _strokes.remove(on);
        } else {
          _strokes[on]?.removeWhere((s) => s.author == from);
        }
        notifyListeners();
      case CallInk_Board(:final open, :final background):
        if (!open) {
          _boards.remove(from);
          _strokes.remove(boardOf(from));
        } else {
          final old = _boards[from];
          _boards[from] = switch (background) {
            BoardBackground_Picture(:final id) => InkBoard(
              owner: from,
              pictureId: id,
              picture: old?.pictureId == id ? old?.picture : null,
            ),
            BoardBackground_Color(:final argb) => InkBoard(owner: from, color: Color(argb)),
            null => old ?? InkBoard(owner: from, color: boardColors.first),
          };
        }
        notifyListeners();
        _laidOut();
    }
  }

  void _setPointer(String on, String who, Offset? at) {
    final map = _pointers[on] ??= {};
    if (at == null) {
      if (map.remove(who) == null) return;
    } else {
      map[who] = at;
    }
    notifyListeners();
  }

  /// Someone's come: our board, its picture and what's on it, to them.
  Future<void> _catchUp(String identity) async {
    final board = _boards[_me];
    if (board == null) return;
    try {
      if (board.pictureId case final id? when _ownPicture != null) {
        await _backend.sendPicture(id, _ownPicture!, to: identity);
      }
      await _backend.send(_boardInk(board), to: identity);
      for (final stroke in [...strokes(boardOf(_me))]) {
        // In pieces no bigger than one message holds.
        for (var i = 0; i < stroke.points.length; i += 200) {
          final piece = stroke.points.sublist(i, math.min(i + 200, stroke.points.length));
          final last = i + 200 >= stroke.points.length;
          await _backend.send(
            _strokeInk(boardOf(_me), stroke, piece, end: last && stroke.ended != null, by: stroke.author),
            to: identity,
          );
        }
      }
    } catch (e) {
      debugPrint('drawing: catching $identity up: $e');
    }
  }

  /// Ticks while lines over screens are going, then drops them.
  void _fade() {
    if (_fading != null) return;
    _fading = Timer.periodic(const Duration(milliseconds: 50), (_) {
      var going = false;
      for (final MapEntry(key: on, value: list) in _strokes.entries) {
        if (on.startsWith('board:')) continue;
        list.removeWhere((s) => s.ended != null && opacity(on, s) == 0);
        if (list.any((s) => s.ended != null)) going = true;
      }
      notifyListeners();
      if (!going) {
        _fading?.cancel();
        _fading = null;
      }
    });
  }

  Offset _clamp(Offset p) => Offset(p.dx.clamp(0, 1), p.dy.clamp(0, 1));

  @override
  void dispose() {
    _sub?.cancel();
    _flush?.cancel();
    _fading?.cancel();
    layout.dispose();
    super.dispose();
  }
}

class _Signal extends ChangeNotifier {
  void fire() => notifyListeners();
}
