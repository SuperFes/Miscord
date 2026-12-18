import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../l10n.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart' show DownloadProgress;
import '../theme.dart';

/// Where transcripts come from: the client, or a stand-in in tests.
abstract class TranscriptSource {
  bool get haveModel;
  int get modelBytes;
  Stream<DownloadProgress> fetchModel();
  Future<void> forgetModel();
  Future<Transcript?> kept(String sourceJson);
  Future<Transcript> transcribe(String sourceJson);
}

class ClientTranscripts implements TranscriptSource {
  ClientTranscripts(this.client);

  final MiscordClient client;

  @override
  bool get haveModel => client.haveTranscriptModel();

  @override
  int get modelBytes => client.transcriptModelBytes().toInt();

  @override
  Stream<DownloadProgress> fetchModel() => client.fetchTranscriptModel();

  @override
  Future<void> forgetModel() => client.forgetTranscriptModel();

  @override
  Future<Transcript?> kept(String sourceJson) => client.voiceTranscript(sourceJson: sourceJson);

  @override
  Future<Transcript> transcribe(String sourceJson) => client.transcribeVoice(sourceJson: sourceJson);
}

/// Voice message transcripts, made on this device: those made or kept,
/// by the file, and those being made, so scrolling away and back neither
/// loses one nor starts it twice.
class Transcripts extends ChangeNotifier {
  Transcripts(this.source);

  final TranscriptSource source;
  final _made = <String, Transcript>{};
  final _asked = <String, Future<void>>{};
  final _making = <String>{};
  final _failed = <String, String>{};

  Transcript? of(String sourceJson) => _made[sourceJson];
  bool making(String sourceJson) => _making.contains(sourceJson);
  String? failed(String sourceJson) => _failed[sourceJson];

  /// Looks for a transcript made here before, once a file.
  void lookUp(String sourceJson) {
    _asked.putIfAbsent(sourceJson, () async {
      try {
        if (await source.kept(sourceJson) case final kept?) {
          _made[sourceJson] = kept;
          notifyListeners();
        }
      } catch (_) {}
    });
  }

  Future<void> make(String sourceJson) async {
    if (_made.containsKey(sourceJson) || !_making.add(sourceJson)) return;
    _failed.remove(sourceJson);
    notifyListeners();
    try {
      _made[sourceJson] = await source.transcribe(sourceJson);
    } catch (e) {
      _failed[sourceJson] = errorText(e);
    }
    _making.remove(sourceJson);
    notifyListeners();
  }
}

class TranscriptScope extends InheritedNotifier<Transcripts> {
  const TranscriptScope({super.key, required Transcripts transcripts, required super.child})
    : super(notifier: transcripts);

  static Transcripts? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TranscriptScope>()?.notifier;
}

/// "42 MB", for the model's size.
String _megabytes(int bytes) => '${(bytes / 1000000).round()} MB';

/// Asks to fetch the model, then fetches it, showing how far; true once
/// it's here.
Future<bool> fetchTranscriptModel(BuildContext context, TranscriptSource source) async {
  final go = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: context.colors.sidebar,
      title: Text(context.l.transcriptModelTitle),
      content: Text(context.l.transcriptModelAsk(_megabytes(source.modelBytes))),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(context.l.cancel)),
        FilledButton(
          key: const ValueKey('fetch-transcript-model'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(context.l.transcriptModelFetch),
        ),
      ],
    ),
  );
  if (go != true || !context.mounted) return false;
  final done = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _Fetching(source: source),
  );
  return done == true;
}

class _Fetching extends StatefulWidget {
  const _Fetching({required this.source});

  final TranscriptSource source;

  @override
  State<_Fetching> createState() => _FetchingState();
}

class _FetchingState extends State<_Fetching> {
  StreamSubscription<DownloadProgress>? _sub;
  double? _fraction;
  String? _error;

