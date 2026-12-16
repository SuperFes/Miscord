import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../knocks.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../widgets/avatar.dart' show userColor;
import '../widgets/home_list.dart' show ServerIcon;
import '../errors.dart';
import '../l10n.dart';

/// Homeservers with busy directories, offered when browsing elsewhere.
const suggestedHomeservers = ['matrix.org', 'gnome.org', 'mozilla.org', 'kde.org'];

/// Public servers from a homeserver's directory, to search and join.
class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({
    super.key,
    required this.client,
    required this.joined,
    required this.onOpen,
    this.debounce = const Duration(milliseconds: 400),
  });

  final MiscordClient client;

  /// The servers we're in already, which open instead of joining.
  final Set<String> joined;

  /// Shows a server we've joined; the page closes first.
  final ValueChanged<String> onOpen;
  final Duration debounce;

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

/// Where joining a server from Discover has got to.
enum JoinState { busy, asked }

/// What Discover showed last, per account, to come back to: the search, the
/// homeserver, the servers loaded and those asked to join. Fetched again
/// once it's older than [_DiscoverMemory.fresh].
class _DiscoverMemory {
  static const fresh = Duration(minutes: 10);
  static final byAccount = <String, _DiscoverMemory>{};

  String? homeserver;
  String term = '';
  List<PublicServer> servers = const [];
  String? next;
  Map<String, JoinState> asked = const {};
  DateTime? at;

  bool get isFresh => at != null && DateTime.now().difference(at!) < fresh;
}

/// Forgets what Discover showed, as on signing out, and for tests.
void forgetDiscover() => _DiscoverMemory.byAccount.clear();

