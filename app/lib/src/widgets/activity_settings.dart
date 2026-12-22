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
import '../rust/api/types.dart' show PlayingNow;
import '../theme.dart';
import 'server_setup.dart' show FieldLabel, SetupDialog, WorkingButton;
import '../l10n.dart';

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

/// What the line under our name in the panel shows first.
enum UnderName {
  /// What we're playing, else our custom status.
  playing,

  /// Our custom status, else what we're playing.
  status,

  /// Our custom status only, never what we're playing.
  statusOnly,
}

/// The kinds of playing the line under our name can show.
enum PlayingKind { game, music, live }

/// Which kind [p] is.
PlayingKind playingKind(PlayingNow p) => p.live
    ? PlayingKind.live
    : p.game
    ? PlayingKind.game
    : PlayingKind.music;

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
    this.live = false,
    this.liveLink,
    this.underName = UnderName.playing,
    this.underNameHides = const {},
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

  /// The Live mark while OBS streams on this computer.
  final bool live;

  /// Where the stream's watched, shown with it.
  final String? liveLink;

  /// What the line under our name in the panel shows first.
  final UnderName underName;

  /// Kinds of playing never shown under our name, though shared.
  final Set<PlayingKind> underNameHides;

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
        live: flag('live', false),
        liveLink: switch (d['live_link']) {
          final String link when link.trim().isNotEmpty => link.trim(),
          _ => null,
        },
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
        underName: switch (d['under_name']) {
          'status' => UnderName.status,
          'status_only' => UnderName.statusOnly,
          _ => UnderName.playing,
        },
        underNameHides: {
          for (final k in d['under_name_hides'] is List ? d['under_name_hides'] as List : const [])
            ?PlayingKind.values.where((v) => v.name == k).firstOrNull,
        },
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
    'live': live,
    'live_link': ?liveLink,
    'under_name': switch (underName) {
      UnderName.playing => 'playing',
      UnderName.status => 'status',
      UnderName.statusOnly => 'status_only',
    },
    'under_name_hides': [
      for (final k in PlayingKind.values)
        if (underNameHides.contains(k)) k.name,
    ],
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
    bool? live,
    String? Function()? liveLink,
    UnderName? underName,
    Set<PlayingKind>? underNameHides,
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
    live: live ?? this.live,
    liveLink: liveLink == null ? this.liveLink : liveLink(),
    underName: underName ?? this.underName,
    underNameHides: underNameHides ?? this.underNameHides,
  );

  /// What of [playing] (streaming first, then the game, then music) the
  /// line under our name shows, given whether we've a custom status;
  /// null for the status, or how we're set when there's none.
  PlayingNow? underNameOf(List<PlayingNow> playing, {required bool hasStatus}) {
    if (underName == UnderName.statusOnly || (underName == UnderName.status && hasStatus)) return null;
    return playing.where((p) => !underNameHides.contains(playingKind(p))).firstOrNull;
  }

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

/// What the Live mark's settings ask of OBS on this computer.
typedef ObsControls = ({
  ObsStatus Function() status,
  bool Function() hasPassword,
  void Function(String? password) setPassword,
});

/// [client]'s OBS controls.
ObsControls obsControls(MiscordClient client) => (
  status: client.obsStatus,
  hasPassword: client.hasObsPassword,
  setPassword: (password) => client.setObsPassword(password: password),
);

class ActivitySettings extends StatefulWidget {
  const ActivitySettings({super.key, required this.account, this.programs, this.servers, this.obs});

  /// OBS on this computer, for the Live mark; computers only.
  final ObsControls? obs;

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
  final _link = TextEditingController();
  final _password = TextEditingController();
  List<ActivityServer> _servers = const [];

