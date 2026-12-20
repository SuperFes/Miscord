/// Clips, as Discord's: the last 30 seconds of a stream we're watching in
/// a call, made on this device, then saved or posted in the channel.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../errors.dart';
import '../l10n.dart';
import '../screens/account_data.dart' show placeFile;
import '../theme.dart';
import '../timeline/uploads.dart' show formatBytes;
import '../voice.dart';

/// How long a clip is, as the core keeps it.
const clipSeconds = 30;

/// Clips [participant]'s screen, [name]'s, and offers to save or post it.
/// Clips are turned on first if they're off; then there's nothing kept
/// yet, and it says so.
Future<void> clipStream(BuildContext context, Voice voice, String participant, String name) async {
  final messenger = ScaffoldMessenger.of(context);
  final l = context.l;
  final wasOff = !voice.prefs.clips;
  final Uint8List clip;
  try {
    clip = await voice.clip(participant);
  } catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(wasOff ? l.clipsNowOn : errorText(e))));
    return;
  }
  // "Clips are on now" is done with.
  messenger.hideCurrentSnackBar();
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (_) => ClipReady(voice: voice, clip: clip, of: name),
  );
}

/// The name a clip's file gets: when it was made.
String clipFilename(DateTime at) {
  String two(int n) => n.toString().padLeft(2, '0');
  return 'Clip ${at.year}-${two(at.month)}-${two(at.day)} ${two(at.hour)}.${two(at.minute)}.${two(at.second)}.mp4';
}

/// A clip just made: save it, post it in the channel, or let it go.
class ClipReady extends StatefulWidget {
  const ClipReady({super.key, required this.voice, required this.clip, required this.of});

  final Voice voice;
  final Uint8List clip;

  /// Whose stream it is.
  final String of;

  @override
  State<ClipReady> createState() => _ClipReadyState();
}

class _ClipReadyState extends State<ClipReady> {
  final _name = clipFilename(DateTime.now());
  bool _busy = false;

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l;
    setState(() => _busy = true);
    try {
      Directory dir;
      try {
        dir = await getTemporaryDirectory();
      } catch (_) {
        dir = Directory.systemTemp;
      }
      final file = File('${dir.path}${Platform.pathSeparator}$_name');
      await file.writeAsBytes(widget.clip);
      if (!mounted) return;
      final where = await placeFile(context, file.path, _name);
      unawaited(file.delete().then((_) {}, onError: (_) {}));
      if (where == null) return;
      messenger.showSnackBar(SnackBar(content: Text(l.clipSaved)));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _post() async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l;
    setState(() => _busy = true);
    try {
      await widget.voice.postClip(widget.clip, _name);
      messenger.showSnackBar(SnackBar(content: Text(l.clipPosted)));
      if (mounted) Navigator.pop(context);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(errorText(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      title: Text(context.l.clipOf(widget.of)),
      content: Text(
        context.l.clipReadyBody(clipSeconds, formatBytes(widget.clip.length)),
        style: TextStyle(color: c.textMuted),
      ),
      actions: [
        OverflowBar(
          spacing: 8,
          overflowAlignment: OverflowBarAlignment.end,
          children: [
            TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(context.l.close)),
            TextButton(key: const ValueKey('save-clip'), onPressed: _busy ? null : _save, child: Text(context.l.save)),
            FilledButton(
              key: const ValueKey('post-clip'),
              onPressed: _busy ? null : _post,
              child: Text(context.l.postClipInChannel),
            ),
          ],
        ),
      ],
    );
  }
}
