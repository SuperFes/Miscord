import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'jobs.dart';
import 'l10n.dart';
import 'rust/api/activity.dart' as activity;
import 'sailfish.dart';
import 'theme.dart';

/// What streamer mode hides while it's on, each its own choice.
enum StreamerHides {
  /// Matrix IDs, email, server addresses, the recovery key and the log.
  personal,

  /// Invite, call, calendar and webhook links, and stream keys.
  links,

  /// DM previews in the list, and what notifications say.
  messages,
}

/// What turns streamer mode on by itself.
enum StreamerTrigger { screenShare, streamingApp }

/// Streaming apps, by the name their program runs as (any case, without
/// `.exe`), and what to call them.
const streamingApps = {
  'obs': 'OBS',
  'obs64': 'OBS',
  'obs32': 'OBS',
  'obs-studio': 'OBS',
  'streamlabs obs': 'Streamlabs',
  'streamlabs desktop': 'Streamlabs',
  'xsplit.core': 'XSplit',
  'xsplitbroadcaster': 'XSplit',
  'xsplit broadcaster': 'XSplit',
  'twitch studio': 'Twitch Studio',
  'twitchstudio': 'Twitch Studio',
  'prismlivestudio': 'PRISM Live Studio',
  'vmix': 'vMix',
  'vmix64': 'vMix',
  'meld studio': 'Meld Studio',
  'meldstudio': 'Meld Studio',
};

/// The streaming app among [programs] (as `running_programs` names them),
/// if any.
String? streamingAppIn(Iterable<String> programs) {
  for (final p in programs) {
    if (streamingApps[p.toLowerCase()] case final name?) return name;
  }
  return null;
}

/// Streamer mode: while a screen is shared or streamed, Miscord hides what
/// a stream shouldn't show. On by hand, or by itself (or asked first) when
/// you share your screen or a streaming app is running, and off again when
/// that ends, unless it was turned on by hand. Kept on this device.
class StreamerMode extends ChangeNotifier {
  StreamerMode._();

  static final instance = StreamerMode._();

  static const _onKey = 'streamer.on';
  static const _hidesKey = 'streamer.hides';
  static const _triggersKey = 'streamer.triggers';
  static const _askKey = 'streamer.ask';
  static const _quietKey = 'streamer.quiet';

  /// How often running programs are looked at, while that's chosen.
  static const every = Duration(seconds: 15);

  bool _on = false;

  /// Turned on by itself, so it goes off by itself when the stream ends.
  bool _byItself = false;
  Set<StreamerHides> _hides = StreamerHides.values.toSet();
  Set<StreamerTrigger> _triggers = StreamerTrigger.values.toSet();
  bool _ask = false;
  bool _quiet = true;

  /// What's being streamed now: a screen shared or a streaming app's name.
  final _sharing = <Object>{};
  String? _app;

  /// Asked about, and not yet answered: what started.
  String? _asking;
  Timer? _poll;

  /// Loaded by the app, so programs may be looked at (not in tests).
  bool _started = false;

  bool get on => _on;
  Set<StreamerHides> get hides => _hides;
  Set<StreamerTrigger> get triggers => _triggers;

  /// Asking first rather than turning on by itself.
  bool get askFirst => _ask;

  /// No notifications, nor their sounds, while it's on.
  bool get quiet => _quiet;

  /// Whether [what] is hidden now.
  bool hiding(StreamerHides what) => _on && _hides.contains(what);

  /// Whether notifications stay quiet now.
  bool get silencing => _on && _quiet;

