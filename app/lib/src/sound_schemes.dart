import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dirs.dart';
import 'l10n.dart';
import 'rust/api/calls.dart' as rust;

/// The sets Miscord's own sounds come in, made by the core
/// (core/crates/miscord-core/src/sound_schemes.rs).
enum SoundScheme {
  classic,
  soft,
  crisp,
  retro,
  silent;

  String get label => switch (this) {
    classic => words.soundSchemeClassic,
    soft => words.soundSchemeSoft,
    crisp => words.soundSchemeCrisp,
    retro => words.soundSchemeRetro,
    silent => words.soundSchemeSilent,
  };

  String get detail => switch (this) {
    classic => words.soundSchemeClassicDetail,
    soft => words.soundSchemeSoftDetail,
    crisp => words.soundSchemeCrispDetail,
    retro => words.soundSchemeRetroDetail,
    silent => words.soundSchemeSilentDetail,
  };
}

/// Each of Miscord's own sounds, by the core's names.
enum MiscordSound {
  message,
  mention,
  ringing,
  joined,
  left,
  muted,
  unmuted,
  deafened,
  undeafened;

  String get label => switch (this) {
    message => words.soundMessage,
    mention => words.soundMention,
    ringing => words.soundRinging,
    joined => words.soundJoined,
    left => words.soundLeft,
    muted => words.soundMuted,
    unmuted => words.soundUnmuted,
    deafened => words.soundDeafened,
    undeafened => words.soundUndeafened,
  };

  /// A message's and a mention's sound are the notification's, which only
  /// a Linux desktop takes from us; other systems play their own.
  bool get isNotification => this == message || this == mention;
}

/// The scheme picked on this device.
final soundScheme = ValueNotifier(SoundScheme.classic);

/// The sounds swapped for a file of the user's own, on this device.
final ownSounds = ValueNotifier<Set<MiscordSound>>(const {});

const _schemeKey = 'sound_scheme';

/// Where tests keep the user's own sounds and the notifications' copies,
/// instead of the real config and cache folders.
@visibleForTesting
Directory? soundFoldersForTests;

Future<Directory> _ownDir() async => Directory('${(soundFoldersForTests ?? await Dirs.config()).path}/sounds');

Future<Directory> _cacheDir() async => Directory('${(soundFoldersForTests ?? await Dirs.cache()).path}/sound-cache');

/// Tells the core the scheme and the user's own sounds, as the app starts.
Future<void> loadSoundScheme() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_schemeKey);
    soundScheme.value = SoundScheme.values.firstWhere((s) => s.name == name, orElse: () => SoundScheme.classic);
    rust.setSoundScheme(scheme: soundScheme.value.name);
    final dir = await _ownDir();
    final own = <MiscordSound>{};
    for (final sound in MiscordSound.values) {
      final file = File('${dir.path}/${sound.name}.wav');
      if (!await file.exists()) continue;
      try {
        rust.setOwnSound(sound: sound.name, wav: await file.readAsBytes());
        own.add(sound);
      } catch (e) {
        debugPrint('own sound ${sound.name}: $e');
      }
    }
    ownSounds.value = own;
  } catch (e) {
    debugPrint('sound scheme: $e');
  }
}

Future<void> chooseSoundScheme(SoundScheme scheme) async {
  soundScheme.value = scheme;
  rust.setSoundScheme(scheme: scheme.name);
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_schemeKey, scheme.name);
}

/// Plays [data], a sound file called [filename], for [sound] from now on,
/// cut to five seconds. Throws when it isn't a sound that can be read.
Future<void> useOwnSound(MiscordSound sound, Uint8List data, String filename) async {
  final wav = await rust.ownSoundFile(data: data, filename: filename);
  rust.setOwnSound(sound: sound.name, wav: wav);
  final dir = await _ownDir();
  await dir.create(recursive: true);
  await File('${dir.path}/${sound.name}.wav').writeAsBytes(wav, flush: true);
  ownSounds.value = {...ownSounds.value, sound};
}

/// Plays the scheme's [sound] again.
Future<void> dropOwnSound(MiscordSound sound) async {
  rust.setOwnSound(sound: sound.name);
  ownSounds.value = {...ownSounds.value}..remove(sound);
  final file = File('${(await _ownDir()).path}/${sound.name}.wav');
  if (await file.exists()) await file.delete();
}

/// Plays [sound] once as it plays now, or as [scheme] makes it.
void previewSound(MiscordSound sound, {SoundScheme? scheme}) {
  try {
    rust.previewSound(sound: sound.name, scheme: scheme?.name);
  } catch (e) {
    debugPrint('preview ${sound.name}: $e');
  }
}

/// Whether [sound] is the desktop's own: a message's or a mention's in
/// Classic, unless swapped for the user's.
bool desktopsOwn(MiscordSound sound) =>
    sound.isNotification && soundScheme.value == SoundScheme.classic && !ownSounds.value.contains(sound);

/// What a Linux notification for a message or mention plays: the desktop's
/// own sound (null path, not silent), a file of ours, or nothing (silent).
Future<({String? file, bool silent})> notificationSound({required bool mention}) async {
  final sound = mention ? MiscordSound.mention : MiscordSound.message;
  if (desktopsOwn(sound)) return (file: null, silent: false);
  final own = ownSounds.value.contains(sound);
  final wav = rust.soundWav(sound: sound.name);
  if (wav.isEmpty) return (file: null, silent: true);
  // Named for what it is, so a new scheme or file is a new name and the
  // notification server doesn't play one it read before.
  final tag = own ? 'own-${wav.length}' : soundScheme.value.name;
  final file = File('${(await _cacheDir()).path}/${sound.name}-$tag.wav');
  if (!await file.exists()) {
    await file.parent.create(recursive: true);
    await file.writeAsBytes(wav, flush: true);
  }
  return (file: file.path, silent: false);
}
