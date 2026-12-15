import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../picture_formats.dart';
import '../rust/api/pictures.dart' as rust;
import '../theme.dart';
import 'edit.dart';
import '../l10n.dart';

/// What the editor offers besides cropping, turning and flipping.
enum EditTool { tone, draw, hide }

/// What Done gives back.
enum EditOutput {
  /// The picture as edited, encoded.
  rendered,

  /// Encoded cropped, turned and drawn on, but not toned: the toning's kept
  /// beside it and applied as it's shown (channel backgrounds).
  untoned,

  /// Nothing encoded: only the edit, for a picture toned again.
  editOnly,
}

/// A picture as edited: its bytes and name, and the edit (for pictures
/// toned again later, such as backgrounds).
class EditedPicture {
  const EditedPicture(this.bytes, this.filename, this.edit);

  final Uint8List bytes;
  final String filename;
  final PictureEdit edit;
}

/// Encodes a rendered picture's RGBA rows: the core's encoder, or a test's.
typedef EncodePicture = Future<(Uint8List, String)?> Function(Uint8List rgba, int width, int height);

Future<(Uint8List, String)?> _encode(Uint8List rgba, int width, int height) async {
  final encoded = await rust.encodeEditedPicture(rgba: rgba, width: width, height: height);
  return encoded == null ? null : (Uint8List.fromList(encoded.data), encoded.fileExtension);
}

/// The encoder edited pictures go through: the core's, or a test's.
@visibleForTesting
EncodePicture pictureEncoder = _encode;

/// Whether pictures picked go through the editor first. Off in widget
/// tests that only want a picture picked; the editor's own turn it on.
bool editPickedPictures = true;

/// [picked], fitted to [frame] in the editor: cropped, turned or flipped
/// as chosen, or as it was when it moves (GIF, WebP, APNG: those go up as
/// they are). Null when the editor's cancelled.
Future<(Uint8List, String)?> fitPicture(
  BuildContext context,
  (Uint8List, String)? picked,
  PictureFrame frame, {
  Set<EditTool> tools = const {EditTool.tone},
}) async {
  if (picked == null || !editPickedPictures) return picked;
  final edited = await editPicture(context, picked.$1, picked.$2, frame, tools: tools);
  return edited == null ? null : (edited.bytes, edited.filename);
}

/// Opens the editor on [bytes]; null when cancelled. A picture that moves
/// comes back as it was, unedited.
Future<EditedPicture?> editPicture(
  BuildContext context,
  Uint8List bytes,
  String filename,
  PictureFrame frame, {
  Set<EditTool> tools = const {},
  PictureEdit? edit,
  EncodePicture? encode,
  EditOutput output = EditOutput.rendered,
}) async {
  final ui.Image image;
  try {
    final shown = await drawablePicture(bytes);
    final codec = await ui.instantiateImageCodec(shown);
    if (codec.frameCount > 1) {
      codec.dispose();
      return EditedPicture(bytes, filename, const PictureEdit());
    }
    image = (await codec.getNextFrame()).image;
    codec.dispose();
  } catch (e) {
    // Not something Flutter can draw: it goes as it is, as before.
    debugPrint('picture editor: $e');
    return EditedPicture(bytes, filename, const PictureEdit());
  }
  if (!context.mounted) return null;
  final narrow = MediaQuery.sizeOf(context).width < 700;
  final editor = PictureEditor(
    image: image,
    filename: filename,
    frame: frame,
    tools: tools,
    edit: edit,
    encode: encode ?? pictureEncoder,
    output: output,
    bytes: bytes,
  );
  // The editor lets the picture go once it's gone, its closing included.
  return await showDialog<EditedPicture>(
    context: context,
    barrierDismissible: false,
    builder: (_) => narrow
        ? Dialog.fullscreen(child: editor)
        : Dialog(
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 880, maxHeight: 720), child: editor),
          ),
  );
}

/// Crop, turn and flip a picture to the shape it's shown in, and, where
/// offered, tone it, draw on it and hide parts of it. What's shown is drawn
/// as it's saved ([paintEdited]).
class PictureEditor extends StatefulWidget {
  const PictureEditor({
    super.key,
    required this.image,
    required this.filename,
    required this.frame,
    this.tools = const {},
    this.edit,
    this.encode = _encode,
    this.output = EditOutput.rendered,
    this.bytes,
  });

  /// Let go of when the editor is.
  final ui.Image image;
  final String filename;
  final PictureFrame frame;
  final Set<EditTool> tools;

