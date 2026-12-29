/// The camera, reading QR codes: for verifying by scanning the code the
/// other side shows.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../l10n.dart';
import '../rust/api/camera.dart' as camera;
import '../rust/api/camera.dart' show CameraDevice;
import '../theme.dart';
import '../voice.dart';
import 'call_video.dart';

/// What the camera's picture shows and the codes read from it; the core's
/// in the app, a fake in tests.
abstract interface class CodeReader {
  /// Each code read from what the camera films, as its bytes.
  Stream<Uint8List> codes();
  void stop();
}

class CoreCodeReader implements CodeReader {
  const CoreCodeReader();

  @override
  Stream<Uint8List> codes() => camera.watchQrCodes();

  @override
  void stop() => camera.stopWatchingQrCodes();
}

/// The camera's picture, the right way round, and [onCode] for each code
/// read from it while it's up. Films with the camera chosen for calls,
/// for as long as it's shown.
class QrScanner extends StatefulWidget {
  QrScanner({super.key, required this.voice, required this.onCode, CodeReader? reader, VideoTextures? textures})
    : reader = reader ?? defaultReader,
      textures = textures ?? defaultTextures;

  /// What scanners use unless given others: fakes, in tests.
  static CodeReader defaultReader = const CoreCodeReader();
  static VideoTextures defaultTextures = const VideoTextures();

  /// The call's camera, or a [LoneCamera] before signing in.
  final ScanCamera voice;
  final ValueChanged<Uint8List> onCode;
  final CodeReader reader;
  final VideoTextures textures;

  @override
  State<QrScanner> createState() => _QrScannerState();
}

class _QrScannerState extends State<QrScanner> {
  StreamSubscription<Uint8List>? _codes;

  /// Null while the camera's starting.
  bool? _filming;

  /// The cameras there are, to turn between; which one's filming.
  List<CameraDevice> _cameras = const [];
  int? _camera;

  @override
  void initState() {
    super.initState();
    _codes = widget.reader.codes().listen(widget.onCode, onError: (Object e) => debugPrint('qr codes: $e'));
    unawaited(_start());
  }

  /// On a phone, the back camera: the code's on the screen in front of it.
  Future<void> _start() async {
    try {
      _cameras = await widget.voice.cameras();
    } catch (e) {
      debugPrint('cameras: $e');
    }
    final back = _cameras.indexWhere((c) => c.name.startsWith('Back'));
    final filming = await widget.voice.useCamera(this, camera: back < 0 ? null : _cameras[back].id);
    if (!mounted) return;
    setState(() {
      _filming = filming;
      _camera = back < 0 ? null : back;
    });
  }

  Future<void> _turn() async {
    final next = ((_camera ?? 0) + 1) % _cameras.length;
    if (await widget.voice.switchCamera(this, _cameras[next].id) && mounted) setState(() => _camera = next);
  }

  @override
  void dispose() {
    _codes?.cancel();
    widget.reader.stop();
    widget.voice.releaseCamera(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        key: const ValueKey('qr scanner'),
        color: Colors.black,
        // Room left on a short screen for what's said around it.
        height: math.min(260, MediaQuery.sizeOf(context).height * 0.3),
        child: switch (_filming) {
          null => const Center(child: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))),
          false => Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                context.l.couldntUseTheCamera(errorText(widget.voice.cameraError ?? '')),
                textAlign: TextAlign.center,
                style: TextStyle(color: c.mention),
              ),
            ),
          ),
          true => Stack(
            fit: StackFit.expand,
            children: [
              CallVideoView.own(voice: widget.voice, textures: widget.textures, mirror: false),
              // Where to hold the code.
              LayoutBuilder(
                builder: (context, constraints) {
                  final side = math.min(180.0, constraints.maxHeight * 0.75);
                  return Center(
                    child: IgnorePointer(
                      child: Container(
                        width: side,
                        height: side,
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.white.withValues(alpha: 0.85), width: 2),
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  );
                },
              ),
              if (_cameras.length > 1)
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: IconButton.filledTonal(
                    tooltip: context.l.switchCamera,
                    onPressed: _turn,
                    icon: const Icon(Icons.cameraswitch_rounded),
                  ),
                ),
            ],
          ),
        },
      ),
    );
  }
}
