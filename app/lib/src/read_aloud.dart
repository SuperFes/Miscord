import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n.dart';
import 'rust/api/speech.dart' as core;
import 'rust/api/types.dart' show DownloadProgress;
import 'streamer_mode.dart';

export 'rust/api/speech.dart' show PiperVoice, SpeechVoice, SpokenMessage;
export 'rust/api/types.dart' show DownloadProgress;

/// The system's voices: Android's, Apple's, Windows', or speech-dispatcher's
/// on Linux. They speak on the device; no text leaves it.
abstract class Voices {
  Future<bool> available();

  /// For `language` ("en"), or all of them.
  Future<List<core.SpeechVoice>> voices(String? language);

  /// Says it after what's being said; [rate] 1 is the voice's own pace.
  Future<bool> speak(String text, String? voice, double rate);
  Future<void> stop();

  /// Piper's voices to fetch, where they're offered (Linux, Sailfish).
  List<core.PiperVoice> piperVoices();

  Stream<DownloadProgress> fetchPiper(String key);

  Future<void> forgetPiper(String key);

  static Voices forThisSystem() =>
      Platform.isAndroid || Platform.isIOS || Platform.isMacOS ? _ChannelVoices() : _CoreVoices();
}

/// Android's, iOS's and macOS's, through "miscord/speech".
class _ChannelVoices implements Voices {
  static const _channel = MethodChannel('miscord/speech');

  @override
  Future<bool> available() async {
    try {
      return await _channel.invokeMethod<bool>('available') ?? false;
    } on PlatformException catch (_) {
      return false;
    } on MissingPluginException catch (_) {
      return false;
    }
  }

  @override
  Future<List<core.SpeechVoice>> voices(String? language) async {
    try {
      final found = await _channel.invokeListMethod<Map<Object?, Object?>>('voices', language) ?? const [];
      return [
        for (final v in found)
          core.SpeechVoice(
            id: v['id'] as String? ?? '',
            name: v['name'] as String? ?? '',
            language: v['language'] as String? ?? '',
          ),
      ];
    } on PlatformException catch (_) {
      return const [];
    } on MissingPluginException catch (_) {
      return const [];
    }
  }

  @override
  Future<bool> speak(String text, String? voice, double rate) async {
    try {
      return await _channel.invokeMethod<bool>('speak', {'text': text, 'voice': voice, 'rate': rate}) ?? false;
    } on PlatformException catch (_) {
      return false;
    } on MissingPluginException catch (_) {
      return false;
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } on PlatformException catch (_) {
    } on MissingPluginException catch (_) {}
  }

  @override
  List<core.PiperVoice> piperVoices() => const [];

  @override
  Stream<DownloadProgress> fetchPiper(String key) => const Stream.empty();

  @override
  Future<void> forgetPiper(String key) async {}
}

/// Linux's (speech-dispatcher) and Windows', through the core.
class _CoreVoices implements Voices {
  @override
  Future<bool> available() => core.speechAvailable();

  @override
  Future<List<core.SpeechVoice>> voices(String? language) => core.speechVoices(language: language);

  @override
  Future<bool> speak(String text, String? voice, double rate) => core.speak(text: text, voice: voice, rate: rate);

  @override
  Future<void> stop() => core.stopSpeaking();

  @override
  List<core.PiperVoice> piperVoices() => core.piperSupported() ? core.piperVoices() : const [];

  @override
  Stream<DownloadProgress> fetchPiper(String key) => core.fetchPiperVoice(key: key);

  @override
  Future<void> forgetPiper(String key) => core.forgetPiperVoice(key: key);
}

/// Links read aloud: a word for each instead.
final _links = RegExp(r'https?://\S+');

/// Reading aloud: messages sent with `/tts` (read where their channel is
/// open, unless turned off), channels and DMs read aloud as their messages
/// come in, and a message read on asking. Kept on this device.
class ReadAloud extends ChangeNotifier {
  ReadAloud._();

  static final instance = ReadAloud._();

  static const _ttsKey = 'read_aloud.tts';
  static const _namesKey = 'read_aloud.names';
  static const _voiceKey = 'read_aloud.voice';
  static const _rateKey = 'read_aloud.rate';
  static const _roomsKey = 'read_aloud.rooms';
  static const _namesOfKey = 'read_aloud.room_names';

  /// How many lately read are kept, so none is read twice.
  static const _remembered = 64;

  Voices _voices = Voices.forThisSystem();
  Future<bool>? _available;

  bool _tts = true;
  bool _names = true;
  String? _voice;
  double _rate = 1;
  final _rooms = <String>{};

  /// What each room read aloud was called when it was picked.
  final _namesOf = <String, String>{};
  final _read = <String>[];

  /// `/tts` messages are read where their channel is open.
  bool get tts => _tts;

  /// Who sent it is said first.
  bool get names => _names;

  /// The voice picked, or null for the system's own.
  String? get voice => _voice;

  /// 1 is the voice's own pace; 0.5 to 2.
  double get rate => _rate;

  /// The channels and DMs read aloud as their messages come in.
  Set<String> get rooms => Set.unmodifiable(_rooms);

  bool reading(String roomId) => _rooms.contains(roomId);

  /// What `roomId` was called when it was picked to be read, if known.
  String? nameOf(String roomId) => _namesOf[roomId];

  /// Whether there are voices to read with here.
  Future<bool> get available => _available ??= _voices.available();

