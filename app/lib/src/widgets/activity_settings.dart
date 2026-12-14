/// Sharing what you're playing: off until it's turned on, music and games
/// each on their own, browsers only if allowed, names never shown, and
/// games added by hand. Kept in the account, read by the core on each
/// device.
library;

import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../appearance_sync.dart' show AccountSettings;
import '../errors.dart';
import '../rust/api/client.dart';
import '../theme.dart';
import 'server_setup.dart' show FieldLabel, SetupDialog, WorkingButton;

/// The account data the choices are kept in.
const activitySettingsKind = 'com.miscord.activity_settings';

/// A game added by hand: the program that's it, and what to call it.
@immutable
class OwnGame {
  const OwnGame({required this.program, required this.name});

  /// Its file's name, with or without `.exe`, any case.
  final String program;
  final String name;

  Map<String, String> toJson() => {'program': program, 'name': name};

  @override
  bool operator ==(Object other) => other is OwnGame && other.program == program && other.name == name;

  @override
  int get hashCode => Object.hash(program, name);
}

/// What a program goes by, as the core compares them: any case, no `.exe`.
String programKey(String program) {
  final file = program.trim().split(RegExp(r'[/\\]')).last.trim().toLowerCase();
  return (file.endsWith('.exe') ? file.substring(0, file.length - 4) : file).trim();
}

@immutable
class ActivityChoices {
  const ActivityChoices({
    this.enabled = false,
    this.music = true,
    this.games = true,
    this.browsers = false,
    this.messages = false,
    this.hidden = const [],
    this.own = const [],
    this.withDiscord = false,
    this.byServer = false,
    this.profile = true,
    this.servers = const {},
    this.newServers = false,
  });

  final bool enabled;
  final bool music;
  final bool games;
  final bool browsers;

  /// Put on our messages too, as they're sent.
  final bool messages;

  /// Games and players never shown, by name.
  final List<String> hidden;

  /// Games added by hand.
  final List<OwnGame> own;

  /// Games that talk to Discord heard while it's open, passed on to it.
  final bool withDiscord;

  /// Shown only in the servers chosen, rather than everywhere through the
  /// profile.
  final bool byServer;

  /// While it's server by server: on the profile too.
  final bool profile;

  /// Servers chosen, by space ID: shown or not.
  final Map<String, bool> servers;

  /// Whether servers not in [servers] (joined later) are shown.
  final bool newServers;

  /// Whether it's shown in the server [spaceId].
  bool shownIn(String spaceId) => !byServer || (servers[spaceId] ?? newServers);

  /// Shown in [spaceId] or not, from here on server by server: every other
  /// server in [all] kept as it was.
  ActivityChoices showingIn(String spaceId, bool show, Iterable<String> all) => copyWith(
    byServer: true,
    servers: {
      if (!byServer)
        for (final id in all) id: true,
      ...servers,
      spaceId: show,
    },
  );

  static ActivityChoices of(String json) {
    try {
      final d = jsonDecode(json);
      if (d is! Map) return const ActivityChoices();
      bool flag(String key, bool fallback) => d[key] is bool ? d[key] as bool : fallback;
      return ActivityChoices(
        enabled: flag('enabled', false),
        music: flag('music', true),
        games: flag('games', true),
        browsers: flag('browsers', false),
        messages: flag('messages', false),
        withDiscord: flag('with_discord', false),
        byServer: flag('by_server', false),
        profile: flag('profile', true),
        newServers: flag('new_servers', false),
        servers: {
          if (d['servers'] is Map)
            for (final e in (d['servers'] as Map).entries)
              if (e.key is String && e.value is bool) e.key as String: e.value as bool,
        },
        hidden: [
          for (final h in d['hidden'] is List ? d['hidden'] as List : const [])
            if (h is String && h.trim().isNotEmpty) h.trim(),
        ],
        own: [
          for (final g in d['own'] is List ? d['own'] as List : const [])
            if (g is Map && g['program'] is String && g['name'] is String)
              OwnGame(program: (g['program'] as String).trim(), name: (g['name'] as String).trim()),
        ],
      );
    } on FormatException {
      return const ActivityChoices();
    }
  }

