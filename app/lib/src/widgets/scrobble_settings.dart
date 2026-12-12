/// Scrobbling: what this computer plays, told to ListenBrainz (or a server
/// speaking its API) as it's heard. The token is sealed in the account by
/// the core, so it's never shown here, only who it is.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'server_setup.dart' show FieldLabel, SetupDialog, WorkingButton;

/// Where we scrobble, and changing it.
abstract class Scrobbling {
  Stream<ScrobbleView> watch();
  Future<String> connectListenBrainz(String token, String? url);
  Future<void> disconnectListenBrainz();
  Future<void> setSkipPlayers(List<String> players);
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
  Future<void> setSkipPlayers(List<String> players) => client.setScrobbleSkipPlayers(players: players);
}

class ScrobbleSettings extends StatefulWidget {
  const ScrobbleSettings({super.key, required this.scrobbling});

  final Scrobbling scrobbling;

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
    final about = !connected
        ? 'Not connected'
        : [
            'Connected as ${view?.listenbrainzUser ?? 'you'}',
            if (view?.listenbrainzUrl case final url?) 'on $url',
          ].join(' ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        title('Scrobbling'),
        const SizedBox(height: 2),
        detail(
          'What this computer plays, told to ListenBrainz as you listen, whether or not it\'s shared. Each of your '
          'devices tells what it plays itself, so nothing counts twice. A track counts once it\'s played for half '
          'its length or four minutes; ones under 30 seconds don\'t. Your token is kept encrypted in your account, '
          'for your other devices.',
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
          title: Text('ListenBrainz', style: TextStyle(color: c.text)),
          subtitle: Text(
            [
              about,
              if (view?.listenbrainzRejected ?? false) 'The token stopped working: connect again',
              if (waiting > 0) '$waiting ${waiting == 1 ? 'listen' : 'listens'} waiting to send',
            ].join(' · '),
            style: TextStyle(color: c.textMuted),
          ),
          trailing: !ready
              ? null
              : connected && !view.listenbrainzRejected
              ? TextButton(
                  onPressed: () => _try(widget.scrobbling.disconnectListenBrainz),
                  child: const Text('Disconnect'),
                )
              : TextButton(onPressed: _connect, child: const Text('Connect')),
        ),
        if (_error case final error?) Text(error, style: TextStyle(color: c.mention)),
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
                  hintText: 'A player, as it names itself',
                  hintStyle: TextStyle(color: c.textFaint),
                ),
                onSubmitted: (_) => _skip(),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(onPressed: ready ? _skip : null, child: const Text('Add')),
          ],
        ),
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
      title: 'Connect ListenBrainz',
      subtitle: 'Your token is on listenbrainz.org, under Settings',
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
              hintText: 'Paste it here',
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
          Text(
            'For Maloja, Koito or another server that takes ListenBrainz\'s scrobbles, its API\'s address.',
            style: TextStyle(color: c.textMuted, height: 1.3),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        WorkingButton(label: 'Connect', working: _working, onPressed: _token.text.trim().isEmpty ? null : _connect),
      ],
    );
  }
}
