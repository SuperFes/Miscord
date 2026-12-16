import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind, kPrimaryButton;
import 'package:material_ui/material_ui.dart';

import '../call_drawing.dart';
import '../errors.dart';
import '../l10n.dart';
import '../picture_formats.dart';
import '../theme.dart';

/// The colour someone's pointer shows in, the same for them everywhere.
Color pointerColor(String identity) => inkColors[identity.hashCode.abs() % (inkColors.length - 2)];

/// The user behind a participant (`@user:server:DEVICE`).
String userOfParticipant(String identity) {
  final i = identity.lastIndexOf(':');
  return i <= 0 ? identity : identity.substring(0, i);
}

/// What's drawn on [surface], over whatever's under it (a screen, a board),
/// filling it; with our pen out, where we draw.
class InkLayer extends StatefulWidget {
  const InkLayer({super.key, required this.drawing, required this.surface});

  final CallDrawing drawing;
  final String surface;

  @override
  State<InkLayer> createState() => _InkLayerState();
}

class _InkLayerState extends State<InkLayer> {
  DateTime _pointed = DateTime(0);

  Offset _at(Offset local, Size size) =>
      Offset(size.width == 0 ? 0 : local.dx / size.width, size.height == 0 ? 0 : local.dy / size.height);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.drawing,
    builder: (context, _) {
      final drawing = widget.drawing;
      final painted = CustomPaint(painter: _InkPainter(drawing, widget.surface), child: const SizedBox.expand());
      if (!drawing.pen) return IgnorePointer(child: painted);
      return LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          return MouseRegion(
            cursor: SystemMouseCursors.precise,
            onHover: (e) {
              // Pointing goes a few times a second, not with every move.
              final now = DateTime.now();
              if (now.difference(_pointed) < const Duration(milliseconds: 60)) return;
              _pointed = now;
              drawing.point(widget.surface, _at(e.localPosition, size));
            },
            onExit: (_) => drawing.point(widget.surface, null),
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) {
                if (e.buttons & kPrimaryButton == 0 && e.kind == PointerDeviceKind.mouse) return;
                drawing.start(widget.surface, _at(e.localPosition, size));
              },
              onPointerMove: (e) => drawing.extend(_at(e.localPosition, size)),
              onPointerUp: (_) => drawing.finish(),
              onPointerCancel: (_) => drawing.finish(),
              child: painted,
            ),
          );
        },
      );
    },
  );
}

class _InkPainter extends CustomPainter {
  _InkPainter(this.drawing, this.surface);

  final CallDrawing drawing;
  final String surface;

  @override
  void paint(Canvas canvas, Size size) {
    Offset place(Offset p) => Offset(p.dx * size.width, p.dy * size.height);
    for (final stroke in drawing.strokes(surface)) {
      final opacity = drawing.opacity(surface, stroke);
      if (opacity <= 0 || stroke.points.isEmpty) continue;
      final paint = Paint()
        ..color = stroke.color.withValues(alpha: stroke.color.a * opacity)
        ..strokeWidth = (stroke.width * size.width).clamp(1.5, 24)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (stroke.points.length == 1) {
        canvas.drawCircle(place(stroke.points.first), paint.strokeWidth / 2, paint..style = PaintingStyle.fill);
        continue;
      }
      final path = Path()..moveTo(place(stroke.points.first).dx, place(stroke.points.first).dy);
      for (final p in stroke.points.skip(1)) {
        final at = place(p);
        path.lineTo(at.dx, at.dy);
      }
      canvas.drawPath(path, paint);
    }
    for (final MapEntry(key: who, value: at) in drawing.pointers(surface).entries) {
      if (who == drawing.me) continue;
      final centre = place(at);
      canvas
        ..drawCircle(centre, 7, Paint()..color = pointerColor(who).withValues(alpha: 0.85))
        ..drawCircle(
          centre,
          7,
          Paint()
            ..color = Colors.white
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
    }
  }

  // The drawing changes in place; every notification repaints.
  @override
  bool shouldRepaint(_InkPainter old) => true;
}

/// Someone's board: what it's on, and what's drawn on it.
class BoardView extends StatelessWidget {
  const BoardView({super.key, required this.drawing, required this.board});

  final CallDrawing drawing;
  final InkBoard board;

