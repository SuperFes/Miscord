import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../rust/api/voice_messages.dart';
import '../theme.dart';
import 'attachments.dart' show formatDuration;
import '../l10n.dart';
import '../calm_ticker.dart';

/// A voice message being recorded.
abstract interface class VoiceRecording {
  /// How loud it is now, 0 to 1.
  double level();
  int elapsedMs();

  /// Stops, and encodes what was recorded.
  Future<VoiceClip> finish();

  /// Stops, throwing it away.
  void cancel();
}

/// Where recordings come from: the Rust core's, swapped in tests.
abstract final class VoiceRecorders {
  /// Whether this device can record voice messages.
  static bool Function() canRecord = () {
    try {
      return canRecordVoice();
    } catch (_) {
      // Without the core, as in widget tests.
      return false;
    }
  };

  /// Starts recording from [device], the system's default when null.
  static VoiceRecording Function(String? device) start = (device) =>
      _CoreRecording(VoiceRecorder.start(device: device));
}

class _CoreRecording implements VoiceRecording {
  _CoreRecording(this._recorder);

  final VoiceRecorder _recorder;

  @override
  double level() => _recorder.level();

  @override
  int elapsedMs() => _recorder.elapsedMs().toInt();

  @override
  Future<VoiceClip> finish() => _recorder.finish();

  @override
  void cancel() => _recorder.cancel();
}

/// Shown in the message box's place while recording: the time, the
/// microphone's level as it goes, and, once [locked] (or on desktop),
/// cancel and send. While a phone's mic is still held: how to cancel and
/// lock it.
class VoiceRecordBar extends StatefulWidget {
  const VoiceRecordBar({
    super.key,
    required this.recording,
    required this.locked,
    required this.onCancel,
    required this.onSend,
    this.slide = 0,
    this.showSend = true,
  });

  /// Its own send button; a phone's sits beside it instead.
  final bool showSend;

  final VoiceRecording recording;
  final bool locked;
  final VoidCallback onCancel;
  final VoidCallback onSend;

  /// How far a held mic has slid towards cancelling, 0 to 1.
  final double slide;

  @override
  State<VoiceRecordBar> createState() => _VoiceRecordBarState();
}

class _VoiceRecordBarState extends State<VoiceRecordBar> {
  /// The latest levels, newest last.
  final _levels = <double>[];
  late final Timer _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(milliseconds: 80), (_) {
      setState(() {
        _levels.add(widget.recording.level());
        if (_levels.length > 200) _levels.removeAt(0);
      });
    });
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final elapsed = Duration(milliseconds: widget.recording.elapsedMs());
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          const SizedBox(width: 12),
          _RecordingDot(color: c.mention),
          const SizedBox(width: 8),
          Text(
            formatDuration(elapsed),
            style: TextStyle(color: c.text, fontSize: 14, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: widget.locked
                ? Waveform(levels: _levels, color: c.textMuted, fromEnd: true)
                : Opacity(
                    opacity: 1 - widget.slide * 0.7,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.chevron_left_rounded, color: c.textFaint, size: 18),
                        Flexible(
                          child: Text(
                            context.l.slideToCancelUpToLock,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: c.textFaint, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          if (widget.locked) ...[
            IconButton(
              tooltip: context.l.cancel,
              onPressed: widget.onCancel,
              icon: Icon(Icons.delete_outline_rounded, color: c.textMuted),
            ),
            if (widget.showSend)
              IconButton(
                tooltip: context.l.sendVoiceMessage,
                onPressed: widget.onSend,
                icon: Icon(Icons.send_rounded, color: c.accent),
              ),
          ] else
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Icon(Icons.lock_outline_rounded, color: c.textFaint, size: 18),
            ),
        ],
      ),
    );
  }
}

/// A red dot that fades in and out while recording.
class _RecordingDot extends StatefulWidget {
  const _RecordingDot({required this.color});

  final Color color;

  @override
  State<_RecordingDot> createState() => _RecordingDotState();
}

class _RecordingDotState extends State<_RecordingDot> with CalmTickerProviderStateMixin {
  late final _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat(reverse: true);
  late final _fade = Tween(begin: 1.0, end: 0.3).animate(_pulse);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: FadeTransition(
      opacity: _fade,
      child: Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
      ),
    ),
  );
}

/// Bars of loudness, each 0 to 1: as many as fit, from the start (a voice
/// message) or the end (one being recorded). Up to [progress] they're in
/// [played].
class Waveform extends StatelessWidget {
  const Waveform({
    super.key,
    required this.levels,
    required this.color,
    this.played,
    this.progress = 0,
    this.fromEnd = false,
  });

  final List<double> levels;
  final Color color;
  final Color? played;
  final double progress;
  final bool fromEnd;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(double.infinity, 28),
    painter: _WaveformPainter(levels, color, played ?? color, progress, fromEnd),
  );
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter(this.levels, this.color, this.played, this.progress, this.fromEnd);

  final List<double> levels;
  final Color color;
  final Color played;
  final double progress;
  final bool fromEnd;

  static const _bar = 3.0;
  static const _gap = 2.0;

  @override
  void paint(Canvas canvas, Size size) {
    final count = math.max(1, ((size.width + _gap) / (_bar + _gap)).floor());
    final bars = fromEnd ? _latest(count) : _spread(count);
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < bars.length; i++) {
      final height = math.max(_bar, bars[i].clamp(0.0, 1.0) * size.height);
      final x = fromEnd ? size.width - (bars.length - i) * (_bar + _gap) + _gap : i * (_bar + _gap);
      paint.color = !fromEnd && (i + 0.5) / bars.length <= progress ? played : color;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, (size.height - height) / 2, _bar, height),
          const Radius.circular(_bar / 2),
        ),
        paint,
      );
    }
  }

  List<double> _latest(int count) => levels.length <= count ? levels : levels.sublist(levels.length - count);

  /// [levels] stretched or squeezed into [count] bars.
  List<double> _spread(int count) {
    if (levels.isEmpty) return List.filled(count, 0.15);
    return [
      for (var i = 0; i < count; i++)
        () {
          final from = i * levels.length ~/ count;
          final to = math.max(from + 1, (i + 1) * levels.length ~/ count);
          return levels.sublist(from, math.min(to, levels.length)).reduce(math.max);
        }(),
    ];
  }

  @override
  bool shouldRepaint(_WaveformPainter old) =>
      old.levels != levels ||
      old.levels.length != levels.length ||
      old.progress != progress ||
      old.color != color ||
      old.played != played;
}
