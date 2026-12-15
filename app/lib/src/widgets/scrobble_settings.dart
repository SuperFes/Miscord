/// Scrobbling: what this computer plays, told to ListenBrainz or Last.fm
/// (or a server speaking either's API) as it's heard, and what they say is
/// playing shown as ours while nothing plays here. Tokens and keys are
/// sealed in the account by the core, so they're never shown here, only
/// who it is.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../errors.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../jobs.dart' show LeaveGuard;
import '../theme.dart';
import 'server_setup.dart' show FieldLabel, SetupDialog, WorkingButton;
import '../l10n.dart';

/// Where we scrobble, and changing it.
abstract class Scrobbling {
  Stream<ScrobbleView> watch();
  Future<String> connectListenBrainz(String token, String? url);
  Future<void> disconnectListenBrainz();

  /// The page where Last.fm asks to let Miscord in.
  Future<String> beginLastFm(String key, String secret, String? url);

  /// Who approved it, once they have.
  Future<String?> finishLastFm();
  Future<void> disconnectLastFm();
  Future<void> setShowHeard(bool on);
  Future<void> setSkipPlayers(List<String> players);

  /// Opens [url] in the browser.
  Future<void> open(Uri url);
}

/// [Scrobbling] through the core.
class ClientScrobbling implements Scrobbling {
  const ClientScrobbling(this.client);

  final MiscordClient client;

  @override
  Stream<ScrobbleView> watch() => client.watchScrobbling();

  @override
  Future<String> connectListenBrainz(String token, String? url) => client.connectListenbrainz(token: token, url: url);

  @override
  Future<void> disconnectListenBrainz() => client.disconnectListenbrainz();

  @override
  Future<String> beginLastFm(String key, String secret, String? url) =>
      client.beginLastfm(key: key, secret: secret, url: url);

  @override
  Future<String?> finishLastFm() => client.finishLastfm();

  @override
  Future<void> disconnectLastFm() => client.disconnectLastfm();

  @override
  Future<void> setShowHeard(bool on) => client.setScrobbleShowHeard(on_: on);

  @override
  Future<void> setSkipPlayers(List<String> players) => client.setScrobbleSkipPlayers(players: players);

  @override
  Future<void> open(Uri url) => launchUrl(url, mode: LaunchMode.externalApplication);
}

class ScrobbleSettings extends StatefulWidget {
  const ScrobbleSettings({super.key, required this.scrobbling, this.playersHere = true});

  final Scrobbling scrobbling;

  /// Whether this device sees what its players play (computers, not
  /// phones), so scrobbles.
  final bool playersHere;

  @override
  State<ScrobbleSettings> createState() => _ScrobbleSettingsState();
}

