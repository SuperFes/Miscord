import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'rust/api/desktop.dart';
import 'timeline/now_playing.dart' show NowPlaying, PlayingMedia, mediaPlayersReady;
import 'rust/api/types.dart' show ChannelKind, PresenceStatus, ServerList;
import 'l10n.dart';

/// Miscord on the desktop: our own API for scripts and shortcuts, and the
/// desktop's goings-on followed. Linux and Windows.
bool get desktopSupported => Platform.isLinux || Platform.isWindows;

/// A setting of this device's, kept as it's changed.
class DevicePref<T> extends ValueNotifier<T> {
  DevicePref(this.key, super.value, {required this.read, required this.write});

  final String key;
  final T? Function(SharedPreferences prefs, String key) read;
  final Future<void> Function(SharedPreferences prefs, String key, T value) write;

  Future<void> load(SharedPreferences prefs) async {
    try {
      if (read(prefs, key) case final saved?) value = saved;
    } catch (e) {
      debugPrint('$key: $e');
    }
  }

  Future<void> set(T next) async {
    value = next;
    try {
      await write(await SharedPreferences.getInstance(), key, next);
    } catch (e) {
      debugPrint('$key: $e');
    }
  }
}

DevicePref<bool> _flag(String key, bool on) =>
    DevicePref(key, on, read: (p, k) => p.getBool(k), write: (p, k, v) => p.setBool(k, v));

/// What's done while the phone rings or is in a call.
enum PhoneAction {
  nothing,

  /// Muted in a voice call.
  mute,

  /// Muted and deafened in a voice call.
  muteAndDeafen,

  /// "On the phone" as our status, unless one's set already.
  status,
}

/// Settings → Desktop.
abstract final class DesktopPrefs {
  /// Programs here may use our API (`miscord-ctl`, D-Bus, the pipe).
  static final api = _flag('desktop.api', true);

  /// The screen saver and sleep held off during calls.
  static final awake = _flag('desktop.awake', true);

  /// What the phone's calls do, through KDE Connect.
  static final phone = DevicePref<PhoneAction>(
    'desktop.phone',
    PhoneAction.mute,
    read: (p, k) => PhoneAction.values.asNameMap()[p.getString(k)],
    write: (p, k, v) => p.setString(k, v.name),
  );

  /// Ours follows the desktop's Do Not Disturb.
  static final followQuiet = _flag('desktop.follow_quiet', true);

  /// The desktop's follows ours (Plasma).
  static final shareQuiet = _flag('desktop.share_quiet', false);

  /// Locking the screen makes us idle at once.
  static final idleOnLock = _flag('desktop.idle_on_lock', true);

  /// What's playing here, and the call, in the desktop's media controls
  /// (Linux).
  static final mediaControls = _flag('desktop.media_controls', true);

  /// Rooms and people found from Plasma's search.
  static final runner = _flag('desktop.runner', true);

  static List<Listenable> get all => [api, awake, phone, followQuiet, shareQuiet, idleOnLock, mediaControls, runner];

  /// As the core takes them.
  static DesktopSettings get settings => DesktopSettings(
    api: api.value,
    awake: awake.value,
    phone: phone.value != PhoneAction.nothing,
    followQuiet: followQuiet.value,
    shareQuiet: shareQuiet.value,
    idleOnLock: idleOnLock.value,
    mediaControls: mediaControls.value,
    runner: runner.value,
  );

  static Future<void>? _loaded;

  /// Reads them once.
  static Future<void> load() => _loaded ??= () async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await api.load(prefs);
      await awake.load(prefs);
      await phone.load(prefs);
      await followQuiet.load(prefs);
      await shareQuiet.load(prefs);
      await idleOnLock.load(prefs);
      await mediaControls.load(prefs);
      await runner.load(prefs);
    } catch (e) {
      debugPrint('desktop settings: $e');
    }
  }();
}

/// What a home screen does with what the API asks, as its own controls
/// would.
abstract interface class DesktopControls {
  void mute(bool? on);
  void deafen(bool? on);
  void talk(bool on);
  void leave();
  void status(String status);
  void playing(String? name, String? details);
  void open(String room, {String? token});
  void call(String room);
  void show();

  /// The phone rang ([on]) or its call's over, as KDE Connect says.
  void phone(bool on, String caller);

  /// The desktop's Do Not Disturb went on or off.
  void desktopQuiet(bool on);

  /// The screen was locked, or unlocked.
  void locked(bool on);

  /// The desktop's media controls: play what's playing here (`true`),
  /// pause it, or the other way (null).
  void media(bool? play);
}