  String toJson() => jsonEncode({
    'enabled': enabled,
    'music': music,
    'games': games,
    'browsers': browsers,
    'messages': messages,
    'hidden': hidden,
    'own': [for (final g in own) g.toJson()],
    'with_discord': withDiscord,
    'by_server': byServer,
    'profile': profile,
    'servers': servers,
    'new_servers': newServers,
  });

  ActivityChoices copyWith({
    bool? enabled,
    bool? music,
    bool? games,
    bool? browsers,
    bool? messages,
    List<String>? hidden,
    List<OwnGame>? own,
    bool? withDiscord,
    bool? byServer,
    bool? profile,
    Map<String, bool>? servers,
    bool? newServers,
  }) => ActivityChoices(
    enabled: enabled ?? this.enabled,
    music: music ?? this.music,
    games: games ?? this.games,
    browsers: browsers ?? this.browsers,
    messages: messages ?? this.messages,
    hidden: hidden ?? this.hidden,
    own: own ?? this.own,
    withDiscord: withDiscord ?? this.withDiscord,
    byServer: byServer ?? this.byServer,
    profile: profile ?? this.profile,
    servers: servers ?? this.servers,
    newServers: newServers ?? this.newServers,
  );

  @override
  bool operator ==(Object other) => other is ActivityChoices && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;
}

/// A server it can be shown in: whether we may show it there, which its
/// admins choose.
typedef ActivityServer = ({String id, String name, bool may});

/// The servers [client] is in, for [ActivitySettings.servers].
Future<List<ActivityServer>> activityServers(MiscordClient client) async {
  final list = await client.watchServers().first.timeout(const Duration(seconds: 10));
  return [
    for (final server in list.servers)
      (
        id: server.spaceId,
        name: server.name ?? server.spaceId,
        may: await client.mayShowActivityIn(serverId: server.spaceId).catchError((_) => false),
      ),
  ];
}

class ActivitySettings extends StatefulWidget {
  const ActivitySettings({super.key, required this.account, this.programs, this.servers});

  final AccountSettings account;

  /// The servers we're in, to choose where it's shown.
  final Future<List<ActivityServer>> Function()? servers;

  /// The programs running here, newest first, to add a game from; games
  /// can't be added where nothing's looked for (phones).
  final Future<List<String>> Function()? programs;

  @override
  State<ActivitySettings> createState() => _ActivitySettingsState();
}

class _ActivitySettingsState extends State<ActivitySettings> {
  ActivityChoices _choices = const ActivityChoices();
  late final StreamSubscription<String> _sub;
  final _adding = TextEditingController();
  List<ActivityServer> _servers = const [];

  @override
  void initState() {
    super.initState();
    if (widget.servers case final servers?) {
      Future.sync(servers).then((list) {
        if (mounted) setState(() => _servers = list);
      }, onError: (Object e) => debugPrint('activity servers: $e'));
    }
    _sub = widget.account.watch().listen((json) {
      final choices = ActivityChoices.of(json);
      if (mounted && choices != _choices) setState(() => _choices = choices);
    }, onError: (Object e) => debugPrint('activity settings: $e'));
  }

  @override
  void dispose() {
    _sub.cancel();
    _adding.dispose();
    super.dispose();
  }

  Future<void> _set(ActivityChoices next) async {
    final before = _choices;
    setState(() => _choices = next);
    try {
      await widget.account.save(next.toJson());
    } catch (e) {
      debugPrint('activity settings: $e');
      if (mounted) setState(() => _choices = before);
    }
  }

  void _hide() {
    final name = _adding.text.trim();
    if (name.isEmpty) return;
    _adding.clear();
    if (_choices.hidden.any((h) => h.toLowerCase() == name.toLowerCase())) return;
    _set(_choices.copyWith(hidden: [..._choices.hidden, name]));
  }

