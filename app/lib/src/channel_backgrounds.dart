import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'appearance.dart';
import 'errors.dart';
import 'media.dart';
import 'picture_edit/edit.dart';
import 'picture_edit/editor.dart';
import 'rust/api/client.dart';
import 'rust/api/types.dart';
import 'theme.dart';
import 'widgets/server_setup.dart' show PickImage, pickPicture;
import 'l10n.dart';

/// What channel backgrounds ask of the client.
class BackgroundCalls {
  const BackgroundCalls({required this.load, required this.set, required this.upload});

  factory BackgroundCalls.of(MiscordClient client) => BackgroundCalls(
    load: (room) => client.channelBackgrounds(roomId: room),
    set: (room, everyone, url, tone) =>
        client.setChannelBackground(roomId: room, everyone: everyone, url: url, toneJson: tone),
    upload: (data, name) => client.uploadPicture(data: data, filename: name),
  );

  final Future<ChannelBackgrounds> Function(String roomId) load;
  final Future<void> Function(String roomId, bool everyone, String? url, String toneJson) set;
  final Future<String> Function(Uint8List data, String filename) upload;
}

/// A background's toning, from its JSON.
Tone backgroundTone(ChannelBackground background) {
  try {
    return Tone.fromJson(jsonDecode(background.toneJson));
  } on FormatException {
    return Tone.none;
  }
}

/// The background shown under [settings]: our own over the server's, only
/// ours, or none.
ChannelBackground? shownBackground(ChannelBackgrounds found, ShownBackgrounds settings) => switch (settings) {
  ShownBackgrounds.all => found.own ?? found.server,
  ShownBackgrounds.mine => found.own,
  ShownBackgrounds.none => null,
};

/// Rooms' backgrounds as last loaded, by room, so a room opened again
/// shows its own at once; loaded again each time it's opened, and set
/// ones replace theirs straight away.
class BackgroundStore extends ChangeNotifier {
  final _found = <String, ChannelBackgrounds>{};

  ChannelBackgrounds? operator [](String roomId) => _found[roomId];

  Future<void> load(String roomId, BackgroundCalls calls) async {
    try {
      final found = await calls.load(roomId);
      final was = _found[roomId];
      _found[roomId] = found;
      if (was?.own?.url != found.own?.url ||
          was?.own?.toneJson != found.own?.toneJson ||
          was?.server?.url != found.server?.url ||
          was?.server?.toneJson != found.server?.toneJson) {
        notifyListeners();
      }
    } catch (e) {
      debugPrint('background of $roomId: $e');
    }
  }

  void put(String roomId, {required bool everyone, ChannelBackground? background}) {
    final was = _found[roomId] ?? const ChannelBackgrounds();
    _found[roomId] = everyone
        ? ChannelBackgrounds(own: was.own, server: background)
        : ChannelBackgrounds(own: background, server: was.server);
    notifyListeners();
  }

  @visibleForTesting
  void clear() => _found.clear();
}

final channelBackgrounds = BackgroundStore();

/// [child] over the room's background, when it has one and it's shown.
class ChannelBackdrop extends StatefulWidget {
  const ChannelBackdrop({super.key, required this.roomId, required this.calls, required this.child});

  final String roomId;
  final BackgroundCalls calls;
  final Widget child;

  @override
  State<ChannelBackdrop> createState() => _ChannelBackdropState();
}

class _ChannelBackdropState extends State<ChannelBackdrop> {
  @override
  void initState() {
    super.initState();
    channelBackgrounds.load(widget.roomId, widget.calls);
  }

  @override
  void didUpdateWidget(ChannelBackdrop old) {
    super.didUpdateWidget(old);
    if (old.roomId != widget.roomId) channelBackgrounds.load(widget.roomId, widget.calls);
  }

  @override
  Widget build(BuildContext context) {
    final settings = AppearanceScope.maybeOf(context)?.value.backgrounds ?? ShownBackgrounds.all;
    return ListenableBuilder(
      listenable: channelBackgrounds,
      builder: (context, child) {
        final found = channelBackgrounds[widget.roomId];
        final shown = found == null ? null : shownBackground(found, settings);
        if (shown == null) return child!;
        return Stack(
          fit: StackFit.passthrough,
          children: [
            Positioned.fill(
              child: ExcludeSemantics(
                child: BackgroundPicture(
                  key: ValueKey(shown.url),
                  mxc: shown.url,
                  tone: readableBackground(backgroundTone(shown)),
                ),
              ),
            ),
            child!,
          ],
        );
      },
      child: widget.child,
    );
  }
}

/// An `mxc://` picture filling its box, as `cover` does, [tone]d as it's
/// shown in the theme's colours. Nothing while it loads, or if it can't.
class BackgroundPicture extends StatefulWidget {
  const BackgroundPicture({super.key, required this.mxc, required this.tone});

  final String mxc;
  final Tone tone;

  @override
  State<BackgroundPicture> createState() => _BackgroundPictureState();
}

class _BackgroundPictureState extends State<BackgroundPicture> {
  ui.Image? _image;
  ImageStream? _stream;
  late final _listener = ImageStreamListener((info, _) {
    if (!mounted) return info.dispose();
    setState(() {
      _image?.dispose();
      _image = info.image.clone();
    });
    info.dispose();
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_stream == null) _load();
  }

  Future<void> _load() async {
    final cache = MediaScope.maybeOf(context);
    if (cache == null) return;
    final provider = await cache.attachment(jsonEncode({'url': widget.mxc}), null);
    if (provider == null || !mounted) return;
    final stream = provider.resolve(createLocalImageConfiguration(context));
    _stream = stream..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return const SizedBox.expand();
    final c = context.colors;
    return CustomPaint(
      painter: _CoverPainter(image, widget.tone, ToneColors(accent: c.accent, background: c.chat)),
      size: Size.infinite,
    );
  }
}

