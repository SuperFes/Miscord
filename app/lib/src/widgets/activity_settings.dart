/// Sharing what you're playing: off until it's turned on, music and games
/// each on their own, browsers only if allowed, and names never shown. Kept
/// in the account, read by the core on each device.
library;

import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../appearance_sync.dart' show AccountSettings;
import '../theme.dart';

/// The account data the choices are kept in.
const activitySettingsKind = 'com.miscord.activity_settings';

@immutable
class ActivityChoices {
  const ActivityChoices({
    this.enabled = false,
    this.music = true,
    this.games = true,
    this.browsers = false,
    this.messages = false,
    this.hidden = const [],
  });

  final bool enabled;
  final bool music;
  final bool games;
  final bool browsers;

  /// Put on our messages too, as they're sent.
  final bool messages;

  /// Games and players never shown, by name.
  final List<String> hidden;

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
        hidden: [
          for (final h in d['hidden'] is List ? d['hidden'] as List : const [])
            if (h is String && h.trim().isNotEmpty) h.trim(),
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
  });

  ActivityChoices copyWith({
    bool? enabled,
    bool? music,
    bool? games,
    bool? browsers,
    bool? messages,
    List<String>? hidden,
  }) => ActivityChoices(
    enabled: enabled ?? this.enabled,
    music: music ?? this.music,
    games: games ?? this.games,
    browsers: browsers ?? this.browsers,
    messages: messages ?? this.messages,
    hidden: hidden ?? this.hidden,
  );

  @override
  bool operator ==(Object other) => other is ActivityChoices && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;
}

class ActivitySettings extends StatefulWidget {
  const ActivitySettings({super.key, required this.account});

  final AccountSettings account;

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
          'Started from Steam (Linux and Windows), or Lutris or Heroic on Linux',
          _choices.games,
          (v) => _choices.copyWith(games: v),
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
      ],
    );
  }
}