  Future<void> _addGame() async {
    final programs = widget.programs;
    if (programs == null) return;
    final game = await showDialog<OwnGame>(
      context: context,
      builder: (_) => AddGameDialog(programs: programs()),
    );
    if (game == null || !mounted) return;
    final key = programKey(game.program);
    _set(_choices.copyWith(own: [..._choices.own.where((g) => programKey(g.program) != key), game]));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final on = _choices.enabled;
    Text title(String text) => Text(
      text,
      style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
    );
    Text detail(String text) => Text(text, style: TextStyle(color: c.textMuted, height: 1.3));
    Widget toggle(String name, String about, bool value, ActivityChoices Function(bool) next) => SwitchListTile(
      contentPadding: const EdgeInsets.only(left: 16),
      value: value,
      onChanged: on ? (v) => _set(next(v)) : null,
      title: title(name),
      subtitle: detail(about),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: on,
          onChanged: (v) => _set(_choices.copyWith(enabled: v)),
          title: title('Share what you\'re playing'),
          subtitle: detail(
            'Your computers say what music or game is on, beside your status, on your profile and in other apps that '
            'show rich presence. Each device says only what it sees: a song paused on one doesn\'t hide one '
            'playing on another.',
          ),
        ),
        toggle(
          'Music',
          'From the players on your computer (Linux and Windows): Spotify, Elisa, foobar2000 and the like',
          _choices.music,
          (v) => _choices.copyWith(music: v),
        ),
        toggle(
          'Music in web browsers',
          'A browser\'s tab may be a video or a call rather than music, so it\'s off unless you want it',
          _choices.browsers,
          (v) => _choices.copyWith(browsers: v),
        ),
        toggle(
          'Games',
          'Started from Steam (Linux and Windows), Lutris or Heroic on Linux, or one you\'ve added below. '
              'Games that tell Discord what they\'re doing are heard too, while no Discord is open',
          _choices.games,
          (v) => _choices.copyWith(games: v),
        ),
        // Only computers have Discord's socket to keep.
        if (widget.programs != null)
          SwitchListTile(
            contentPadding: const EdgeInsets.only(left: 32),
            value: _choices.withDiscord,
            onChanged: on && _choices.games ? (v) => _set(_choices.copyWith(withDiscord: v)) : null,
            title: title('Hear games while Discord is open too'),
            subtitle: detail(
              'Miscord keeps listening when Discord (or Vesktop and the like) starts, and passes each game on to it '
              'just as the game said it, so both show what you\'re doing. Miscord has to start before Discord: '
              'when Discord was there first, games go to it alone.',
            ),
          ),
        toggle(
          'On your messages too',
          'Each message you send keeps what was on as you sent it, for those who show it beside your name. '
              'It stays on the message after the song or game ends',
          _choices.messages,
          (v) => _choices.copyWith(messages: v),
        ),
        const SizedBox(height: 16),
        title('Where it\'s shown'),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Everywhere')),
            ButtonSegment(value: true, label: Text('Servers you choose')),
          ],
          selected: {_choices.byServer},
          onSelectionChanged: on
              ? (v) => _set(
                  v.first
                      ? _choices.copyWith(
                          byServer: true,
                          // Nothing changes until a server's turned off.
                          servers: {for (final s in _servers) s.id: true, ..._choices.servers},
                        )
                      : _choices.copyWith(byServer: false),
                )
              : null,
        ),
        const SizedBox(height: 6),
        detail(
          _choices.byServer
              ? 'Each server turned on below sees it, in Miscord. Other apps, such as Element, see only your profile.'
              : 'On your profile, which everyone in a server or DM with you can see, in Miscord and in other apps '
                    'such as Element.',
        ),
        if (_choices.byServer) ...[
          toggle(
            'Your profile',
            'For DMs, and anyone who looks you up, in any app. Off, other apps don\'t see it at all',
            _choices.profile,
            (v) => _choices.copyWith(profile: v),
          ),
          toggle(
            'Servers you join later',
            'Whether a server you join is shown it until you choose',
            _choices.newServers,
            (v) => _choices.copyWith(newServers: v),
          ),
          for (final server in _servers)
            SwitchListTile(
              contentPadding: const EdgeInsets.only(left: 16),
              value: _choices.shownIn(server.id),
              onChanged: on ? (v) => _set(_choices.copyWith(servers: {..._choices.servers, server.id: v})) : null,
              title: title(server.name),
              subtitle: server.may
                  ? null
                  : detail('Its admins haven\'t let members show this there yet: it\'s in its server settings'),
            ),
        ],
        const SizedBox(height: 16),
        title('Never show'),
        const SizedBox(height: 2),
        detail('Games and players by name, such as "Firefox" or a game you\'d rather keep to yourself.'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final name in _choices.hidden)
              InputChip(
                label: Text(name),
                onDeleted: () => _set(_choices.copyWith(hidden: [..._choices.hidden]..remove(name))),
                deleteButtonTooltipMessage: 'Show $name again',
              ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _adding,
                style: TextStyle(color: c.text),
                decoration: InputDecoration(
                  hintText: 'A game or player',
                  hintStyle: TextStyle(color: c.textFaint),
                ),
                onSubmitted: (_) => _hide(),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(onPressed: _hide, child: const Text('Add')),
          ],
        ),
        if (widget.programs != null) ...[
          const SizedBox(height: 20),
          title('Games you add'),
          const SizedBox(height: 2),
          detail(
            'A game no launcher tells us about, known by its program. While it runs, it\'s shown by the name you '
            'give it, on each of your computers.',
          ),
          const SizedBox(height: 4),
          for (final game in _choices.own)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.sports_esports_outlined, color: c.textMuted),
              title: Text(game.name, style: TextStyle(color: c.text)),
              subtitle: Text(game.program, style: TextStyle(color: c.textMuted)),
              trailing: IconButton(
                tooltip: 'Forget ${game.name}',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => _set(_choices.copyWith(own: [..._choices.own]..remove(game))),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: on && _choices.games ? _addGame : null,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add a game'),
            ),
          ),
        ],
      ],
    );
  }
}