  /// Where to start: an earlier edit, toned again.
  final PictureEdit? edit;
  final EncodePicture encode;
  final EditOutput output;

  /// The picture as it came, handed back for [EditOutput.editOnly].
  final Uint8List? bytes;

  @override
  State<PictureEditor> createState() => _PictureEditorState();
}

enum _Tab { crop, tone, draw, hide }

class _PictureEditorState extends State<PictureEditor> {
  late PictureEdit _edit;
  final _undo = <PictureEdit>[];
  _Tab _tab = _Tab.crop;

  /// Any shape, for pictures whose frame has none: what's picked.
  double? _freeAspect;
  bool _saving = false;
  String? _error;

  // Drawing.
  static const _inks = [
    Colors.white,
    Colors.black,
    Color(0xFFF23F43),
    Color(0xFFFEE75C),
    Color(0xFF23A55A),
    Color(0xFF5865F2),
  ];
  Color _ink = _inks[2];
  double _width = 0.012;
  List<Offset>? _line;

  // Hiding.
  bool _black = false;
  Offset? _hideFrom;
  Rect? _hiding;

  Size get _original => Size(widget.image.width.toDouble(), widget.image.height.toDouble());
  Size get _turned => PictureEdit.turned(_original, _edit.quarterTurns);
  double? get _aspect => widget.frame.aspect ?? _freeAspect;

  @override
  void initState() {
    super.initState();
    _edit = widget.edit ?? PictureEdit(crop: PictureEdit.fitted(_original, widget.frame.aspect));
  }

  @override
  void dispose() {
    widget.image.dispose();
    super.dispose();
  }

  void _change(PictureEdit next) {
    if (next == _edit) return;
    setState(() {
      _undo.add(_edit);
      _edit = next;
    });
  }

  /// Turned, the crop refitted when the frame's shape no longer fits it.
  void _turn(int by) {
    var next = _edit.turn(by);
    final aspect = _aspect;
    if (aspect != null) {
      final turned = PictureEdit.turned(_original, next.quarterTurns);
      final shape = next.crop.width * turned.width / (next.crop.height * turned.height);
      if ((shape - aspect).abs() > 0.01) next = next.copyWith(crop: PictureEdit.fitted(turned, aspect));
    }
    _change(next);
  }

  void _pickAspect(double? aspect) {
    setState(() => _freeAspect = aspect);
    _change(_edit.copyWith(crop: PictureEdit.fitted(_turned, aspect)));
  }

  /// Rendered and encoded afresh even when nothing's changed: what goes
  /// up is only the pixels, no bigger than the frame needs, without the
  /// original's metadata (where a photo was taken).
  Future<void> _done() async {
    final colors = _toneColors(context);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (widget.output == EditOutput.editOnly) {
        Navigator.pop(context, EditedPicture(widget.bytes ?? Uint8List(0), widget.filename, _edit));
        return;
      }
      final baked = widget.output == EditOutput.untoned ? _edit.copyWith(tone: Tone.none) : _edit;
      final rendered = await renderEdited(widget.image, baked, widget.frame, colors: colors);
      final rgba = await rendered.toByteData(format: ui.ImageByteFormat.rawRgba);
      final width = rendered.width, height = rendered.height;
      rendered.dispose();
      if (rgba == null) throw StateError('no pixels');
      final encoded = await widget.encode(rgba.buffer.asUint8List(), width, height);
      if (encoded == null) throw StateError('couldn\'t encode it');
      final stem = widget.filename.contains('.')
          ? widget.filename.substring(0, widget.filename.lastIndexOf('.'))
          : widget.filename;
      if (mounted) Navigator.pop(context, EditedPicture(encoded.$1, '$stem.${encoded.$2}', _edit));
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = context.l.couldntSaveIt(errorText(e));
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tabs = [
      _Tab.crop,
      if (widget.tools.contains(EditTool.tone)) _Tab.tone,
      if (widget.tools.contains(EditTool.draw)) _Tab.draw,
      if (widget.tools.contains(EditTool.hide)) _Tab.hide,
    ];
    return ColoredBox(
      color: c.panel,
      child: Column(
        children: [
          _bar(c),
          Expanded(
            child: ColoredBox(
              color: c.rail,
              child: LayoutBuilder(builder: (context, box) => _stage(context, box.biggest)),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(_error!, style: TextStyle(color: c.warning)),
            ),
          _panel(c),
          if (tabs.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: SegmentedButton<_Tab>(
                showSelectedIcon: false,
                segments: [
                  for (final t in tabs)
                    ButtonSegment(
                      value: t,
                      icon: Icon(switch (t) {
                        _Tab.crop => Icons.crop_rotate_rounded,
                        _Tab.tone => Icons.tune_rounded,
                        _Tab.draw => Icons.draw_rounded,
                        _Tab.hide => Icons.blur_on_rounded,
                      }),
                      label: Text(switch (t) {
                        _Tab.crop => 'Crop',
                        _Tab.tone => 'Tone',
                        _Tab.draw => 'Draw',
                        _Tab.hide => 'Hide',
                      }),
                    ),
                ],
                selected: {_tab},
                onSelectionChanged: (s) => setState(() => _tab = s.single),
              ),
            ),
        ],
      ),
    );
  }

  Widget _bar(MiscordColors c) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
    child: Row(
      children: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: Text(context.l.cancel)),
        Expanded(
          child: Text(
            context.l.edit2(widget.frame.label),
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(
          tooltip: context.l.undo,
          onPressed: _undo.isEmpty || _saving ? null : () => setState(() => _edit = _undo.removeLast()),
          icon: const Icon(Icons.undo_rounded),
        ),
        FilledButton(
          key: const ValueKey('picture-done'),
          // The theme's filled buttons fill their width; this one's in a row.
          style: FilledButton.styleFrom(minimumSize: const Size(72, 36)),
          onPressed: _saving ? null : _done,
          child: _saving
              ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(context.l.done),
        ),
      ],
    ),
  );