  /// How OBS answers, looked at again every few seconds while it shows.
  ObsStatus? _obs;
  Timer? _obsTimer;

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
      if (choices.liveLink != _choices.liveLink) _link.text = choices.liveLink ?? '';
      if (mounted && choices != _choices) setState(() => _choices = choices);
    }, onError: (Object e) => debugPrint('activity settings: $e'));
    if (widget.obs case final obs?) {
      _obs = obs.status();
      _obsTimer = Timer.periodic(const Duration(seconds: 2), (_) {
        final now = obs.status();
        if (mounted && now != _obs) setState(() => _obs = now);
      });
    }
  }

  void _saveLink() {
    final link = _link.text.trim();
    if (link == (_choices.liveLink ?? '')) return;
    _set(_choices.copyWith(liveLink: () => link.isEmpty ? null : link));
  }

  void _savePassword() {
    final obs = widget.obs!;
    final password = _password.text;
    _password.clear();
    try {
      obs.setPassword(password.isEmpty ? null : password);
    } catch (e) {
      debugPrint('obs password: $e');
    }
    setState(() {});
  }

  @override
  void dispose() {
    _sub.cancel();
    _obsTimer?.cancel();
    _adding.dispose();
    _link.dispose();
    _password.dispose();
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
          title: title(context.l.shareWhatYourePlaying),
          subtitle: detail(context.l.yourComputersSayWhatMusicOr),
        ),
        toggle('Music', context.l.fromThePlayersOnYourComputer, _choices.music, (v) => _choices.copyWith(music: v)),
        toggle(
          context.l.musicInWebBrowsers,
          context.l.aBrowsersTabMayBeA,
          _choices.browsers,
          (v) => _choices.copyWith(browsers: v),
        ),
        toggle('Games', context.l.startedFromSteamLinuxAndWindows, _choices.games, (v) => _choices.copyWith(games: v)),
        // Only computers have Discord's socket to keep.
        if (widget.programs != null)
          SwitchListTile(
            contentPadding: const EdgeInsets.only(left: 32),
            value: _choices.withDiscord,
            onChanged: on && _choices.games ? (v) => _set(_choices.copyWith(withDiscord: v)) : null,
            title: title(context.l.hearGamesWhileDiscordIsOpen),
            subtitle: detail(context.l.miscordKeepsListeningWhenDiscordOr),
          ),
        if (widget.obs case final obs?) ...[
          toggle(
            context.l.liveWhileObsStreams,
            context.l.liveWhileObsStreamsExplained,
            _choices.live,
            (v) => _choices.copyWith(live: v),
          ),
          if (on && _choices.live)
            Padding(
              padding: const EdgeInsets.only(left: 32, bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        switch (_obs) {
                          ObsStatus.live => Icons.sensors_rounded,
                          ObsStatus.connected => Icons.check_circle_outline_rounded,
                          _ => Icons.error_outline_rounded,
                        },
                        size: 16,
                        color: switch (_obs) {
                          ObsStatus.live => c.mention,
                          ObsStatus.connected => c.online,
                          _ => c.textMuted,
                        },
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: detail(switch (_obs) {
                          ObsStatus.live => context.l.obsLive,
                          ObsStatus.connected => context.l.obsConnected,
                          ObsStatus.needsPassword => context.l.obsNeedsPassword,
                          ObsStatus.wrongPassword => context.l.obsWrongPassword,
                          ObsStatus.notFound || ObsStatus.off || null => context.l.obsNotFound,
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const ValueKey('live-link'),
                    controller: _link,
                    style: TextStyle(color: c.text),
                    keyboardType: TextInputType.url,
                    decoration: InputDecoration(
                      labelText: context.l.whereYourStreamIsWatched,
                      hintText: 'https://twitch.tv/…',
                      hintStyle: TextStyle(color: c.textFaint),
                    ),
                    onSubmitted: (_) => _saveLink(),
                    onTapOutside: (_) => _saveLink(),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('obs-password'),
                          controller: _password,
                          obscureText: true,
                          style: TextStyle(color: c.text),
                          decoration: InputDecoration(
                            labelText: context.l.obsPassword,
                            helperText: obs.hasPassword() ? context.l.obsPasswordSet : context.l.obsPasswordKeptHere,
                          ),
                          onSubmitted: (_) => _savePassword(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        key: const ValueKey('obs-password-save'),
                        onPressed: _savePassword,
                        child: Text(context.l.save),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
        toggle(
          context.l.onYourMessagesToo,
          context.l.eachMessageYouSendKeepsWhat,
          _choices.messages,
          (v) => _choices.copyWith(messages: v),
        ),
        const SizedBox(height: 16),
        title(context.l.underYourName),
        const SizedBox(height: 4),
        detail(context.l.underYourNameExplained),
        const SizedBox(height: 8),
        SegmentedButton<UnderName>(
          segments: [
            ButtonSegment(value: UnderName.playing, label: Text(context.l.underNamePlaying)),
            ButtonSegment(value: UnderName.status, label: Text(context.l.underNameStatus)),
            ButtonSegment(value: UnderName.statusOnly, label: Text(context.l.underNameStatusOnly)),
          ],
          selected: {_choices.underName},
          onSelectionChanged: on ? (v) => _set(_choices.copyWith(underName: v.first)) : null,
        ),
        const SizedBox(height: 6),
        detail(switch (_choices.underName) {
          UnderName.playing => context.l.underNamePlayingExplained,
          UnderName.status => context.l.underNameStatusExplained,
          UnderName.statusOnly => context.l.underNameStatusOnlyExplained,
        }),
        if (_choices.underName != UnderName.statusOnly) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final (kind, label) in [
                (PlayingKind.game, context.l.underNameGames),
                (PlayingKind.music, context.l.underNameMusic),
                (PlayingKind.live, context.l.underNameStreaming),
              ])
                FilterChip(
                  key: ValueKey('under-name-${kind.name}'),
                  label: Text(label),
                  selected: !_choices.underNameHides.contains(kind),
                  onSelected: on
                      ? (show) => _set(
                          _choices.copyWith(
                            underNameHides: show
                                ? (_choices.underNameHides.toSet()..remove(kind))
                                : {..._choices.underNameHides, kind},
                          ),
                        )
                      : null,
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        title(context.l.whereItsShown),
        const SizedBox(height: 8),
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(value: false, label: Text('Everywhere')),
            ButtonSegment(value: true, label: Text(context.l.serversYouChoose)),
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
        detail(_choices.byServer ? context.l.eachServerTurnedOnBelowSees : context.l.onYourProfileWhichEveryoneIn),
        if (_choices.byServer) ...[
          toggle(
            context.l.yourProfile,
            context.l.forDmsAndAnyoneWhoLooks,
            _choices.profile,
            (v) => _choices.copyWith(profile: v),
          ),
          toggle(
            context.l.serversYouJoinLater,
            context.l.whetherAServerYouJoinIs,
            _choices.newServers,
            (v) => _choices.copyWith(newServers: v),
          ),
          for (final server in _servers)
            SwitchListTile(
              contentPadding: const EdgeInsets.only(left: 16),
              value: _choices.shownIn(server.id),
              onChanged: on ? (v) => _set(_choices.copyWith(servers: {..._choices.servers, server.id: v})) : null,
              title: title(server.name),
              subtitle: server.may ? null : detail(context.l.itsAdminsHaventLetMembersShow),
            ),
        ],
        const SizedBox(height: 16),
        title(context.l.neverShow),
        const SizedBox(height: 2),
        detail(context.l.gamesAndPlayersByNameSuch),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final name in _choices.hidden)
              InputChip(
                label: Text(name),
                onDeleted: () => _set(_choices.copyWith(hidden: [..._choices.hidden]..remove(name))),
                deleteButtonTooltipMessage: context.l.showAgain(name),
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
                  hintText: context.l.aGameOrPlayer,
                  hintStyle: TextStyle(color: c.textFaint),
                ),
                onSubmitted: (_) => _hide(),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(onPressed: _hide, child: Text(context.l.add2)),
          ],
        ),
        if (widget.programs != null) ...[
          const SizedBox(height: 20),
          title(context.l.gamesYouAdd),
          const SizedBox(height: 2),
          detail(context.l.aGameNoLauncherTellsUs),
          const SizedBox(height: 4),
          for (final game in _choices.own)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.sports_esports_outlined, color: c.textMuted),
              title: Text(game.name, style: TextStyle(color: c.text)),
              subtitle: Text(game.program, style: TextStyle(color: c.textMuted)),
              trailing: IconButton(
                tooltip: context.l.forget(game.name),
                icon: const Icon(Icons.close_rounded),
                onPressed: () => _set(_choices.copyWith(own: [..._choices.own]..remove(game))),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: on && _choices.games ? _addGame : null,
              icon: const Icon(Icons.add_rounded),
              label: Text(context.l.addAGame),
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
      title: context.l.addAGame,
      subtitle: context.l.startItFirstAndItllBe,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FieldLabel('Program'),
          TextField(
            controller: _program,
            autofocus: true,
            style: TextStyle(color: c.text),
            decoration: InputDecoration(
              hintText: context.l.pickOneBelowOrTypeIts,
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
                          child: Text(context.l.couldntSeeWhatsRunning, style: TextStyle(color: c.textMuted)),
                        )
                      : const Center(child: CircularProgressIndicator());
                }
                final shown = [
                  for (final p in snap.data!)
                    if (filter.isEmpty || p.contains(filter)) p,
                ];
                if (shown.isEmpty) {
                  return Center(
                    child: Text(context.l.nothingRunningByThatName, style: TextStyle(color: c.textMuted)),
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
          FieldLabel(context.l.nameIt),
          TextField(
            controller: _name,
            style: TextStyle(color: c.text),
            decoration: InputDecoration(
              hintText: context.l.whatOthersSee,
              hintStyle: TextStyle(color: c.textFaint),
            ),
            onChanged: (_) => _named = true,
            onSubmitted: (_) => _add(),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
        WorkingButton(label: context.l.add2, working: false, onPressed: _ready ? _add : null),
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
      title: context.l.privacyIn(widget.serverName),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.done))],
      body: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: enabled && choices!.shownIn(widget.serverId),
        onChanged: enabled ? _set : null,
        title: Text(
          context.l.showWhatYourePlaying,
          style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
        ),
        subtitle: Text(
          !enabled
              ? context.l.youDontShareWhatYourePlaying
              : _may == false
              ? context.l.itsAdminsHaventLetMembersShow2
              : choices!.byServer
              ? context.l.musicAndGamesToThisServers
              : context.l.turningItOffHereShowsIt,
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
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l.couldntChangeIt(errorText(e)))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: _on ?? false,
      onChanged: _on == null ? null : _set,
      title: Text(context.l.membersCanShowWhatTheyrePlaying, style: TextStyle(color: c.text)),
      subtitle: Text(context.l.forMembersWhoChooseServerBy, style: TextStyle(color: c.textFaint, fontSize: 12)),
    );
  }
}