class _ScrobbleSettingsState extends State<ScrobbleSettings> {
  ScrobbleView? _view;
  late final StreamSubscription<ScrobbleView> _sub;
  final _adding = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _sub = widget.scrobbling.watch().listen((view) {
      if (mounted) setState(() => _view = view);
    }, onError: (Object e) => debugPrint('scrobbling: $e'));
  }

  @override
  void dispose() {
    _sub.cancel();
    _adding.dispose();
    super.dispose();
  }

  Future<void> _try(Future<void> Function() change) async {
    setState(() => _error = null);
    try {
      await change();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _connect() async {
    await showDialog<String>(
      context: context,
      builder: (_) => ListenBrainzDialog(scrobbling: widget.scrobbling),
    );
  }

  Future<void> _connectLastFm() async {
    await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => LastFmDialog(scrobbling: widget.scrobbling),
    );
  }

  void _skip() {
    final view = _view;
    final name = _adding.text.trim();
    if (view == null || name.isEmpty) return;
    _adding.clear();
    if (view.skipPlayers.any((p) => p.toLowerCase() == name.toLowerCase())) return;
    _try(() => widget.scrobbling.setSkipPlayers([...view.skipPlayers, name]));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final view = _view;
    Text title(String text) => Text(
      text,
      style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
    );
    Text detail(String text) => Text(text, style: TextStyle(color: c.textMuted, height: 1.3));
    final ready = view != null && !view.locked;
    final connected = view?.listenbrainzConnected ?? false;
    final waiting = view?.waiting ?? 0;
    String listens(int n) => '$n ${n == 1 ? 'listen' : 'listens'} waiting to send';
    final about = !connected
        ? 'Not connected'
        : [
            'Connected as ${view?.listenbrainzUser ?? 'you'}',
            if (view?.listenbrainzUrl case final url?) 'on $url',
          ].join(' ');
    final lastFm = view?.lastfmConnected ?? false;
    final lastFmWaiting = view?.lastfmWaiting ?? 0;
    final lastFmAbout = !lastFm
        ? 'Not connected'
        : ['Connected as ${view?.lastfmUser ?? 'you'}', if (view?.lastfmUrl case final url?) 'on $url'].join(' ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        title('Scrobbling'),
        const SizedBox(height: 2),
        detail(
          widget.playersHere
              ? 'What this computer plays, told to ListenBrainz or Last.fm as you listen, whether or not it\'s '
                    'shared. Each of your devices tells what it plays itself, so nothing counts twice. A track counts '
                    'once it\'s played for half its length or four minutes; ones under 30 seconds don\'t. What you '
                    'connect is kept encrypted in your account, for your other devices.'
              : 'Your computers tell ListenBrainz or Last.fm what they play. This phone can\'t see what other apps '
                    'play, so it doesn\'t scrobble, but it can show what your scrobbler says you\'re playing. What you '
                    'connect is kept encrypted in your account, for your other devices.',
        ),
        if (view?.locked ?? false) ...[
          const SizedBox(height: 8),
          detail(
            'This device doesn\'t have the key to your scrobbling yet: open Miscord on another of your devices, or '
            'enter your recovery key, and it gets it.',
          ),
        ],
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.graphic_eq_rounded, color: c.textMuted),
          title: Text(context.l.listenbrainz, style: TextStyle(color: c.text)),
          subtitle: Text(
            [
              about,
              if (view?.listenbrainzRejected ?? false) 'The token stopped working: connect again',
              if (waiting > 0) listens(waiting),
            ].join(' · '),
            style: TextStyle(color: c.textMuted),
          ),
          trailing: !ready
              ? null
              : connected && !view.listenbrainzRejected
              ? TextButton(
                  onPressed: () => _try(widget.scrobbling.disconnectListenBrainz),
                  child: Text(context.l.disconnect),
                )
              : TextButton(onPressed: _connect, child: Text(context.l.connect)),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.radio_rounded, color: c.textMuted),
          title: Text(context.l.lastFm, style: TextStyle(color: c.text)),
          subtitle: Text(
            [
              lastFmAbout,
              if (view?.lastfmRejected ?? false) 'Last.fm stopped taking it: connect again',
              if (lastFmWaiting > 0) listens(lastFmWaiting),
            ].join(' · '),
            style: TextStyle(color: c.textMuted),
          ),
          trailing: !ready
              ? null
              : lastFm && !view.lastfmRejected
              ? TextButton(onPressed: () => _try(widget.scrobbling.disconnectLastFm), child: Text(context.l.disconnect))
              : TextButton(onPressed: _connectLastFm, child: Text(context.l.connect)),
        ),
        if (_error case final error?) Text(error, style: TextStyle(color: c.mention)),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: view?.showHeard ?? false,
          onChanged: ready && (connected || lastFm) ? (on) => _try(() => widget.scrobbling.setShowHeard(on)) : null,
          title: Text(context.l.showWhatYourScrobblerSays, style: TextStyle(color: c.text)),
          subtitle: Text(
            'While nothing plays on ${widget.playersHere ? 'this computer' : 'this device'}, what ListenBrainz or '
            'Last.fm says you\'re playing now (from a scrobbler on your phone, say) is shared as what you\'re '
            'playing, if music is.',
            style: TextStyle(color: c.textMuted, height: 1.3),
          ),
        ),
        if (widget.playersHere) ...[
          const SizedBox(height: 12),
          title('Left to the player'),
          const SizedBox(height: 2),
          detail('Players that scrobble on their own, such as Amarok or Spotify when they\'re connected themselves.'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final name in view?.skipPlayers ?? const <String>[])
                InputChip(
                  label: Text(name),
                  onDeleted: ready
                      ? () => _try(() => widget.scrobbling.setSkipPlayers([...view.skipPlayers]..remove(name)))
                      : null,
                  deleteButtonTooltipMessage: 'Scrobble $name here',
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _adding,
                  enabled: ready,
                  style: TextStyle(color: c.text),
                  decoration: InputDecoration(
                    hintText: context.l.aPlayerAsItNamesItself,
                    hintStyle: TextStyle(color: c.textFaint),
                  ),
                  onSubmitted: (_) => _skip(),
                ),
              ),
              const SizedBox(width: 8),
              TextButton(onPressed: ready ? _skip : null, child: Text(context.l.add2)),
            ],
          ),
        ],
      ],
    );
  }
}