class _CoverPainter extends CustomPainter {
  _CoverPainter(this.image, this.tone, this.colors);

  final ui.Image image;
  final Tone tone;
  final ToneColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final picture = Size(image.width.toDouble(), image.height.toDouble());
    final edit = PictureEdit(crop: PictureEdit.fitted(picture, size.width / size.height), tone: tone);
    paintEdited(canvas, image, edit, size, colors: colors);
  }

  @override
  bool shouldRepaint(_CoverPainter old) => old.image != image || old.tone != tone || old.colors != colors;
}

/// Choosing, toning or removing a room's background: for everyone (the
/// channel's settings) or for yourself.
Future<void> editBackground(
  BuildContext context, {
  required String roomId,
  required String roomName,
  required bool everyone,
  required BackgroundCalls calls,
  PickImage pickImage = pickPicture,
}) => showDialog<void>(
  context: context,
  builder: (_) =>
      _BackgroundDialog(roomId: roomId, roomName: roomName, everyone: everyone, calls: calls, pickImage: pickImage),
);

class _BackgroundDialog extends StatefulWidget {
  const _BackgroundDialog({
    required this.roomId,
    required this.roomName,
    required this.everyone,
    required this.calls,
    required this.pickImage,
  });

  final String roomId;
  final String roomName;
  final bool everyone;
  final BackgroundCalls calls;
  final PickImage pickImage;

  @override
  State<_BackgroundDialog> createState() => _BackgroundDialogState();
}

class _BackgroundDialogState extends State<_BackgroundDialog> {
  bool _busy = false;
  String? _error;

  ChannelBackground? get _current {
    final found = channelBackgrounds[widget.roomId];
    return widget.everyone ? found?.server : found?.own;
  }

  @override
  void initState() {
    super.initState();
    channelBackgrounds.load(widget.roomId, widget.calls);
  }

  Future<void> _run(Future<void> Function() work) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save(String? url, Tone tone) async {
    final toneJson = jsonEncode(tone.toJson());
    await widget.calls.set(widget.roomId, widget.everyone, url, toneJson);
    channelBackgrounds.put(
      widget.roomId,
      everyone: widget.everyone,
      background: url == null ? null : ChannelBackground(url: url, toneJson: toneJson),
    );
  }

  Future<void> _choose() async {
    final picked = await widget.pickImage();
    if (picked == null || !mounted) return;
    final edited = await editPicture(
      context,
      picked.$1,
      picked.$2,
      PictureFrame.background,
      tools: const {EditTool.tone},
      output: EditOutput.untoned,
    );
    if (edited == null || !mounted) return;
    await _run(() async {
      final url = await widget.calls.upload(edited.bytes, edited.filename);
      await _save(url, edited.edit.tone);
    });
  }

  /// The picture as it's stored, toned again: nothing goes up but the
  /// toning.
  Future<void> _retone() async {
    final current = _current;
    final cache = MediaScope.maybeOf(context);
    if (current == null || cache == null) return;
    await _run(() async {
      final bytes = await cache.loader.attachment(jsonEncode({'url': current.url}), null);
      if (!mounted) return;
      final edited = await editPicture(
        context,
        bytes,
        'background',
        PictureFrame.background,
        tools: const {EditTool.tone},
        edit: PictureEdit(tone: backgroundTone(current)),
        output: EditOutput.editOnly,
      );
      if (edited == null || !mounted) return;
      await _save(current.url, edited.edit.tone);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListenableBuilder(
      listenable: channelBackgrounds,
      builder: (context, _) {
        final current = _current;
        return AlertDialog(
          title: Text(widget.everyone ? 'Background for everyone' : 'Your background'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.everyone
                      ? 'Shown behind ${widget.roomName}\'s messages for everyone in Miscord, unless they set their '
                            'own or turn backgrounds off.'
                      : 'Shown behind ${widget.roomName}\'s messages for you, over the server\'s, on each of your '
                            'devices.',
                  style: TextStyle(color: c.textMuted, fontSize: 13),
                ),
                const SizedBox(height: 14),
                AspectRatio(
                  aspectRatio: 16 / 9,
                  child: ShapeClip(
                    shape: context.shapes.surface(),
                    child: ColoredBox(
                      color: c.chat,
                      child: current == null
                          ? Center(
                              child: Text(context.l.none, style: TextStyle(color: c.textFaint)),
                            )
                          : Stack(
                              fit: StackFit.expand,
                              children: [
                                BackgroundPicture(
                                  key: ValueKey('${current.url}${current.toneJson}'),
                                  mxc: current.url,
                                  tone: readableBackground(backgroundTone(current)),
                                ),
                                Center(
                                  child: Text(
                                    context.l.messagesReadLikeThis,
                                    style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text('Couldn\'t change it: $_error', style: TextStyle(color: c.warning)),
                  ),
              ],
            ),
          ),
          actions: [
            if (current != null) ...[
              TextButton(
                onPressed: _busy ? null : () => _run(() => _save(null, Tone.none)),
                child: Text(context.l.remove2),
              ),
              TextButton(onPressed: _busy ? null : _retone, child: Text(context.l.tone)),
            ],
            TextButton(
              key: const ValueKey('background-choose'),
              onPressed: _busy ? null : _choose,
              child: Text(current == null ? 'Choose a picture' : 'Change picture'),
            ),
            TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.close)),
          ],
        );
      },
    );
  }
}