/// Choosing a game to add: a program from those running (or typed in), and
/// what to call it.
class AddGameDialog extends StatefulWidget {
  const AddGameDialog({super.key, required this.programs});

  /// What's running here, newest first.
  final Future<List<String>> programs;

  @override
  State<AddGameDialog> createState() => _AddGameDialogState();
}

class _AddGameDialogState extends State<AddGameDialog> {
  final _program = TextEditingController();
  final _name = TextEditingController();

  /// Whether the name's been written rather than filled in from the program.
  bool _named = false;

  @override
  void initState() {
    super.initState();
    _program.addListener(() => setState(() {}));
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _program.dispose();
    _name.dispose();
    super.dispose();
  }

  void _choose(String program) {
    _program.text = program;
    if (!_named) _name.text = _titled(program);
  }

  /// "hollow_knight" → "Hollow Knight", a start to change if it's wrong.
  static String _titled(String program) =>
      programKey(program)
          .split(RegExp(r'[\s_.-]+'))
          .where((w) => w.isNotEmpty)
          .map((w) => w[0].toUpperCase() + w.substring(1))
          .join(' ');

  bool get _ready => programKey(_program.text).isNotEmpty && _name.text.trim().isNotEmpty;

  void _add() {
    if (!_ready) return;
    Navigator.pop(context, OwnGame(program: _program.text.trim(), name: _name.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final filter = programKey(_program.text);
    return SetupDialog(
      title: 'Add a game',
      subtitle: 'Start it first, and it\'ll be in the list',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FieldLabel('Program'),
          TextField(
            controller: _program,
            autofocus: true,
            style: TextStyle(color: c.text),
            decoration: InputDecoration(
              hintText: 'Pick one below, or type its name',
              hintStyle: TextStyle(color: c.textFaint),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 200,
            child: FutureBuilder<List<String>>(
              future: widget.programs,
              builder: (context, snap) {
                if (!snap.hasData) {
                  return snap.hasError
                      ? Center(
                          child: Text('Couldn\'t see what\'s running', style: TextStyle(color: c.textMuted)),
                        )
                      : const Center(child: CircularProgressIndicator());
                }
                final shown = [
                  for (final p in snap.data!)
                    if (filter.isEmpty || p.contains(filter)) p,
                ];
                if (shown.isEmpty) {
                  return Center(
                    child: Text('Nothing running by that name', style: TextStyle(color: c.textMuted)),
                  );
                }
                return ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, i) => ListTile(
                    dense: true,
                    selected: programKey(_program.text) == shown[i],
                    title: Text(shown[i], style: TextStyle(color: c.text)),
                    onTap: () => _choose(shown[i]),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          const FieldLabel('Name it'),
          TextField(
            controller: _name,
            style: TextStyle(color: c.text),
            decoration: InputDecoration(
              hintText: 'What others see',
              hintStyle: TextStyle(color: c.textFaint),
            ),
            onChanged: (_) => _named = true,
            onSubmitted: (_) => _add(),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        WorkingButton(label: 'Add', working: false, onPressed: _ready ? _add : null),
      ],
    );
  }
}

/// Whether what we're playing is shown in one server: the server menu's
/// Privacy, as Discord's.
class ServerActivityDialog extends StatefulWidget {
  const ServerActivityDialog({
    super.key,
    required this.account,
    required this.serverId,
    required this.serverName,
    required this.allServers,
    required this.may,
  });

  final AccountSettings account;
  final String serverId;
  final String serverName;

  /// Every server we're in, kept as it was when this one alone changes.
  final List<String> allServers;

  /// Whether its admins let members show it there.
  final Future<bool> Function() may;

  @override
  State<ServerActivityDialog> createState() => _ServerActivityDialogState();
}

class _ServerActivityDialogState extends State<ServerActivityDialog> {
  ActivityChoices? _choices;
  bool? _may;
  late final StreamSubscription<String> _sub;

  @override
  void initState() {
    super.initState();
    _sub = widget.account.watch().listen((json) {
      if (mounted) setState(() => _choices = ActivityChoices.of(json));
    }, onError: (Object e) => debugPrint('activity settings: $e'));
    Future.sync(widget.may).then((may) {
      if (mounted) setState(() => _may = may);
    }, onError: (Object e) => debugPrint('activity here: $e'));
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }

  Future<void> _set(bool show) async {
    final before = _choices;
    if (before == null) return;
    final next = before.showingIn(widget.serverId, show, widget.allServers);
    setState(() => _choices = next);
    try {
      await widget.account.save(next.toJson());
    } catch (e) {
      debugPrint('activity settings: $e');
      if (mounted) setState(() => _choices = before);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final choices = _choices;
    final enabled = choices?.enabled ?? false;
    return SetupDialog(
      title: 'Privacy in ${widget.serverName}',
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
      body: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: enabled && choices!.shownIn(widget.serverId),
        onChanged: enabled ? _set : null,
        title: Text(
          'Show what you\'re playing',
          style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
        ),
        subtitle: Text(
          !enabled
              ? 'You don\'t share what you\'re playing: that\'s in Settings → Activity'
              : _may == false
              ? 'Its admins haven\'t let members show this here yet: it\'s in its server settings'
              : choices!.byServer
              ? 'Music and games, to this server\'s members, in Miscord'
              : 'Turning it off here shows it only in the servers you choose, from Settings → Activity',
          style: TextStyle(color: c.textMuted, height: 1.3),
        ),
      ),
    );
  }
}

/// Whether a server's members may show what they're playing there, for
/// its admins: on at once, not waiting for the page's Save.
class ServerActivitySwitch extends StatefulWidget {
  const ServerActivitySwitch({super.key, required this.load, required this.set});

  final Future<bool> Function() load;
  final Future<void> Function(bool on) set;

  @override
  State<ServerActivitySwitch> createState() => _ServerActivitySwitchState();
}

class _ServerActivitySwitchState extends State<ServerActivitySwitch> {
  bool? _on;

  @override
  void initState() {
    super.initState();
    Future.sync(widget.load).then((on) {
      if (mounted) setState(() => _on = on);
    }, onError: (Object e) => debugPrint('activity allowed: $e'));
  }

  Future<void> _set(bool on) async {
    final before = _on;
    setState(() => _on = on);
    try {
      await widget.set(on);
    } catch (e) {
      if (!mounted) return;
      setState(() => _on = before);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Couldn\'t change it: ${errorText(e)}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: _on ?? false,
      onChanged: _on == null ? null : _set,
      title: Text('Members can show what they\'re playing', style: TextStyle(color: c.text)),
      subtitle: Text(
        'For members who choose server by server which servers see their music and games. Others show it on '
        'their profile, whatever this says',
        style: TextStyle(color: c.textFaint, fontSize: 12),
      ),
    );
  }
}
