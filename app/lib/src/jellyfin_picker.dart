/// Picking something from a Jellyfin server to watch together in a call:
/// signing in there, then its libraries, folders and a search, as
/// Jellyfin's own app lays them out. Each viewer streams it with their own
/// sign-in (core: jellyfin.rs).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'errors.dart';
import 'l10n.dart';
import 'rust/api/call_watch.dart';
import 'theme.dart';
import 'watch_together.dart';

/// The Jellyfin side of the watch-together dialog; [onStarted] once
/// something's put on.
class JellyfinPicker extends StatefulWidget {
  const JellyfinPicker({super.key, required this.watch, required this.onStarted});

  final WatchTogether watch;
  final VoidCallback onStarted;

  @override
  State<JellyfinPicker> createState() => _JellyfinPickerState();
}

class _JellyfinPickerState extends State<JellyfinPicker> {
  WatchBackend get _backend => widget.watch.backend;

  List<JellyfinServer>? _servers;
  JellyfinServer? _server;

  /// Signing in to another server, though we have one.
  bool _adding = false;

  /// Where we are in the server: the folders opened, the first a library.
  final _path = <JellyfinItem>[];
  final _search = TextEditingController();
  Timer? _searchSoon;
  List<JellyfinItem>? _items;
  String? _error;

  /// Which listing is the latest asked for, so an older answer is dropped.
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_loadServers());
  }

  @override
  void dispose() {
    _searchSoon?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadServers({JellyfinServer? pick}) async {
    try {
      final servers = await _backend.jellyfinServers();
      if (!mounted) return;
      setState(() {
        _servers = servers;
        _server = pick ?? (servers.contains(_server) ? _server : servers.firstOrNull);
        _adding = false;
        _path.clear();
      });
      if (_server != null) await _list();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _list() async {
    final server = _server;
    if (server == null) return;
    final asked = ++_asked;
    final search = _search.text.trim();
    setState(() {
      _items = null;
      _error = null;
    });
    try {
      final items = await _backend.jellyfinItems(
        server.serverId,
        parent: search.isEmpty ? _path.lastOrNull?.id : null,
        search: search.isEmpty ? null : search,
      );
      if (mounted && asked == _asked) setState(() => _items = items);
    } catch (e) {
      if (mounted && asked == _asked) setState(() => _error = errorText(e));
    }
  }

  void _open(JellyfinItem item) {
    final server = _server;
    if (server == null) return;
    if (item.folder) {
      _search.clear();
      setState(() => _path.add(item));
      unawaited(_list());
    } else {
      widget.watch.startJellyfin(server, item);
      widget.onStarted();
    }
  }

  void _up(int depth) {
    setState(() => _path.removeRange(depth, _path.length));
    unawaited(_list());
  }

  Future<void> _signOut(JellyfinServer server) async {
    try {
      await _backend.jellyfinSignOut(server.serverId);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
      return;
    }
    _server = null;
    await _loadServers();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final servers = _servers;
    if (servers == null) {
      return _error != null
          ? Text(_error!, style: TextStyle(color: c.warning))
          : const Center(
              child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()),
            );
    }
    final server = _server;
    if (server == null || _adding) {
      return JellyfinSignIn(
        backend: _backend,
        onSignedIn: (s) => _loadServers(pick: s),
        onCancel: servers.isEmpty ? null : () => setState(() => _adding = false),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: servers.length > 1
                  ? DropdownButton<JellyfinServer>(
                      value: server,
                      isExpanded: true,
                      underline: const SizedBox.shrink(),
                      items: [for (final s in servers) DropdownMenuItem(value: s, child: Text(s.name))],
                      onChanged: (s) {
                        if (s == null) return;
                        setState(() {
                          _server = s;
                          _path.clear();
                        });
                        unawaited(_list());
                      },
                    )
                  : Text(
                      server.name,
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                    ),
            ),
            MenuAnchor(
              menuChildren: [
                MenuItemButton(onPressed: null, child: Text(context.l.jellyfinSignedInAs(server.userName))),
                MenuItemButton(
                  onPressed: () => setState(() => _adding = true),
                  child: Text(context.l.jellyfinAnotherServer),
                ),
                MenuItemButton(onPressed: () => _signOut(server), child: Text(context.l.signOut)),
              ],
              builder: (context, menu, _) => IconButton(
                tooltip: context.l.jellyfinSignedInAs(server.userName),
                onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                icon: Icon(Icons.account_circle_outlined, color: c.textMuted),
              ),
            ),
          ],
        ),
        TextField(
          controller: _search,
          decoration: InputDecoration(
            hintText: context.l.jellyfinSearch(server.name),
            prefixIcon: const Icon(Icons.search_rounded),
            isDense: true,
          ),
          onChanged: (_) {
            _searchSoon?.cancel();
            _searchSoon = Timer(const Duration(milliseconds: 350), _list);
          },
        ),
        const SizedBox(height: 8),
        if (_search.text.trim().isEmpty)
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(onPressed: _path.isEmpty ? null : () => _up(0), child: Text(context.l.jellyfinLibraries)),
              for (final (i, folder) in _path.indexed) ...[
                Icon(Icons.chevron_right_rounded, size: 16, color: c.textFaint),
                TextButton(
                  onPressed: i == _path.length - 1 ? null : () => _up(i + 1),
                  child: Text(folder.name, overflow: TextOverflow.ellipsis),
                ),
              ],
            ],
          ),
        SizedBox(height: 320, child: _listing(context)),
      ],
    );
  }

  Widget _listing(BuildContext context) {
    final c = context.colors;
    if (_error case final error?) {
      return Center(
        child: Text(
          error,
          textAlign: TextAlign.center,
          style: TextStyle(color: c.warning),
        ),
      );
    }
    final items = _items;
    if (items == null) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty) {
      return Center(
        child: Text(context.l.jellyfinNothingHere, style: TextStyle(color: c.textMuted)),
      );
    }
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (context, i) {
        final item = items[i];
        final about = [
          ?item.detail,
          if (item.year case final year?) '$year',
          if (item.lengthMs case final ms?) _length(ms.toInt()),
        ].join(' · ');
        return ListTile(
          dense: true,
          leading: Icon(_icon(item), color: c.textMuted),
          title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: about.isEmpty ? null : Text(about, maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: item.folder
              ? Icon(Icons.chevron_right_rounded, color: c.textFaint)
              : Icon(Icons.play_arrow_rounded, color: c.accent),
          onTap: () => _open(item),
        );
      },
    );
  }

  static IconData _icon(JellyfinItem item) => switch (item.kind) {
    'Movie' => Icons.movie_outlined,
    'Series' || 'Season' => Icons.video_library_outlined,
    'Episode' => Icons.live_tv_rounded,
    'CollectionFolder' || 'UserView' => Icons.folder_special_outlined,
    _ => item.folder ? Icons.folder_outlined : Icons.smart_display_outlined,
  };

  static String _length(int ms) {
    final minutes = ms ~/ 60000;
    return minutes >= 60 ? '${minutes ~/ 60} h ${minutes % 60} min' : '$minutes min';
  }
}