  Widget _panel(MiscordColors c) {
    final Widget content = switch (_tab) {
      _Tab.crop => Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        runSpacing: 4,
        children: [
          IconButton(
            tooltip: context.l.turnLeft,
            onPressed: () => _turn(3),
            icon: const Icon(Icons.rotate_left_rounded),
          ),
          IconButton(
            tooltip: context.l.turnRight,
            onPressed: () => _turn(1),
            icon: const Icon(Icons.rotate_right_rounded),
          ),
          IconButton(
            tooltip: context.l.flip,
            onPressed: () => _change(_edit.flip()),
            icon: const Icon(Icons.flip_rounded),
          ),
          if (widget.frame.aspect == null)
            for (final (label, aspect) in const [('Free', null), ('Square', 1.0), ('4:3', 4 / 3), ('16:9', 16 / 9)])
              ChoiceChip(label: Text(label), selected: _freeAspect == aspect, onSelected: (_) => _pickAspect(aspect)),
          TextButton(
            onPressed: () => _change(_edit.copyWith(crop: PictureEdit.fitted(_turned, _aspect))),
            child: Text(context.l.wholePicture),
          ),
        ],
      ),
      _Tab.tone => _tonePanel(c),
      _Tab.draw => Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final ink in _inks)
            Semantics(
              button: true,
              selected: ink == _ink,
              label: context.l.ink,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => setState(() => _ink = ink),
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: ink,
                    shape: BoxShape.circle,
                    border: Border.all(color: ink == _ink ? c.accent : c.border, width: ink == _ink ? 3 : 1),
                  ),
                ),
              ),
            ),
          const SizedBox(width: 8),
          for (final (label, width) in const [('Thin', 0.006), ('Medium', 0.012), ('Thick', 0.03)])
            ChoiceChip(
              label: Text(label),
              selected: _width == width,
              onSelected: (_) => setState(() => _width = width),
            ),
        ],
      ),
      _Tab.hide => Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(context.l.dragOverWhatToHide, style: TextStyle(color: c.textMuted)),
          ChoiceChip(label: Text(context.l.blur), selected: !_black, onSelected: (_) => setState(() => _black = false)),
          ChoiceChip(
            label: Text(context.l.blackOut),
            selected: _black,
            onSelected: (_) => setState(() => _black = true),
          ),
        ],
      ),
    };
    return Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 10), child: content);
  }

  Widget _tonePanel(MiscordColors c) {
    final tone = _edit.tone;
    Widget slider(String label, double value, double min, Tone Function(double) set) => Row(
      children: [
        SizedBox(
          width: 92,
          child: Text(label, style: TextStyle(color: c.textMuted)),
        ),
        Expanded(
          child: Slider(
            value: value,
            min: min,
            max: 1,
            semanticFormatterCallback: (v) => '$label ${(v * 100).round()}',
            onChangeStart: (_) => _undo.add(_edit),
            onChanged: (v) => setState(() => _edit = _edit.copyWith(tone: set(v))),
          ),
        ),
        SizedBox(
          width: 36,
          child: Text(
            value == 0 ? '' : '${value > 0 && min < 0 ? '+' : ''}${(value * 100).round()}',
            textAlign: TextAlign.end,
            style: TextStyle(color: c.textFaint, fontSize: 12),
          ),
        ),
      ],
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 180, maxWidth: 560),
      child: ListView(
        shrinkWrap: true,
        children: [
          slider('Brightness', tone.brightness, -1, (v) => tone.copyWith(brightness: v)),
          slider('Contrast', tone.contrast, -1, (v) => tone.copyWith(contrast: v)),
          slider('Saturation', tone.saturation, -1, (v) => tone.copyWith(saturation: v)),
          slider('Blur', tone.blur, 0, (v) => tone.copyWith(blur: v)),
          slider('Vignette', tone.vignette, 0, (v) => tone.copyWith(vignette: v)),
          slider('Tint', tone.tint, 0, (v) => tone.copyWith(tint: v)),
          // A dim follows light and dark mode as it's shown, so it's only
          // for what's toned as it's shown: backgrounds.
          if (widget.frame == PictureFrame.background) slider('Dim', tone.dim, 0, (v) => tone.copyWith(dim: v)),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: tone.isNone ? null : () => _change(_edit.copyWith(tone: Tone.none)),
              child: Text(context.l.resetTone),
            ),
          ),
        ],
      ),
    );
  }

  /// Where the turned picture (cropping) or the crop (the rest) is shown in
  /// a stage of [size].
  Rect _shown(Size size, Size picture) {
    const margin = 24.0;
    final room = Size(math.max(1, size.width - margin * 2), math.max(1, size.height - margin * 2));
    final scale = math.min(room.width / picture.width, room.height / picture.height);
    final w = picture.width * scale, h = picture.height * scale;
    return Rect.fromLTWH((size.width - w) / 2, (size.height - h) / 2, w, h);
  }

  /// [edit] as it's shown here: a background as it will be behind
  /// messages, dimmed to read.
  PictureEdit _asShown(PictureEdit edit) =>
      widget.frame == PictureFrame.background ? edit.copyWith(tone: readableBackground(edit.tone)) : edit;

  Widget _stage(BuildContext context, Size size) {
    final colors = _toneColors(context);
    if (_tab == _Tab.crop) {
      final whole = _shown(size, _turned);
      return _CropStage(
        image: widget.image,
        edit: _asShown(_edit),
        colors: colors,
        picture: whole,
        aspect: _aspect,
        round: widget.frame.round,
        onStart: () => _undo.add(_edit),
        onCrop: (crop) => setState(() => _edit = _edit.copyWith(crop: crop)),
      );
    }
    final cropSize = Size(_edit.crop.width * _turned.width, _edit.crop.height * _turned.height);
    final shown = _shown(size, cropSize);
    // A point on screen, in the turned picture's terms.
    Offset toPicture(Offset p) => Offset(
      _edit.crop.left + (p.dx - shown.left) / shown.width * _edit.crop.width,
      _edit.crop.top + (p.dy - shown.top) / shown.height * _edit.crop.height,
    );
    final line = _line;
    final hiding = _hiding;
    final preview = _edit.copyWith(
      strokes: [
        ..._edit.strokes,
        if (line != null) Stroke(points: line, color: _ink, width: _width),
      ],
      hidden: [
        ..._edit.hidden,
        if (hiding != null) Hidden(hiding, black: _black),
      ],
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: switch (_tab) {
        _Tab.draw => (d) => setState(() => _line = [toPicture(d.localPosition)]),
        _Tab.hide => (d) => setState(() => _hideFrom = toPicture(d.localPosition)),
        _ => null,
      },
      onPanUpdate: switch (_tab) {
        _Tab.draw => (d) => setState(() => _line = [...?_line, toPicture(d.localPosition)]),
        _Tab.hide => (d) => setState(() => _hiding = Rect.fromPoints(_hideFrom!, toPicture(d.localPosition))),
        _ => null,
      },
      onPanEnd: switch (_tab) {
        _Tab.draw => (_) {
          final done = _line;
          _line = null;
          if (done == null) return;
          _change(
            _edit.copyWith(
              strokes: [
                ..._edit.strokes,
                Stroke(points: done, color: _ink, width: _width),
              ],
            ),
          );
        },
        _Tab.hide => (_) {
          final done = _hiding;
          _hiding = _hideFrom = null;
          if (done != null && done.width > 0.005 && done.height > 0.005) {
            _change(
              _edit.copyWith(
                hidden: [
                  ..._edit.hidden,
                  Hidden(done, black: _black),
                ],
              ),
            );
          } else {
            setState(() {});
          }
        },
        _ => null,
      },
      child: Stack(
        children: [
          Positioned.fromRect(
            rect: shown,
            child: CustomPaint(painter: _EditedPainter(widget.image, _asShown(preview), colors)),
          ),
          if (widget.frame.round)
            Positioned.fromRect(
              rect: shown,
              child: IgnorePointer(
                child: CustomPaint(painter: _RoundMask(c: context.colors)),
              ),
            ),
        ],
      ),
    );
  }

  ToneColors _toneColors(BuildContext context) {
    final c = context.colors;
    return ToneColors(accent: c.accent, background: c.chat);
  }
}

