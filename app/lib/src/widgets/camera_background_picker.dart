import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../dirs.dart';
import '../errors.dart';
import '../l10n.dart';
import '../picture_formats.dart';
import '../theme.dart';
import '../voice.dart';

/// Picks a picture of our own for the camera's background and keeps a copy
/// in Miscord's files, so it's there after the original's moved; returns
/// its path. Replaces the copy kept before.
Future<String?> pickOwnBackground() async {
  final file = await openFile(acceptedTypeGroups: [pictureTypes(label: 'Images')]);
  if (file == null) return null;
  final folder = Directory('${(await Dirs.data()).path}/camera-backgrounds');
  await folder.create(recursive: true);
  for (final old in folder.listSync()) {
    try {
      old.deleteSync();
    } catch (_) {}
  }
  final dot = file.name.lastIndexOf('.');
  final ext = dot < 0 ? '' : file.name.substring(dot);
  final kept = File('${folder.path}/own-${DateTime.now().millisecondsSinceEpoch}$ext');
  await kept.writeAsBytes(await file.readAsBytes());
  return kept.path;
}

/// What's behind us on camera, as Discord's video backgrounds: what's
/// there, blurred, one of Miscord's pictures, or our own.
class CameraBackgroundPicker extends StatefulWidget {
  const CameraBackgroundPicker({super.key, required this.voice, this.pickOwn = pickOwnBackground});

  final Voice voice;

  /// Picks our own picture, returning its path to keep.
  final Future<String?> Function() pickOwn;

  @override
  State<CameraBackgroundPicker> createState() => _CameraBackgroundPickerState();
}

class _CameraBackgroundPickerState extends State<CameraBackgroundPicker> {
  final _previews = <String, Uint8List?>{};

  @override
  void initState() {
    super.initState();
    for (final name in Voice.builtInBackgrounds) {
      widget.voice.backgroundPreview(name).then((png) {
        if (mounted) setState(() => _previews[name] = png);
      });
    }
  }

  String _label(BuildContext context, String name) => switch (name) {
    'dusk' => context.l.cameraBackgroundDusk,
    'ocean' => context.l.cameraBackgroundOcean,
    'forest' => context.l.cameraBackgroundForest,
    'studio' => context.l.cameraBackgroundStudio,
    _ => name,
  };

  void _pick(String background) => widget.voice.setPrefs(widget.voice.prefs.copyWith(cameraBackground: background));

  Future<void> _own() async {
    final path = await widget.pickOwn();
    if (path != null) _pick('picture:$path');
  }

  Widget _tile(
    BuildContext context, {
    required String label,
    required bool picked,
    required VoidCallback onTap,
    required Widget child,
  }) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: picked,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            width: 96,
            height: 54,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: c.sidebar,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: picked ? c.accent : c.border, width: picked ? 2 : 1),
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  Widget _iconTile(BuildContext context, IconData icon, String label, String background) {
    final c = context.colors;
    final picked = widget.voice.prefs.cameraBackground == background;
    return _tile(
      context,
      label: label,
      picked: picked,
      onTap: () => _pick(background),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 20, color: picked ? c.text : c.textMuted),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(color: picked ? c.text : c.textMuted, fontSize: 11.5)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final voice = widget.voice;
    final current = voice.prefs.cameraBackground;
    final own = current.startsWith('picture:') ? current.substring(8) : null;
    final error = voice.backgroundError;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l.cameraBackground,
          style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _iconTile(context, Icons.block_rounded, context.l.cameraBackgroundNone, 'none'),
            _iconTile(context, Icons.blur_on_rounded, context.l.cameraBackgroundBlur, 'blur'),
            for (final name in Voice.builtInBackgrounds)
              _tile(
                context,
                label: _label(context, name),
                picked: current == 'builtin:$name',
                onTap: () => _pick('builtin:$name'),
                child: switch (_previews[name]) {
                  final png? => Image.memory(png, fit: BoxFit.cover, gaplessPlayback: true),
                  _ => Center(
                    child: Text(_label(context, name), style: TextStyle(color: c.textMuted, fontSize: 11.5)),
                  ),
                },
              ),
            _tile(
              context,
              label: context.l.cameraBackgroundOwn,
              picked: own != null,
              onTap: _own,
              child: own != null
                  ? Image.file(File(own), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink())
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.add_photo_alternate_outlined, size: 20, color: c.textMuted),
                        const SizedBox(height: 2),
                        Text(context.l.cameraBackgroundOwn, style: TextStyle(color: c.textMuted, fontSize: 11.5)),
                      ],
                    ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          error != null ? context.l.couldntUseThatBackground(errorText(error)) : context.l.cameraBackgroundHint,
          style: TextStyle(color: error != null ? c.mention : c.textFaint, fontSize: 12.5),
        ),
      ],
    );
  }
}
