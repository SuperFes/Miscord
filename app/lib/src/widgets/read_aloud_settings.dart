import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../read_aloud.dart';
import '../sailfish.dart';
import '../theme.dart';
import '../timeline/uploads.dart' show formatBytes;

/// Settings → Read aloud: `/tts` messages, who sent it, the voice and its
/// speed, a try, and the channels and DMs read aloud as their messages come.
class ReadAloudSettings extends StatefulWidget {
  ReadAloudSettings({super.key, ReadAloud? reader}) : reader = reader ?? ReadAloud.instance;

  final ReadAloud reader;

  @override
  State<ReadAloudSettings> createState() => _ReadAloudSettingsState();
}

class _ReadAloudSettingsState extends State<ReadAloudSettings> {
  late final Future<bool> _available = widget.reader.available;

  /// The picked voice's name, once looked up.
  String? _voiceName;

  @override
  void initState() {
    super.initState();
    unawaited(_nameVoice());
  }

  Future<void> _nameVoice() async {
    final id = widget.reader.voice;
    if (id == null) return;
    final all = await widget.reader.voices(null);
    final found = all.where((v) => v.id == id).firstOrNull;
    if (mounted) setState(() => _voiceName = found?.name ?? id);
  }

  Future<void> _pickVoice() async {
    final picked = await showDialog<_Picked>(
      context: context,
      builder: (_) => _VoicePicker(reader: widget.reader),
    );
    if (picked == null) return;
    await widget.reader.setVoice(picked.voice?.id);
    if (mounted) setState(() => _voiceName = picked.voice?.name);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final reader = widget.reader;
    return FutureBuilder<bool>(
      future: _available,
      builder: (context, snapshot) => ListenableBuilder(
        listenable: reader,
        builder: (context, _) {
          final none = snapshot.data == false;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                none
                    ? (isSailfish
                          ? context.l.noVoicesSailfish
                          : Platform.isLinux
                          ? context.l.noVoicesLinux
                          : context.l.noVoicesHere)
                    : context.l.readAloudExplained,
                key: const ValueKey('read-aloud-explained'),
                style: TextStyle(color: c.textMuted, height: 1.3),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                key: const ValueKey('read-aloud-tts'),
                contentPadding: EdgeInsets.zero,
                value: reader.tts,
                onChanged: reader.setTts,
                title: Text(
                  context.l.readTtsMessages,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
                ),
                subtitle: Text(context.l.readTtsMessagesDetail, style: TextStyle(color: c.textMuted)),
              ),
              SwitchListTile(
                key: const ValueKey('read-aloud-names'),
                contentPadding: EdgeInsets.zero,
                value: reader.names,
                onChanged: reader.setNames,
                title: Text(
                  context.l.sayWhoSentIt,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
                ),
              ),
              ListTile(
                key: const ValueKey('read-aloud-voice'),
                contentPadding: EdgeInsets.zero,
                enabled: !none,
                onTap: _pickVoice,
                title: Text(
                  context.l.voice,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
                ),
                subtitle: Text(
                  reader.voice == null ? context.l.theSystemsVoice : (_voiceName ?? reader.voice!),
                  style: TextStyle(color: c.textMuted),
                ),
                trailing: Icon(Icons.chevron_right_rounded, color: c.textMuted),
              ),
              Row(
                children: [
                  Text(
                    context.l.speakingRate,
                    style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
                  ),
                  Expanded(
                    child: Slider(
                      key: const ValueKey('read-aloud-rate'),
                      value: reader.rate,
                      min: 0.5,
                      max: 2,
                      divisions: 6,
                      label: '${reader.rate.toStringAsFixed(2).replaceAll(RegExp(r'0$'), '')}×',
                      onChanged: none ? null : reader.setRate,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    key: const ValueKey('read-aloud-try'),
                    onPressed: none ? null : () => reader.say(context.l.readAloudSample),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(context.l.tryIt),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('read-aloud-stop'),
                    onPressed: none ? null : reader.stop,
                    icon: const Icon(Icons.stop_rounded),
                    label: Text(context.l.stopReading),
                  ),
                ],
              ),
              if (reader.piperVoices().isNotEmpty) ...[
                const SizedBox(height: 16),
                _PiperVoices(reader: reader, onFetched: _nameVoice),
              ],
              const SizedBox(height: 16),
              Text(
                context.l.readAloudRooms,
                style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              if (reader.rooms.isEmpty)
                Text(
                  context.l.noRoomsReadAloud,
                  key: const ValueKey('read-aloud-no-rooms'),
                  style: TextStyle(color: c.textMuted, height: 1.3),
                )
              else
                for (final id in reader.rooms.toList()..sort())
                  ListTile(
                    key: ValueKey('read-aloud-room-$id'),
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.record_voice_over_outlined, color: c.textMuted),
                    title: Text(reader.nameOf(id) ?? id, style: TextStyle(color: c.text)),
                    trailing: IconButton(
                      tooltip: context.l.stopReadingRoom,
                      onPressed: () => reader.setReading(id, false),
                      icon: Icon(Icons.close_rounded, color: c.textMuted),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}

/// The voice picked: [voice], or null for the system's own.
class _Picked {
  const _Picked(this.voice);
  final SpeechVoice? voice;
}

/// Picks a voice: those in the app's language, or all of them, searched.
class _VoicePicker extends StatefulWidget {
  const _VoicePicker({required this.reader});

  final ReadAloud reader;

  @override
  State<_VoicePicker> createState() => _VoicePickerState();
}

class _VoicePickerState extends State<_VoicePicker> {
  bool _all = false;
  String _query = '';
  Future<List<SpeechVoice>>? _voices;
  String? _language;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = Localizations.localeOf(context).languageCode;
    if (_language != language) {
      _language = language;
      _load();
    }
  }

  void _load() => _voices = widget.reader.voices(_all ? null : _language);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      title: Text(context.l.voice),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          children: [
            TextField(
              key: const ValueKey('voice-search'),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: context.l.searchVoices,
              ),
              onChanged: (q) => setState(() => _query = q.trim().toLowerCase()),
            ),
            CheckboxListTile(
              key: const ValueKey('voice-all-languages'),
              contentPadding: EdgeInsets.zero,
              value: _all,
              onChanged: (v) => setState(() {
                _all = v ?? false;
                _load();
              }),
              title: Text(context.l.allLanguages, style: TextStyle(color: c.text)),
            ),
            Expanded(
              child: FutureBuilder<List<SpeechVoice>>(
                future: _voices,
                builder: (context, snapshot) {
                  final found = [
                    for (final v in snapshot.data ?? const <SpeechVoice>[])
                      if (_query.isEmpty ||
                          v.name.toLowerCase().contains(_query) ||
                          v.language.toLowerCase().contains(_query))
                        v,
                  ];
                  // Thousands, with every variant: only the first few hundred.
                  final shown = found.take(300).toList();
                  return ListView.builder(
                    itemCount: shown.length + 1,
                    itemBuilder: (context, i) {
                      if (i == 0) {
                        return ListTile(
                          key: const ValueKey('voice-system'),
                          selected: widget.reader.voice == null,
                          title: Text(context.l.theSystemsVoice),
                          onTap: () => Navigator.of(context).pop(const _Picked(null)),
                        );
                      }
                      final v = shown[i - 1];
                      return ListTile(
                        key: ValueKey('voice-${v.id}'),
                        selected: widget.reader.voice == v.id,
                        title: Text(v.name),
                        subtitle: Text(v.language),
                        trailing: IconButton(
                          tooltip: context.l.tryIt,
                          icon: const Icon(Icons.play_arrow_rounded),
                          onPressed: () => _try(v),
                        ),
                        onTap: () => Navigator.of(context).pop(_Picked(v)),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l.cancel))],
    );
  }

  Future<void> _try(SpeechVoice v) async {
    final sample = context.l.readAloudSample;
    await widget.reader.stop();
    await widget.reader.say(sample, voice: v.id);
  }
}

/// Piper's voices: each fetched, or removed, here.
class _PiperVoices extends StatefulWidget {
  const _PiperVoices({required this.reader, required this.onFetched});

  final ReadAloud reader;
  final Future<void> Function() onFetched;

  @override
  State<_PiperVoices> createState() => _PiperVoicesState();
}

class _PiperVoicesState extends State<_PiperVoices> {
  /// Those being fetched: how far, when known.
  final _fetching = <String, double?>{};
  final _subs = <StreamSubscription<DownloadProgress>>[];

  @override
  void dispose() {
    for (final sub in _subs) {
      unawaited(sub.cancel());
    }
    super.dispose();
  }

  void _fetch(PiperVoice voice) {
    setState(() => _fetching[voice.key] = null);
    late final StreamSubscription<DownloadProgress> sub;
    sub = widget.reader
        .fetchPiper(voice.key)
        .listen(
          (p) {
            if (!mounted) return;
            if (p.done) {
              setState(() => _fetching.remove(voice.key));
              unawaited(widget.onFetched());
              return;
            }
            final total = p.total?.toInt();
            setState(() => _fetching[voice.key] = total == null || total == 0 ? null : p.received.toInt() / total);
          },
          onError: (Object e) {
            if (!mounted) return;
            setState(() => _fetching.remove(voice.key));
            ScaffoldMessenger.maybeOf(context)
                ?.showSnackBar(SnackBar(content: Text(context.l.couldntGetVoice(voice.name, '$e'))));
          },
          onDone: () => _subs.remove(sub),
        );
    _subs.add(sub);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final voices = widget.reader.piperVoices();
    final size = formatBytes(voices.first.bytes.toInt());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.l.naturalVoices,
          style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(context.l.naturalVoicesDetail(size), style: TextStyle(color: c.textMuted, height: 1.3)),
        for (final v in voices)
          ListTile(
            key: ValueKey('piper-${v.key}'),
            contentPadding: EdgeInsets.zero,
            title: Text(v.name, style: TextStyle(color: c.text)),
            subtitle: Text(
              context.l.piperVoiceDetail(v.language, v.licence, formatBytes(v.bytes.toInt())),
              style: TextStyle(color: c.textMuted),
            ),
            trailing: _fetching.containsKey(v.key)
                ? SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(value: _fetching[v.key], strokeWidth: 3),
                  )
                : v.installed
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: ValueKey('piper-try-${v.key}'),
                        tooltip: context.l.tryIt,
                        icon: const Icon(Icons.play_arrow_rounded),
                        onPressed: () async {
                          final sample = context.l.readAloudSample;
                          await widget.reader.stop();
                          await widget.reader.say(sample, voice: ReadAloud.piperId(v.key));
                        },
                      ),
                      IconButton(
                        key: ValueKey('piper-remove-${v.key}'),
                        tooltip: context.l.removeVoiceNamed(v.name),
                        icon: Icon(Icons.delete_outline_rounded, color: c.textMuted),
                        onPressed: () => widget.reader.forgetPiper(v.key),
                      ),
                    ],
                  )
                : TextButton(
                    key: ValueKey('piper-get-${v.key}'),
                    onPressed: () => _fetch(v),
                    child: Text(context.l.getVoice),
                  ),
          ),
      ],
    );
  }
}