/// The whole turned picture, the crop over it: dragged to move, its
/// corners to resize (keeping the frame's shape), pinched or scrolled to
/// zoom.
class _CropStage extends StatefulWidget {
  const _CropStage({
    required this.image,
    required this.edit,
    required this.colors,
    required this.picture,
    required this.aspect,
    required this.round,
    required this.onStart,
    required this.onCrop,
  });

  final ui.Image image;
  final PictureEdit edit;
  final ToneColors colors;

  /// Where the turned picture is on screen.
  final Rect picture;
  final double? aspect;
  final bool round;
  final VoidCallback onStart;
  final ValueChanged<Rect> onCrop;

  @override
  State<_CropStage> createState() => _CropStageState();
}

enum _Handle { move, topLeft, topRight, bottomLeft, bottomRight }

class _CropStageState extends State<_CropStage> {
  _Handle? _handle;
  Rect? _startCrop;
  Offset? _startPoint;
  double _startScale = 1;

  Rect get _crop => widget.edit.crop;
  Rect get _onScreen {
    final p = widget.picture;
    return Rect.fromLTRB(
      p.left + _crop.left * p.width,
      p.top + _crop.top * p.height,
      p.left + _crop.right * p.width,
      p.top + _crop.bottom * p.height,
    );
  }