/// Miscord on the desktop while a home screen is up: what our API asks
/// and what the desktop does go to [controls], and [tell] says how things
/// stand, as Settings → Desktop say.
class DesktopApi {
  DesktopApi(this.controls, {this.backend = const RustDesktopBackend()}) {
    unawaited(DesktopPrefs.load().then((_) => _start()));
  }

  final DesktopControls controls;
  final DesktopBackend backend;
  StreamSubscription<DesktopCommand>? _sub;
  DesktopState? _told;
  bool _disposed = false;

  void _start() {
    if (_disposed) return;
    try {
      _sub = backend.start(DesktopPrefs.settings).listen(answer, onError: (Object e) => debugPrint('desktop: $e'));
    } catch (e) {
      // Without the core, as in tests.
      debugPrint('desktop: $e');
      return;
    }
    for (final pref in DesktopPrefs.all) {
      pref.addListener(_settingsChanged);
    }
    if (_told case final told?) backend.setState(told);
    if (_rooms case final rooms?) backend.setRooms(rooms);
    if (mediaPlayersReady) _media = _MediaReport(NowPlaying.instance, backend.setMedia);
  }

  _MediaReport? _media;

  void _settingsChanged() => backend.setSettings(DesktopPrefs.settings);

  /// Does what was asked.
  @visibleForTesting
  void answer(DesktopCommand c) {
    switch (c) {
      case DesktopCommand_Mute(:final on_):
        controls.mute(on_);
      case DesktopCommand_Deafen(:final on_):
        controls.deafen(on_);
      case DesktopCommand_Talk(:final on_):
        controls.talk(on_);
      case DesktopCommand_Leave():
        controls.leave();
      case DesktopCommand_Status(:final status):
        controls.status(status);
      case DesktopCommand_Playing(:final name, :final details):
        controls.playing(name, details);
      case DesktopCommand_StopPlaying():
        controls.playing(null, null);
      case DesktopCommand_Open(:final room):
        controls.open(room);
      case DesktopCommand_Call(:final room):
        controls.call(room);
      case DesktopCommand_Show():
        controls.show();
      case DesktopCommand_Phone(:final on_, :final caller):
        controls.phone(on_, caller);
      case DesktopCommand_DesktopQuiet(:final on_):
        controls.desktopQuiet(on_);
      case DesktopCommand_Locked(:final on_):
        controls.locked(on_);
      case DesktopCommand_Media(:final play):
        controls.media(play);
      case DesktopCommand_Found(:final room, :final token):
        controls.open(room, token: token);
    }
  }

  /// How things stand now.
  void tell(DesktopState state) {
    if (state == _told) return;
    _told = state;
    if (_sub != null) backend.setState(state);
  }

  /// The rooms and DMs there are, for Plasma's search.
  void rooms(List<DesktopRoom> rooms) {
    if (listEquals(rooms, _rooms)) return;
    _rooms = rooms;
    if (_sub != null) backend.setRooms(rooms);
  }

  List<DesktopRoom>? _rooms;

  /// Something that happened: a mention, a DM, a ring.
  void event(String kind, Map<String, String> details) {
    if (_sub == null) return;
    backend.tell(kind, details);
  }

  void dispose() {
    _disposed = true;
    _media?.dispose();
    for (final pref in DesktopPrefs.all) {
      pref.removeListener(_settingsChanged);
    }
    if (_sub != null) {
      unawaited(_sub?.cancel());
      _sub = null;
      backend.stop();
    }
  }
}

/// Every channel, DM and room in [list], for Plasma's search.
List<DesktopRoom> desktopRooms(ServerList list) => [
  for (final server in list.servers)
    for (final ch in [...server.channels, ...server.categories.expand((c) => c.channels)])
      if (ch.joined)
        DesktopRoom(
          id: ch.roomId,
          name: ch.kind == ChannelKind.voice ? ch.name ?? words.voice : '#${ch.name ?? 'channel'}',
          place: server.name ?? words.server,
          direct: false,
        ),
  for (final dm in list.directMessages)
    DesktopRoom(id: dm.roomId, name: dm.name ?? words.directMessage, place: words.directMessage, direct: true),
  for (final room in list.orphans)
    DesktopRoom(id: room.roomId, name: room.name ?? words.room, place: words.miscord, direct: false),
];

/// The phone rang, or its call's over: muted (and deafened) in our call,
/// or "On the phone", as chosen; put back after, unless changed meanwhile.
class PhoneCalls {
  PhoneCalls({
    required this.inCall,
    required this.muted,
    required this.deafened,
    required this.setMuted,
    required this.setDeafened,
    required this.setStatus,
  });