/// Signing in to a Jellyfin server: its address, a name and a password.
class JellyfinSignIn extends StatefulWidget {
  const JellyfinSignIn({super.key, required this.backend, required this.onSignedIn, this.onCancel, this.address});

  final WatchBackend backend;
  final void Function(JellyfinServer server) onSignedIn;
  final VoidCallback? onCancel;

  /// The server's address, already known: the one something's on from.
  final String? address;

  @override
  State<JellyfinSignIn> createState() => _JellyfinSignInState();
}

class _JellyfinSignInState extends State<JellyfinSignIn> {
  late final _address = TextEditingController(text: widget.address);
  final _name = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _address.dispose();
    _name.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (_address.text.trim().isEmpty || _name.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final server = await widget.backend.jellyfinSignIn(_address.text, _name.text, _password.text);
      if (mounted) widget.onSignedIn(server);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AutofillGroup(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(context.l.jellyfinSignInExplained, style: TextStyle(color: c.textMuted, height: 1.4)),
          const SizedBox(height: 12),
          TextField(
            controller: _address,
            enabled: !_busy && widget.address == null,
            keyboardType: TextInputType.url,
            autofillHints: const [AutofillHints.url],
            decoration: InputDecoration(labelText: context.l.jellyfinAddress, hintText: 'https://…'),
          ),
          TextField(
            controller: _name,
            enabled: !_busy,
            autofocus: widget.address != null,
            autofillHints: const [AutofillHints.username],
            decoration: InputDecoration(labelText: context.l.username),
          ),
          TextField(
            controller: _password,
            enabled: !_busy,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(labelText: context.l.password, errorText: _error, errorMaxLines: 4),
            onSubmitted: (_) => _signIn(),
          ),
          const SizedBox(height: 12),
          OverflowBar(
            alignment: MainAxisAlignment.end,
            spacing: 8,
            children: [
              if (widget.onCancel case final cancel?) TextButton(onPressed: cancel, child: Text(context.l.cancel)),
              FilledButton(onPressed: _busy ? null : _signIn, child: Text(context.l.signIn)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Signs in to the Jellyfin server at [address], for something put on from
/// it that we can't play yet; true once signed in.
Future<bool> showJellyfinSignIn(BuildContext context, WatchBackend backend, String address) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.l.jellyfin),
        content: SizedBox(
          width: 420,
          child: JellyfinSignIn(
            backend: backend,
            address: address,
            onSignedIn: (_) => Navigator.of(context).pop(true),
            onCancel: () => Navigator.of(context).pop(false),
          ),
        ),
      ),
    ) ??
    false;
