import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

/// One of the soundboard's clips, made for Miscord by scripts/soundboard.py.
class SoundClip {
  const SoundClip(this.id, this.name, this.emoji);

  final String id;
  final String name;
  final String emoji;

  String get asset => 'assets/soundboard/$id.wav';
}

const soundClips = [
  SoundClip('air-horn', 'Air horn', '📯'),
  SoundClip('rimshot', 'Ba-dum-tss', '🥁'),
  SoundClip('sad-trombone', 'Sad trombone', '🎺'),
  SoundClip('ta-da', 'Ta-da', '🎉'),
  SoundClip('applause', 'Applause', '👏'),
  SoundClip('drum-roll', 'Drum roll', '🪘'),
  SoundClip('crickets', 'Crickets', '🦗'),
  SoundClip('boing', 'Boing', '🤸'),
  SoundClip('whoosh', 'Whoosh', '💨'),
  SoundClip('laser', 'Pew pew', '🔫'),
  SoundClip('ding', 'Ding', '🛎️'),
  SoundClip('buzzer', 'Wrong', '❌'),
  SoundClip('gong', 'Gong', '🔔'),
];

/// A clip's sound: mono 16-bit samples and how many a second.
typedef ClipSound = ({Int16List samples, int rate});

/// The samples in a mono 16-bit PCM WAV file; null for anything else.
ClipSound? readWav(ByteData data) {
  String tag(int at) => String.fromCharCodes([for (var i = 0; i < 4; i++) data.getUint8(at + i)]);
  if (data.lengthInBytes < 12 || tag(0) != 'RIFF' || tag(8) != 'WAVE') return null;
  int? rate;
  var at = 12;
  while (at + 8 <= data.lengthInBytes) {
    final id = tag(at);
    final size = data.getUint32(at + 4, Endian.little);
    final body = at + 8;
    if (id == 'fmt ') {
      final format = data.getUint16(body, Endian.little);
      final channels = data.getUint16(body + 2, Endian.little);
      final bits = data.getUint16(body + 14, Endian.little);
      if (format != 1 || channels != 1 || bits != 16) return null;
      rate = data.getUint32(body + 4, Endian.little);
    } else if (id == 'data' && rate != null) {
      final count = (size.clamp(0, data.lengthInBytes - body)) ~/ 2;
      final samples = Int16List(count);
      for (var i = 0; i < count; i++) {
        samples[i] = data.getInt16(body + i * 2, Endian.little);
      }
      return (samples: samples, rate: rate);
    }
    at = body + size + (size.isOdd ? 1 : 0);
  }
  return null;
}

final _loaded = <String, ClipSound>{};

/// [clip]'s sound, read from the app once and kept.
Future<ClipSound?> loadClip(SoundClip clip) async {
  if (_loaded[clip.id] case final sound?) return sound;
  final sound = readWav(await rootBundle.load(clip.asset));
  if (sound != null) _loaded[clip.id] = sound;
  return sound;
}