  /// The streaming app found running, if that's looked for.
  String? get streamingApp => _app;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _on = prefs.getBool(_onKey) ?? false;
      if (prefs.getStringList(_hidesKey) case final names?) {
        _hides = {for (final n in names) ?StreamerHides.values.asNameMap()[n]};
      }
      if (prefs.getStringList(_triggersKey) case final names?) {
        _triggers = {for (final n in names) ?StreamerTrigger.values.asNameMap()[n]};
      }
      _ask = prefs.getBool(_askKey) ?? false;
      _quiet = prefs.getBool(_quietKey) ?? true;
    } catch (e) {
      debugPrint('streamer mode: $e');
    }
    _started = true;
    _follow();
    notifyListeners();
  }

  /// Turns it on or off by hand, kept across restarts.
  void set(bool on) {
    _byItself = false;
    _asking = null;
    if (on == _on) return;
    _on = on;
    notifyListeners();
    _save((p) => p.setBool(_onKey, on));
  }

  void setHides(StreamerHides what, bool hide) {
    _hides = {..._hides}..remove(what);
    if (hide) _hides.add(what);
    notifyListeners();
    _save((p) => p.setStringList(_hidesKey, [for (final h in _hides) h.name]));
  }

  void setTrigger(StreamerTrigger trigger, bool on) {
    _triggers = {..._triggers}..remove(trigger);
    if (on) _triggers.add(trigger);
    _follow();
    _changed();
    notifyListeners();
    _save((p) => p.setStringList(_triggersKey, [for (final t in _triggers) t.name]));
  }

  void setAskFirst(bool ask) {
    _ask = ask;
    notifyListeners();
    _save((p) => p.setBool(_askKey, ask));
  }

  void setQuiet(bool quiet) {
    _quiet = quiet;
    notifyListeners();
    _save((p) => p.setBool(_quietKey, quiet));
  }

  /// [who] (a call) is sharing its screen, or has stopped.
  void sharingScreen(Object who, bool sharing) {
    final changed = sharing ? _sharing.add(who) : _sharing.remove(who);
    if (changed) _changed();
  }

  /// Running programs found, from the next look or a test.
  @visibleForTesting
  void programsFound(Iterable<String> programs) {
    final app = streamingAppIn(programs);
    if (app == _app) return;
    _app = app;
    _changed();
    notifyListeners();
  }

  /// Why it would be on by itself now, if anything.
  String? get _reason {
    if (_triggers.contains(StreamerTrigger.screenShare) && _sharing.isNotEmpty) return words.youreSharingYourScreen;
    if (_triggers.contains(StreamerTrigger.streamingApp) && _app != null) return words.streamingAppIsRunning(_app!);
    return null;
  }

  void _changed() {
    final reason = _reason;
    if (reason == null) {
      _asking = null;
      if (_byItself) {
        _byItself = false;
        _on = false;
        notifyListeners();
        _save((p) => p.setBool(_onKey, false));
      }
      return;
    }
    if (_on || _asking == reason) return;
    if (_ask) {
      _asking = reason;
      _offer(reason);
      return;
    }
    _turnOnByItself();
  }

  void _turnOnByItself() {
    _asking = null;
    _on = true;
    _byItself = true;
    notifyListeners();
  }

  /// Asks whether to turn it on, on whatever screen is showing.
  void _offer(String reason) {
    final messenger = appMessenger.currentState;
    if (messenger == null) return;
    messenger.showSnackBar(
      SnackBar(
        key: const ValueKey('streamer-ask'),
        content: Text(words.turnOnStreamerModeBecause(reason)),
        duration: const Duration(seconds: 20),
        action: SnackBarAction(
          label: words.turnOn,
          onPressed: () {
            if (_asking != null) _turnOnByItself();
          },
        ),
      ),
    );
  }

  /// Looks at running programs while a streaming app is to be found, on
  /// computers (phones have none to find).
  void _follow() {
    final look =
        _started &&
        _triggers.contains(StreamerTrigger.streamingApp) &&
        (Platform.isLinux || Platform.isWindows) &&
        !isSailfish;
    if (!look) {
      _poll?.cancel();
      _poll = null;
      if (_app != null) {
        _app = null;
        _changed();
      }
      return;
    }
    if (_poll != null) return;
    Future<void> once() async {
      try {
        programsFound(await activity.runningPrograms());
      } catch (e) {
        debugPrint('streamer mode: $e');
      }
    }

    unawaited(once());
    _poll = Timer.periodic(every, (_) => once());
  }

  void _save(Future<void> Function(SharedPreferences prefs) save) {
    SharedPreferences.getInstance().then(save).catchError((Object e) => debugPrint('streamer mode: $e'));
  }

  /// For tests: back to how a fresh install starts.
  @visibleForTesting
  void reset() {
    _poll?.cancel();
    _poll = null;
    _on = false;
    _byItself = false;
    _hides = StreamerHides.values.toSet();
    _triggers = StreamerTrigger.values.toSet();
    _ask = false;
    _quiet = true;
    _sharing.clear();
    _app = null;
    _asking = null;
    notifyListeners();
  }
}

/// Streamer mode for the widgets under it, which build again as it changes.
class StreamerScope extends InheritedNotifier<StreamerMode> {
  StreamerScope({super.key, required super.child}) : super(notifier: StreamerMode.instance);

  /// Whether it's on, building [context] again as that changes.
  static bool isOn(BuildContext context) =>
      (context.dependOnInheritedWidgetOfExactType<StreamerScope>()?.notifier ?? StreamerMode.instance).on;

  /// Whether [what] is hidden now, building [context] again as that changes.
  static bool hides(BuildContext context, StreamerHides what) {
    final mode = context.dependOnInheritedWidgetOfExactType<StreamerScope>()?.notifier ?? StreamerMode.instance;
    return mode.hiding(what);
  }
}

/// A Matrix ID as streamer mode shows it: hidden while personal
/// information is.
String streamerId(BuildContext context, String id) =>
    StreamerScope.hides(context, StreamerHides.personal) ? maskedId(id) : id;

/// [id] with its name and server dotted out.
String maskedId(String id) {
  final sigil = id.isNotEmpty && '@#!+'.contains(id[0]) ? id[0] : '';
  return '$sigil••••••:••••';
}

/// [child], or in its place a "Hidden while streaming" mark while
/// streamer mode hides [what]; tapped, it's shown, there alone, so a QR code
/// or a key can still be used.
class StreamerHidden extends StatefulWidget {
  const StreamerHidden({super.key, required this.what, required this.child, this.compact = false});

  final StreamerHides what;
  final Widget child;

  /// Only the icon and a short word, for a line of text.
  final bool compact;

  @override
  State<StreamerHidden> createState() => _StreamerHiddenState();
}

class _StreamerHiddenState extends State<StreamerHidden> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    if (!StreamerScope.hides(context, widget.what)) {
      _shown = false;
      return widget.child;
    }
    if (_shown) return widget.child;
    final c = context.colors;
    final compact = widget.compact;
    return Tooltip(
      message: context.l.showIt,
      child: Semantics(
        button: true,
        label: context.l.hiddenWhileStreaming,
        child: InkWell(
          key: const ValueKey('streamer-hidden'),
          onTap: () => setState(() => _shown = true),
          customBorder: context.shapes.control(6),
          child: Ink(
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: compact ? 2 : 6),
            decoration: ShapeDecoration(color: c.elevated, shape: context.shapes.control(6)),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.visibility_off_rounded, size: compact ? 14 : 16, color: c.textMuted),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    context.l.hiddenWhileStreaming,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.textMuted, fontSize: compact ? 12 : 13),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