  /// The crop's shape in the turned picture's terms (0 to 1 each way).
  double? get _normalAspect =>
      widget.aspect == null ? null : widget.aspect! * widget.picture.height / widget.picture.width;

  _Handle _handleAt(Offset p) {
    final r = _onScreen;
    const reach = 28.0;
    for (final (corner, handle) in [
      (r.topLeft, _Handle.topLeft),
      (r.topRight, _Handle.topRight),
      (r.bottomLeft, _Handle.bottomLeft),
      (r.bottomRight, _Handle.bottomRight),
    ]) {
      if ((p - corner).distance < reach) return handle;
    }
    return _Handle.move;
  }

  /// [r] kept inside the picture, at least a twentieth of it, and of the
  /// crop's shape.
  Rect _kept(Rect r, {Offset? anchor}) {
    const least = 0.05;
    var w = r.width.clamp(least, 1.0), h = r.height.clamp(least, 1.0);
    final aspect = _normalAspect;
    if (aspect != null) {
      // Whichever side moved more leads; the other follows the shape.
      if (w / h > aspect) {
        w = h * aspect;
      } else {
        h = w / aspect;
      }
      if (w > 1) {
        w = 1;
        h = w / aspect;
      }
      if (h > 1) {
        h = 1;
        w = h * aspect;
      }
    }
    var left = r.left, top = r.top;
    if (anchor != null) {
      // Resized from a corner: the opposite corner stays.
      left = anchor.dx < r.center.dx ? anchor.dx : anchor.dx - w;
      top = anchor.dy < r.center.dy ? anchor.dy : anchor.dy - h;
    }
    left = left.clamp(0.0, 1 - w);
    top = top.clamp(0.0, 1 - h);
    return Rect.fromLTWH(left, top, w, h);
  }