  @override
  Widget build(BuildContext context) {
    final Widget under;
    if (board.picture case final picture?) {
      under = ColoredBox(
        color: Colors.black,
        child: Image.memory(
          picture,
          fit: BoxFit.contain,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => const SizedBox(),
        ),
      );
    } else if (board.pictureId != null) {
      under = const ColoredBox(
        color: Colors.black,
        child: Center(child: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))),
      );
    } else {
      under = ColoredBox(color: board.color ?? boardColors.first);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        under,
        InkLayer(drawing: drawing, surface: CallDrawing.boardOf(board.owner)),
      ],
    );
  }
}

/// The pen, in the call's controls: out, what's touched is drawn on; with
/// the colours to draw in and clearing what's ours. Only while there's
/// something to draw on.
class DrawButton extends StatelessWidget {
  const DrawButton({super.key, required this.drawing});

  final CallDrawing drawing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListenableBuilder(
      listenable: drawing,
      builder: (context, _) => IconButton(
        tooltip: drawing.pen ? context.l.stopDrawing : context.l.draw,
        isSelected: drawing.pen,
        onPressed: () => drawing.setPen(!drawing.pen),
        icon: Icon(Icons.draw_outlined, color: c.text),
        selectedIcon: Icon(Icons.draw_rounded, color: drawing.color),
      ),
    );
  }
}

/// The pen's colours and Clear, under the controls while it's out.
class DrawTools extends StatelessWidget {
  const DrawTools({super.key, required this.drawing, required this.surfaces});

  final CallDrawing drawing;

  /// What's being drawn on, whose lines of ours Clear takes off.
  final List<String> surfaces;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListenableBuilder(
      listenable: drawing,
      builder: (context, _) {
        if (!drawing.pen) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            children: [
              for (final (i, color) in inkColors.indexed)
                Semantics(
                  button: true,
                  selected: drawing.color == color,
                  label: context.l.inkColour(i + 1),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => drawing.setColor(color),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(color: drawing.color == color ? c.accent : c.border, width: 2.5),
                      ),
                    ),
                  ),
                ),
              TextButton.icon(
                onPressed: () {
                  for (final s in surfaces) {
                    drawing.clear(s);
                  }
                },
                icon: const Icon(Icons.layers_clear_outlined, size: 18),
                label: Text(context.l.clearMine),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Opens our board, or closes it, in the call's controls.
class BoardButton extends StatelessWidget {
  const BoardButton({super.key, required this.drawing});

  final CallDrawing drawing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListenableBuilder(
      listenable: drawing,
      builder: (context, _) => drawing.boardOpen
          ? IconButton(
              tooltip: context.l.closeTheBoard,
              onPressed: () => unawaited(
                drawing.closeBoard().catchError((Object e) {
                  if (context.mounted) _failed(context, e);
                }),
              ),
              icon: Icon(Icons.dashboard_customize_rounded, color: c.accent),
            )
          : IconButton(
              tooltip: context.l.openABoard,
              onPressed: () => unawaited(pickBoard(context, drawing)),
              icon: Icon(Icons.dashboard_customize_outlined, color: c.text),
            ),
    );
  }
}

void _failed(BuildContext context, Object e) {
  if (!context.mounted) return;
  ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(errorText(e))));
}

/// Asks what the board's on, a colour or a picture, and opens it.
Future<void> pickBoard(BuildContext context, CallDrawing drawing) async {
  final c = context.colors;
  final picked = await showDialog<Object>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.l.openABoard),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l.everyoneInTheCallCanDraw, style: TextStyle(color: c.textMuted, height: 1.3)),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final (i, color) in boardColors.indexed)
                Semantics(
                  button: true,
                  label: context.l.boardColour(i + 1),
                  child: InkWell(
                    onTap: () => Navigator.pop(context, color),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      width: 72,
                      height: 44,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: c.border),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton.icon(
          onPressed: () => Navigator.pop(context, #picture),
          icon: const Icon(Icons.image_outlined),
          label: Text(context.l.onAPicture),
        ),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
      ],
    ),
  );
  try {
    if (picked is Color) {
      await drawing.openBoard(color: picked);
    } else if (picked == #picture) {
      final file = await openFile(acceptedTypeGroups: [pictureTypes(label: 'Images')]);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > 8 * 1024 * 1024) throw StateError(words.thatPictureIsTooBigFor);
      await drawing.openBoard(picture: bytes);
    }
  } catch (e) {
    if (context.mounted) _failed(context, e);
  }
}