  final bool Function() inCall;
  final bool Function() muted;
  final bool Function() deafened;
  final void Function(bool) setMuted;
  final void Function(bool) setDeafened;

  /// "On the phone" said, or taken off.
  final void Function(bool) setStatus;

  /// What the phone's call changed, to put back once it's over.
  ({bool muted, bool deafened, bool status})? _changed;

  void phone(bool on, PhoneAction action) {
    if (on) {
      if (_changed != null) return;
      var (mutedNow, deafenedNow, status) = (false, false, false);
      if (inCall()) {
        if (action == PhoneAction.muteAndDeafen && !deafened()) {
          setDeafened(true);
          deafenedNow = true;
        }
        if ((action == PhoneAction.mute || action == PhoneAction.muteAndDeafen) && !muted()) {
          setMuted(true);
          mutedNow = true;
        }
      }
      if (action == PhoneAction.status) {
        status = true;
        setStatus(true);
      }
      _changed = (muted: mutedNow, deafened: deafenedNow, status: status);
      return;
    }
    final changed = _changed;
    _changed = null;
    if (changed == null) return;
    if (changed.deafened && deafened()) setDeafened(false);
    if (changed.muted && muted()) setMuted(false);
    if (changed.status) setStatus(false);
  }
}

/// Ours following the desktop's Do Not Disturb: on with it, and back to
/// what it was after, unless it was changed meanwhile.
class QuietFollower {
  QuietFollower({required this.status, required this.setStatus});

  final PresenceStatus Function() status;
  final Future<void> Function(PresenceStatus) setStatus;

  /// Ours before the desktop's put it on.
  PresenceStatus? _before;

  void desktop(bool on) {
    if (on) {
      if (status() == PresenceStatus.busy) return;
      _before = status();
      unawaited(setStatus(PresenceStatus.busy));
      return;
    }
    final before = _before;
    _before = null;
    if (before != null && status() == PresenceStatus.busy) unawaited(setStatus(before));
  }
}

/// What's playing here, told to the core as it starts, pauses and ends.
class _MediaReport {
  _MediaReport(this._now, this._tell) {
    _now.addListener(_follow);
    _follow();
  }

  final NowPlaying _now;
  final void Function(DesktopMedia?) _tell;
  PlayingMedia? _following;
  final _subs = <StreamSubscription<Object>>[];

  void _follow() {
    final current = _now.current;
    if (current == _following) return;
    for (final sub in _subs) {
      unawaited(sub.cancel());
    }
    _subs.clear();
    _following = current;
    if (current != null) {
      _subs
        ..add(current.player.stream.playing.listen((_) => _report()))
        ..add(current.player.stream.duration.listen((_) => _report()));
    }
    _report();
  }

  void _report() {
    final current = _following;
    if (current == null) return _tell(null);
    final state = current.player.state;
    _tell(
      DesktopMedia(
        title: current.filename,
        playing: state.playing,
        lengthMs: BigInt.from(state.duration.inMilliseconds),
        positionMs: BigInt.from(state.position.inMilliseconds),
      ),
    );
  }

  void dispose() {
    _now.removeListener(_follow);
    for (final sub in _subs) {
      unawaited(sub.cancel());
    }
    _tell(null);
  }
}

/// The core's side of the API; a fake in tests.
abstract interface class DesktopBackend {
  Stream<DesktopCommand> start(DesktopSettings settings);
  void setSettings(DesktopSettings settings);
  void setMedia(DesktopMedia? media);
  void setRooms(List<DesktopRoom> rooms);
  void stop();
  void setState(DesktopState state);
  void tell(String kind, Map<String, String> details);
}

class RustDesktopBackend implements DesktopBackend {
  const RustDesktopBackend();

  @override
  Stream<DesktopCommand> start(DesktopSettings settings) => startDesktop(settings: settings);

  @override
  void setSettings(DesktopSettings settings) => setDesktopSettings(settings: settings);

  @override
  void setMedia(DesktopMedia? media) => setDesktopMedia(media: media);

  @override
  void setRooms(List<DesktopRoom> rooms) => setDesktopRooms(rooms: rooms);

  @override
  void stop() => stopDesktop();

  @override
  void setState(DesktopState state) => setDesktopState(state: state);

  @override
  void tell(String kind, Map<String, String> details) => tellDesktop(
    kind: kind,
    details: [for (final MapEntry(:key, :value) in details.entries) DesktopDetail(key: key, value: value)],
  );
}