  void _zoom(double by, Rect from) {
    final c = from.center;
    final w = from.width / by, h = from.height / by;
    widget.onCrop(_kept(Rect.fromCenter(center: c, width: w, height: h)));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final p = widget.picture;
    return Listener(
      onPointerSignal: (e) {
        if (e is PointerScrollEvent) {
          widget.onStart();
          _zoom(e.scrollDelta.dy < 0 ? 1.08 : 1 / 1.08, _crop);
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onScaleStart: (d) {
          widget.onStart();
          _startCrop = _crop;
          _startPoint = d.localFocalPoint;
          _startScale = 1;
          _handle = d.pointerCount > 1 ? null : _handleAt(d.localFocalPoint);
        },
        onScaleUpdate: (d) {
          final start = _startCrop!;
          if (d.pointerCount > 1) {
            if ((d.scale - _startScale).abs() > 0.001) _zoom(d.scale, start);
            return;
          }
          final delta = d.localFocalPoint - _startPoint!;
          final dx = delta.dx / p.width, dy = delta.dy / p.height;
          switch (_handle) {
            case _Handle.move || null:
              widget.onCrop(_kept(start.shift(Offset(dx, dy))));
            case _Handle.topLeft:
              widget.onCrop(
                _kept(
                  Rect.fromLTRB(start.left + dx, start.top + dy, start.right, start.bottom),
                  anchor: start.bottomRight,
                ),
              );
            case _Handle.topRight:
              widget.onCrop(
                _kept(
                  Rect.fromLTRB(start.left, start.top + dy, start.right + dx, start.bottom),
                  anchor: start.bottomLeft,
                ),
              );
            case _Handle.bottomLeft:
              widget.onCrop(
                _kept(
                  Rect.fromLTRB(start.left + dx, start.top, start.right, start.bottom + dy),
                  anchor: start.topRight,
                ),
              );
            case _Handle.bottomRight:
              widget.onCrop(
                _kept(Rect.fromLTRB(start.left, start.top, start.right + dx, start.bottom + dy), anchor: start.topLeft),
              );
          }
        },
        child: Stack(
          children: [
            Positioned.fromRect(
              rect: p,
              child: CustomPaint(
                painter: _EditedPainter(
                  widget.image,
                  widget.edit.copyWith(crop: const Rect.fromLTWH(0, 0, 1, 1)),
                  widget.colors,
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _CropOverlay(crop: _onScreen, round: widget.round, c: c),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditedPainter extends CustomPainter {
  _EditedPainter(this.image, this.edit, this.colors);

  final ui.Image image;
  final PictureEdit edit;
  final ToneColors colors;

  @override
  void paint(Canvas canvas, Size size) => paintEdited(canvas, image, edit, size, colors: colors);

  @override
  bool shouldRepaint(_EditedPainter old) => old.image != image || old.edit != edit || old.colors != colors;
}

/// Outside the crop dimmed, its edge and corners drawn, a circle in it
/// for round pictures.
class _CropOverlay extends CustomPainter {
  _CropOverlay({required this.crop, required this.round, required this.c});

  final Rect crop;
  final bool round;
  final MiscordColors c;

  @override
  void paint(Canvas canvas, Size size) {
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);
    round ? outside.addOval(crop) : outside.addRect(crop);
    canvas.drawPath(outside, Paint()..color = Colors.black.withValues(alpha: 0.55));
    final edge = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRect(crop, edge);
    if (round) canvas.drawOval(crop, edge..color = Colors.white70);
    // Thirds, for placing.
    final thirds = Paint()..color = Colors.white30;
    for (var i = 1; i < 3; i++) {
      canvas.drawLine(
        Offset(crop.left + crop.width * i / 3, crop.top),
        Offset(crop.left + crop.width * i / 3, crop.bottom),
        thirds,
      );
      canvas.drawLine(
        Offset(crop.left, crop.top + crop.height * i / 3),
        Offset(crop.right, crop.top + crop.height * i / 3),
        thirds,
      );
    }
    final corner = Paint()
      ..color = Colors.white
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    const arm = 16.0;
    for (final (p, sx, sy) in [
      (crop.topLeft, 1.0, 1.0),
      (crop.topRight, -1.0, 1.0),
      (crop.bottomLeft, 1.0, -1.0),
      (crop.bottomRight, -1.0, -1.0),
    ]) {
      canvas.drawLine(p, p + Offset(arm * sx, 0), corner);
      canvas.drawLine(p, p + Offset(0, arm * sy), corner);
    }
  }

  @override
  bool shouldRepaint(_CropOverlay old) => old.crop != crop || old.round != round;
}

/// Outside the circle a round picture's shown in, dimmed.
class _RoundMask extends CustomPainter {
  _RoundMask({required this.c});

  final MiscordColors c;

  @override
  void paint(Canvas canvas, Size size) {
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addOval(Offset.zero & size);
    canvas.drawPath(outside, Paint()..color = Colors.black.withValues(alpha: 0.55));
  }

  @override
  bool shouldRepaint(_RoundMask old) => false;
}