  @override
  void initState() {
    super.initState();
    _sub = widget.source.fetchModel().listen((p) {
      if (!mounted) return;
      if (p.done) {
        Navigator.of(context).pop(true);
      } else if (p.total case final total? when total > BigInt.zero) {
        setState(() => _fraction = p.received.toDouble() / total.toDouble());
      }
    }, onError: (Object e) => mounted ? setState(() => _error = errorText(e)) : null);
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      backgroundColor: c.sidebar,
      title: Text(context.l.transcriptModelTitle),
      content: SizedBox(
        width: 360,
        child: _error == null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(context.l.transcriptModelFetching, style: TextStyle(color: c.textMuted)),
                  const SizedBox(height: 12),
                  LinearProgressIndicator(value: _fraction),
                ],
              )
            : Text(_error!, style: TextStyle(color: c.mention)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(_error == null ? context.l.cancel : context.l.close),
        ),
      ],
    );
  }
}

/// Under a voice message: a Transcript button, or what it says once made.
class VoiceTranscript extends StatefulWidget {
  const VoiceTranscript({super.key, required this.sourceJson});

  final String sourceJson;

  @override
  State<VoiceTranscript> createState() => _VoiceTranscriptState();
}

class _VoiceTranscriptState extends State<VoiceTranscript> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    TranscriptScope.maybeOf(context)?.lookUp(widget.sourceJson);
  }

  Future<void> _make(Transcripts transcripts) async {
    if (!transcripts.source.haveModel && !await fetchTranscriptModel(context, transcripts.source)) return;
    await transcripts.make(widget.sourceJson);
  }

  @override
  Widget build(BuildContext context) {
    final transcripts = TranscriptScope.maybeOf(context);
    if (transcripts == null) return const SizedBox.shrink();
    final c = context.colors;
    final made = transcripts.of(widget.sourceJson);
    if (made != null) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
          child: Semantics(
            label: context.l.transcript,
            child: SelectableText(
              made.text.isEmpty ? context.l.transcriptNothingHeard : made.text,
              style: TextStyle(
                color: made.text.isEmpty ? c.textFaint : c.textMuted,
                fontSize: 13.5,
                height: 1.35,
                fontStyle: made.text.isEmpty ? FontStyle.italic : null,
              ),
            ),
          ),
        ),
      );
    }
    final making = transcripts.making(widget.sourceJson);
    final failed = transcripts.failed(widget.sourceJson);
    return Padding(
      padding: const EdgeInsets.only(left: 4, top: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton.icon(
            key: const ValueKey('voice-transcript'),
            style: TextButton.styleFrom(
              foregroundColor: c.textMuted,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: making ? null : () => _make(transcripts),
            icon: making
                ? const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.subject_rounded, size: 16),
            label: Text(making ? context.l.transcriptListening : context.l.transcript),
          ),
          if (failed != null)
            Flexible(
              child: Text(
                failed,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.mention, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

/// Settings → Messages: whether the model is here, and deleting it.
class TranscriptSection extends StatefulWidget {
  const TranscriptSection({super.key, required this.source});

  final TranscriptSource source;

  @override
  State<TranscriptSection> createState() => _TranscriptSectionState();
}

class _TranscriptSectionState extends State<TranscriptSection> {
  String? _error;

  Future<void> _forget() async {
    try {
      await widget.source.forgetModel();
      setState(() => _error = null);
    } catch (e) {
      setState(() => _error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final here = widget.source.haveModel;
    final size = _megabytes(widget.source.modelBytes);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            context.l.voiceTranscripts,
            style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
          ),
        ),
        Text(context.l.voiceTranscriptsAbout, style: TextStyle(color: c.textMuted, height: 1.3)),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(
              here ? Icons.check_circle_outline_rounded : Icons.cloud_download_outlined,
              size: 18,
              color: here ? c.online : c.textFaint,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                here ? context.l.transcriptModelHere(size) : context.l.transcriptModelNotHere(size),
                style: TextStyle(color: c.text),
              ),
            ),
            if (here)
              TextButton(
                key: const ValueKey('forget-transcript-model'),
                onPressed: _forget,
                child: Text(context.l.deleteModel),
              ),
          ],
        ),
        if (_error case final error?) Text(error, style: TextStyle(color: c.mention, fontSize: 13)),
      ],
    );
  }
}