  Future<List<core.SpeechVoice>> voices(String? language) => _voices.voices(language);

  /// Piper's voices to fetch here, and whether each is here.
  List<core.PiperVoice> piperVoices() {
    try {
      return _voices.piperVoices();
    } catch (e) {
      debugPrint('read aloud: $e');
      return const [];
    }
  }

  /// Fetches a Piper voice; once it's here, it's the one read with if none
  /// was picked.
  Stream<DownloadProgress> fetchPiper(String key) async* {
    await for (final progress in _voices.fetchPiper(key)) {
      if (progress.done) {
        if (_voice == null) await setVoice(piperId(key));
        notifyListeners();
      }
      yield progress;
    }
  }

  /// Deletes a Piper voice; read with the system's if it was the one picked.
  Future<void> forgetPiper(String key) async {
    await _voices.forgetPiper(key);
    if (_voice == piperId(key)) {
      await setVoice(null);
    } else {
      notifyListeners();
    }
  }

  /// What a Piper voice is called among the voices.
  static String piperId(String key) => 'piper:$key';

  @visibleForTesting
  set voicesForTest(Voices voices) {
    _voices = voices;
    _available = null;
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _tts = prefs.getBool(_ttsKey) ?? true;
      _names = prefs.getBool(_namesKey) ?? true;
      _voice = prefs.getString(_voiceKey);
      _rate = (prefs.getDouble(_rateKey) ?? 1).clamp(0.5, 2.0);
      _rooms
        ..clear()
        ..addAll(prefs.getStringList(_roomsKey) ?? const []);
      _namesOf.clear();
      final names = prefs.getStringList(_namesOfKey) ?? const [];
      for (var i = 0; i + 1 < names.length; i += 2) {
        _namesOf[names[i]] = names[i + 1];
      }
    } catch (e) {
      debugPrint('read aloud: $e');
    }
    _tellCore();
    notifyListeners();
  }

  Future<void> setTts(bool on) => _set(() => _tts = on, (p) => p.setBool(_ttsKey, on));

  Future<void> setNames(bool on) => _set(() => _names = on, (p) => p.setBool(_namesKey, on));

  Future<void> setVoice(String? id) =>
      _set(() => _voice = id, (p) => id == null ? p.remove(_voiceKey) : p.setString(_voiceKey, id));

  Future<void> setRate(double rate) {
    final r = rate.clamp(0.5, 2.0).toDouble();
    return _set(() => _rate = r, (p) => p.setDouble(_rateKey, r));
  }

  /// Reads `roomId`'s new messages aloud as they come, or stops; [name]
  /// is what it's called, for the settings.
  Future<void> setReading(String roomId, bool on, {String? name}) async {
    final changed = on ? _rooms.add(roomId) : _rooms.remove(roomId);
    if (!changed) return;
    if (on && name != null) {
      _namesOf[roomId] = name;
    } else if (!on) {
      _namesOf.remove(roomId);
    }
    _tellCore();
    if (!on) unawaited(stop());
    await _set(() {}, (p) async {
      await p.setStringList(_roomsKey, _rooms.toList()..sort());
      return p.setStringList(_namesOfKey, [
        for (final MapEntry(:key, :value) in _namesOf.entries) ...[key, value],
      ]);
    });
  }

  Future<void> _set(void Function() change, Future<Object?> Function(SharedPreferences) keep) async {
    change();
    notifyListeners();
    try {
      await keep(await SharedPreferences.getInstance());
    } catch (e) {
      debugPrint('read aloud: $e');
    }
  }

  void _tellCore() {
    try {
      unawaited(
        core.setReadAloudRooms(roomIds: _rooms.toList()).catchError((Object e) => debugPrint('read aloud: $e')),
      );
    } catch (e) {
      // No core, in tests.
    }
  }

  /// A message come in to be read: one in a room being read aloud, or a
  /// `/tts` one, read if its channel is [open] and those are let be.
  /// DMs aren't read while streamer mode hides messages.
  Future<void> heard(core.SpokenMessage m, {required bool open}) async {
    if (_read.contains(m.eventId)) return;
    final wanted = reading(m.roomId) || (m.tts && _tts && open);
    if (!wanted) return;
    if (m.isDirect && StreamerMode.instance.hiding(StreamerHides.messages)) return;
    _read.add(m.eventId);
    if (_read.length > _remembered) _read.removeAt(0);
    await say(m.body, from: _names ? m.senderName : null);
  }

  /// Reads `text` aloud after what's being read, saying first who it's
  /// [from], with [voice] or the one picked. Whether it was taken.
  Future<bool> say(String text, {String? from, String? voice}) async {
    final plain = text.replaceAll(_links, words.aLink).trim();
    if (plain.isEmpty) return false;
    final spoken = from == null ? plain : words.readAloudSaid(from, plain);
    try {
      return await _voices.speak(spoken, voice ?? _voice, _rate);
    } catch (e) {
      debugPrint('read aloud: $e');
      return false;
    }
  }

  /// Stops reading, and drops what was waiting.
  Future<void> stop() async {
    try {
      await _voices.stop();
    } catch (e) {
      debugPrint('read aloud: $e');
    }
  }

  @visibleForTesting
  void reset() {
    _tts = true;
    _names = true;
    _voice = null;
    _rate = 1;
    _rooms.clear();
    _namesOf.clear();
    _read.clear();
    _voices = Voices.forThisSystem();
    _available = null;
    notifyListeners();
  }
}
