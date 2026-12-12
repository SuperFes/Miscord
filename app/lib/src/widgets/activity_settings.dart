/// Sharing what you're playing: off until it's turned on, music and games
/// each on their own, browsers only if allowed, names never shown, and
/// games added by hand. Kept in the account, read by the core on each
/// device.
library;

import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../appearance_sync.dart' show AccountSettings;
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
  }) => ActivityChoices(
    enabled: enabled ?? this.enabled,
    music: music ?? this.music,
    games: games ?? this.games,
    browsers: browsers ?? this.browsers,
    messages: messages ?? this.messages,
    hidden: hidden ?? this.hidden,
    own: own ?? this.own,
    withDiscord: withDiscord ?? this.withDiscord,
  );

  @override
  bool operator ==(Object other) => other is ActivityChoices && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;
}

class ActivitySettings extends StatefulWidget {
  const ActivitySettings({super.key, required this.account, this.programs});

  final AccountSettings account;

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

  @override
  void initState() {
    super.initState();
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
            'playing on another. It\'s the same in every server.',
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