/// Connecting ListenBrainz: the token from its settings, and a server
/// when it's another speaking its API.
class ListenBrainzDialog extends StatefulWidget {
  const ListenBrainzDialog({super.key, required this.scrobbling});

  final Scrobbling scrobbling;

  @override
  State<ListenBrainzDialog> createState() => _ListenBrainzDialogState();
}

class _ListenBrainzDialogState extends State<ListenBrainzDialog> {
  final _token = TextEditingController();
  final _server = TextEditingController();
  bool _working = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _token.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _token.dispose();
    _server.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    if (_token.text.trim().isEmpty || _working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final server = _server.text.trim();
      final who = await widget.scrobbling.connectListenBrainz(_token.text.trim(), server.isEmpty ? null : server);
      if (mounted) Navigator.pop(context, who);
    } catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SetupDialog(
      title: context.l.connectListenbrainz,
      subtitle: context.l.yourTokenIsOnListenbrainzOrg,
      error: _error,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FieldLabel('Token'),
          TextField(
            controller: _token,
            autofocus: true,
            obscureText: true,
            style: TextStyle(color: c.text),
            decoration: InputDecoration(
              hintText: context.l.pasteItHere,
              hintStyle: TextStyle(color: c.textFaint),
            ),
            onSubmitted: (_) => _connect(),
          ),
          const SizedBox(height: 16),
          const FieldLabel('Server (if not ListenBrainz)'),
          TextField(
            controller: _server,
            style: TextStyle(color: c.text),
            decoration: InputDecoration(
              hintText: 'https://api.listenbrainz.org',
              hintStyle: TextStyle(color: c.textFaint),
            ),
            onSubmitted: (_) => _connect(),
          ),
          const SizedBox(height: 6),
          Text(context.l.forMalojaKoitoOrAnotherServer, style: TextStyle(color: c.textMuted, height: 1.3)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
        WorkingButton(
          label: context.l.connect,
          working: _working,
          onPressed: _token.text.trim().isEmpty ? null : _connect,
        ),
      ],
    );
  }
}

/// Connecting Last.fm: the API key and secret the user made there (as each
/// app needs its own), then approving Miscord on Last.fm's page, which is
/// looked for until it's done.
class LastFmDialog extends StatefulWidget {
  const LastFmDialog({super.key, required this.scrobbling, this.every = const Duration(seconds: 3)});

  final Scrobbling scrobbling;

  /// How often to look whether it's been approved.
  final Duration every;

  @override
  State<LastFmDialog> createState() => _LastFmDialogState();
}

class _LastFmDialogState extends State<LastFmDialog> {
  final _key = TextEditingController();
  final _secret = TextEditingController();
  final _server = TextEditingController();
  bool _working = false;
  String? _error;

  /// The page it's approved on, once begun.
  Uri? _page;
  Timer? _looking;