class _DiscoverScreenState extends State<DiscoverScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _timer;

  /// Whose directory: ours when null.
  String? _homeserver;
  final _servers = <PublicServer>[];
  String? _next;
  bool _loading = false;
  Object? _error;
  final _joining = <String, JoinState>{};

  /// Ignores pages for searches that have since changed.
  int _query = 0;

  String get _own => widget.client.userId()?.split(':').skip(1).join(':') ?? 'your homeserver';

  _DiscoverMemory get _memory => _DiscoverMemory.byAccount.putIfAbsent(_own, _DiscoverMemory.new);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.extentAfter < 400) _more();
    });
    final memory = _memory;
    _homeserver = memory.homeserver;
    _search.text = memory.term;
    _joining.addAll(memory.asked);
    // Asked from here before, or from another device: as sync tells.
    try {
      for (final id in widget.client.knockedRooms()) {
        _joining.putIfAbsent(id, () => JoinState.asked);
      }
    } catch (e) {
      debugPrint('discover: $e');
    }
    if (memory.isFresh) {
      _servers.addAll(memory.servers);
      _next = memory.next;
    } else {
      _load();
    }
  }

  /// Keeps what's shown for next time.
  void _remember({bool fetched = false}) {
    final memory = _memory
      ..homeserver = _homeserver
      ..term = _search.text
      ..servers = List.of(_servers)
      ..next = _next
      ..asked = {
        for (final MapEntry(:key, :value) in _joining.entries)
          if (value == JoinState.asked) key: value,
      };
    if (fetched) memory.at = DateTime.now();
  }

  @override
  void dispose() {
    _remember();
    _timer?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Starts over with the current search and homeserver.
  Future<void> _load() async {
    final query = ++_query;
    setState(() {
      _servers.clear();
      _next = null;
      _error = null;
      _loading = true;
    });
    await _fetch(query, null);
  }

  Future<void> _more() async {
    final next = _next;
    if (next == null || _loading) return;
    setState(() => _loading = true);
    await _fetch(_query, next);
  }

  Future<void> _fetch(int query, String? since) async {
    try {
      final page = await widget.client.discover(homeserver: _homeserver, term: _search.text.trim(), since: since);
      if (!mounted || query != _query) return;
      setState(() {
        _servers.addAll(page.servers.where((s) => !_servers.any((have) => have.roomId == s.roomId)));
        _next = page.servers.isEmpty ? null : page.next;
        _loading = false;
      });
      _remember(fetched: since == null);
    } catch (e) {
      if (!mounted || query != _query) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  void _onSearch(String _) {
    _timer?.cancel();
    _timer = Timer(widget.debounce, _load);
  }

  Future<void> _chooseHomeserver() async {
    final chosen = await showDialog<String>(
      context: context,
      builder: (_) => _HomeserverDialog(current: _homeserver ?? _own, own: _own),
    );
    if (chosen == null || !mounted) return;
    final server = chosen.trim().toLowerCase();
    setState(() => _homeserver = server.isEmpty || server == _own ? null : server);
    _load();
  }

  Future<void> _join(PublicServer s) async {
    if (widget.joined.contains(s.roomId)) {
      Navigator.pop(context);
      widget.onOpen(s.roomId);
      return;
    }
    setState(() => _joining[s.roomId] = JoinState.busy);
    final via = [?s.via];
    try {
      if (s.knock) {
        await knockOn(widget.client, address: s.roomId, roomId: s.roomId, via: via);
        _memory.asked = {..._memory.asked, s.roomId: JoinState.asked};
        if (mounted) setState(() => _joining[s.roomId] = JoinState.asked);
        return;
      }
      final id = await widget.client.joinServer(space: s.roomId, via: via);
      if (!mounted) return;
      Navigator.pop(context);
      widget.onOpen(id);
    } catch (e) {
      if (!mounted) return;
      setState(() => _joining.remove(s.roomId));
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Couldn\'t join ${s.name ?? 'it'}: ${errorText(e)}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(backgroundColor: c.sidebar, foregroundColor: c.text, title: Text(context.l.discover)),
      body: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverToBoxAdapter(child: _header(c)),
          if (_servers.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 320,
                  mainAxisExtent: 258,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 14,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) => ServerCard(
                    server: _servers[i],
                    joined: widget.joined.contains(_servers[i].roomId),
                    joining: _joining[_servers[i].roomId],
                    onJoin: () => _join(_servers[i]),
                  ),
                  childCount: _servers.length,
                ),
              ),
            ),
          SliverToBoxAdapter(child: _footer(c)),
        ],
      ),
    );
  }

  Widget _header(MiscordColors c) => Container(
    margin: const EdgeInsets.all(16),
    padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
    decoration: ShapeDecoration(
      shape: context.shapes.surface(14),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [c.accent, Color.alphaBlend(c.accent.withValues(alpha: 0.35), c.sidebar)],
      ),
    ),
    child: Column(
      children: [
        Text(
          context.l.findYourCommunityOnMatrix,
          textAlign: TextAlign.center,
          style: TextStyle(color: c.onAccent, fontSize: 24, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          context.l.fromGamingToMusicToLearning,
          textAlign: TextAlign.center,
          style: TextStyle(color: c.onAccent.withValues(alpha: 0.85)),
        ),
        const SizedBox(height: 18),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: TextField(
            controller: _search,
            onChanged: _onSearch,
            onSubmitted: (_) {
              _timer?.cancel();
              _load();
            },
            decoration: InputDecoration(
              hintText: context.l.exploreCommunities,
              fillColor: c.rail,
              prefixIcon: Icon(Icons.search_rounded, color: c.textFaint),
            ),
          ),
        ),
        const SizedBox(height: 12),
        ActionChip(
          avatar: Icon(Icons.dns_outlined, size: 16, color: c.onAccent),
          label: Text(context.l.browsing(_homeserver ?? _own)),
          labelStyle: TextStyle(color: c.onAccent, fontWeight: FontWeight.w600),
          backgroundColor: Colors.black.withValues(alpha: 0.2),
          side: BorderSide.none,
          onPressed: _chooseHomeserver,
          tooltip: context.l.browseAnotherHomeserversDirectory,
        ),
      ],
    ),
  );

  Widget _footer(MiscordColors c) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error case final error?) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Text(
              context.l.couldntLoadSDirectory(_homeserver ?? _own, errorText(error)),
              textAlign: TextAlign.center,
              style: TextStyle(color: c.textMuted),
            ),
            const SizedBox(height: 8),
            TextButton(onPressed: _servers.isEmpty ? _load : _more, child: Text(context.l.tryAgain)),
          ],
        ),
      );
    }
    if (_servers.isEmpty) {
      final term = _search.text.trim();
      return Padding(
        padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
        child: Column(
          children: [
            Icon(Icons.travel_explore_rounded, size: 48, color: c.textFaint),
            const SizedBox(height: 12),
            Text(
              term.isEmpty ? context.l.noPublicServersHereYet : context.l.nothingMatches2(term),
              style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              context.l.serversShowUpWhenTheirAdmins(_homeserver ?? _own),
              textAlign: TextAlign.center,
              style: TextStyle(color: c.textMuted),
            ),
          ],
        ),
      );
    }
    return const SizedBox(height: 24);
  }
}

/// One public server: a coloured banner, its icon, name, address, topic
/// and member count, and a way in.
class ServerCard extends StatelessWidget {
  const ServerCard({super.key, required this.server, required this.joined, this.joining, required this.onJoin});

  final PublicServer server;
  final bool joined;
  final JoinState? joining;
  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = server;
    final name = s.name ?? s.alias ?? context.l.unnamedServer;
    return Material(
      color: c.sidebar,
      shape: context.shapes.surface(12).copyWith(side: BorderSide(color: c.border)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 92,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  bottom: 28,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [userColor(s.roomId), userColor(s.roomId).withValues(alpha: 0.45)],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: ShapeDecoration(color: c.sidebar, shape: context.shapes.icon(64, active: true)),
                    child: ServerIcon(id: s.roomId, name: name, mxc: s.avatarUrl, size: 56),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  if (s.alias case final alias?)
                    Text(
                      alias,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.textFaint, fontSize: 12),
                    ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: Text(
                      s.topic ?? '',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.textMuted, fontSize: 13, height: 1.35),
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(color: c.textFaint, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${formatCount(s.members.toInt())} ${s.members == BigInt.one ? 'member' : 'members'}',
                          style: TextStyle(color: c.textMuted, fontSize: 12),
                        ),
                      ),
                      _button(c),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _button(MiscordColors c) {
    const size = Size(88, 34);
    if (joined) {
      return OutlinedButton(
        onPressed: onJoin,
        style: OutlinedButton.styleFrom(minimumSize: size),
        child: Text('Open'),
      );
    }
    return switch (joining) {
      JoinState.busy => const SizedBox(
        width: 88,
        child: Center(child: SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))),
      ),
      JoinState.asked => TextButton(
        onPressed: null,
        style: TextButton.styleFrom(minimumSize: size),
        child: Text(words.askedShort, style: TextStyle(color: c.textMuted)),
      ),
      null => FilledButton(
        onPressed: onJoin,
        style: FilledButton.styleFrom(minimumSize: size, backgroundColor: c.online),
        child: Text(server.knock ? words.askToJoin : words.join),
      ),
    };
  }
}

/// 1234 → "1,234".
String formatCount(int n) {
  final digits = '$n';
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

/// Asks whose directory to browse.
class _HomeserverDialog extends StatefulWidget {
  const _HomeserverDialog({required this.current, required this.own});

  final String current;
  final String own;

  @override
  State<_HomeserverDialog> createState() => _HomeserverDialogState();
}

class _HomeserverDialogState extends State<_HomeserverDialog> {
  late final _server = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _server.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: context.colors.sidebar,
    title: Text(context.l.browseAHomeserver),
    content: SizedBox(
      width: 400,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _server,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'matrix.org'),
            onSubmitted: (v) => Navigator.pop(context, v),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final server in {widget.own, ...suggestedHomeservers})
                ActionChip(label: Text(server), onPressed: () => Navigator.pop(context, server)),
            ],
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
        onPressed: () => Navigator.pop(context, _server.text),
        child: Text(context.l.browse),
      ),
    ],
  );
}