  @override
  void initState() {
    super.initState();
    _key.addListener(() => setState(() {}));
    _secret.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _looking?.cancel();
    _key.dispose();
    _secret.dispose();
    _server.dispose();
    super.dispose();
  }

  bool get _filled => _key.text.trim().isNotEmpty && _secret.text.trim().isNotEmpty;

  Future<void> _begin() async {
    if (!_filled || _working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final server = _server.text.trim();
      final page = Uri.parse(
        await widget.scrobbling.beginLastFm(_key.text.trim(), _secret.text.trim(), server.isEmpty ? null : server),
      );
      if (!mounted) return;
      setState(() {
        _working = false;
        _page = page;
      });
      await widget.scrobbling.open(page);
      _looking = Timer.periodic(widget.every, (_) => _look());
    } catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _error = errorText(e);
        });
      }
    }
  }

  bool _asking = false;

  Future<void> _look() async {
    if (_asking) return;
    _asking = true;
    try {
      final who = await widget.scrobbling.finishLastFm();
      if (who != null && mounted) {
        _looking?.cancel();
        Navigator.pop(context, who);
      }
    } catch (e) {
      _looking?.cancel();
      if (mounted) {
        setState(() {
          _page = null;
          _error = errorText(e);
        });
      }
    } finally {
      _asking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Text note(String text) => Text(text, style: TextStyle(color: c.textMuted, height: 1.3));
    final page = _page;
    // Waiting on the browser: closing by accident would lose the sign-in.
    return LeaveGuard(
      running: _working || page != null,
      title: context.l.stopConnectingLastFm,
      body: context.l.ifYouveApprovedMiscordOnLast,
      onStop: () => _looking?.cancel(),
      child: _dialog(context, c, note, page),
    );
  }

  Widget _dialog(BuildContext context, MiscordColors c, Text Function(String) note, Uri? page) {
    return SetupDialog(
      title: context.l.connectLastFm,
      subtitle: page == null ? 'With an API key of your own' : 'Approve Miscord on Last.fm',
      error: _error,
      body: page != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                note(
                  'Last.fm\'s page is open in your browser: choose "Yes, allow access" there, and this finishes by '
                  'itself.',
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    const SizedBox(width: 12),
                    Expanded(child: note('Waiting for Last.fm')),
                    TextButton(onPressed: () => widget.scrobbling.open(page), child: Text(context.l.openItAgain)),
                  ],
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                note(
                  'Last.fm lets each app in with a key of its own. Make one at last.fm/api/account/create: any name '
                  'and description will do, and the callback can be left empty.',
                ),
                const SizedBox(height: 16),
                const FieldLabel('API key'),
                TextField(
                  controller: _key,
                  autofocus: true,
                  style: TextStyle(color: c.text),
                  decoration: InputDecoration(
                    hintText: context.l.pasteItHere,
                    hintStyle: TextStyle(color: c.textFaint),
                  ),
                  onSubmitted: (_) => _begin(),
                ),
                const SizedBox(height: 16),
                const FieldLabel('Shared secret'),
                TextField(
                  controller: _secret,
                  obscureText: true,
                  style: TextStyle(color: c.text),
                  decoration: InputDecoration(
                    hintText: context.l.pasteItHere,
                    hintStyle: TextStyle(color: c.textFaint),
                  ),
                  onSubmitted: (_) => _begin(),
                ),
                const SizedBox(height: 16),
                const FieldLabel('Server (if not Last.fm)'),
                TextField(
                  controller: _server,
                  style: TextStyle(color: c.text),
                  decoration: InputDecoration(
                    hintText: 'https://ws.audioscrobbler.com/2.0',
                    hintStyle: TextStyle(color: c.textFaint),
                  ),
                  onSubmitted: (_) => _begin(),
                ),
                const SizedBox(height: 6),
                note('For Libre.fm or another server that speaks Last.fm\'s API, its API\'s address.'),
              ],
            ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
        if (page == null)
          WorkingButton(label: context.l.continueLabel, working: _working, onPressed: _filled ? _begin : null),
      ],
    );
  }
}
