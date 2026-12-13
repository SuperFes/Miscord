import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../rust/api/client.dart';
import '../theme.dart';
import 'server_setup.dart';

/// The code of a Discord person's own link to a server here, which the
/// bridge's bot hands out (`https://matrix.example.org/discord/join/CODE`),
/// when `text` is one.
String? discordJoinCode(String text) {
  final uri = Uri.tryParse(text.trim());
  if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) return null;
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments case [..., 'discord', 'join', final code]) {
    final bare = code.endsWith('.json') ? code.substring(0, code.length - 5) : code;
    return bare.isEmpty ? null : bare;
  }
  return null;
}

/// A Discord person's link read on the sign-in screen, claimed once they're
/// in: the home screen takes it from here.
final pendingDiscordClaim = ValueNotifier<String?>(null);

/// Whether we brought `space` over from Discord with our server's bridge.
Future<bool> broughtOverFromDiscord(MiscordClient client, String space) async {
  try {
    if (!await client.canBringOverDiscord()) return false;
    final status = await client.discordBridgeStatus();
    return status.guilds.any((g) => g.space == space);
  } catch (e) {
    debugPrint('Discord bridge: $e');
    return false;
  }
}

/// What the moving dialog asks of our server's Discord bridge.
class DiscordMoveCalls {
  const DiscordMoveCalls({
    required this.moved,
    required this.announce,
    required this.sendLinks,
    required this.setReadOnly,
  });

  factory DiscordMoveCalls.of(MiscordClient client, String space) => DiscordMoveCalls(
    moved: () => client.discordMoved(space: space),
    announce: () => client.announceDiscordMove(space: space),
    sendLinks: () => client.sendDiscordLinks(space: space),
    setReadOnly: (on) => client.setDiscordReadOnly(space: space, on_: on),
  );

  final Future<DiscordMoved> Function() moved;
  final Future<DiscordMoved> Function() announce;

  /// How many links it's sending.
  final Future<int> Function() sendLinks;
  final Future<DiscordMoved> Function(bool on) setReadOnly;
}

Future<void> showDiscordMoveDialog(
  BuildContext context, {
  required DiscordMoveCalls calls,
  required String serverName,
}) => showDialog<void>(
  context: context,
  builder: (_) => DiscordMoveDialog(calls: calls, serverName: serverName),
);

/// For the owner of a server brought over from Discord: how many of its
/// people have moved, telling them how, and closing Discord's side.
class DiscordMoveDialog extends StatefulWidget {
  const DiscordMoveDialog({super.key, required this.calls, required this.serverName});

  final DiscordMoveCalls calls;
  final String serverName;

  @override
  State<DiscordMoveDialog> createState() => _DiscordMoveDialogState();
}

class _DiscordMoveDialogState extends State<DiscordMoveDialog> {
  DiscordMoved? _moved;
  String? _error;

  /// What's being done: 'announce', 'links' or 'read only'.
  String? _working;

  /// Said after something was done.
  String? _done;

  @override
  void initState() {
    super.initState();
    _run('load', widget.calls.moved);
  }

  Future<void> _run(String what, Future<DiscordMoved?> Function() action, {String? done}) async {
    setState(() {
      _working = what;
      _error = null;
      _done = null;
    });
    try {
      final moved = await action();
      if (!mounted) return;
      setState(() {
        _moved = moved ?? _moved;
        _working = null;
        _done = done;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _working = null;
        _error = errorText(e);
      });
    }
  }

  void _announce() => _run('announce', widget.calls.announce, done: 'Posted in Discord.');

  Future<void> _sendLinks() async {
    var sending = 0;
    await _run('links', () async {
      sending = await widget.calls.sendLinks();
      return null;
    });
    if (mounted && _error == null) {
      setState(
        () => _done = sending == 0
            ? 'Everyone on Discord has their link already.'
            : 'Sending $sending ${sending == 1 ? 'link' : 'links'}, a second apart.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final moved = _moved;
    return SetupDialog(
      busy: _working != null,
      title: 'Moving from Discord',
      subtitle: 'Who has come over to ${widget.serverName}, and getting the rest here.',
      error: _error,
      body: moved == null
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: _working != null
                    ? const CircularProgressIndicator()
                    : Text('Couldn\'t ask the Discord bridge.', style: TextStyle(color: c.textMuted)),
              ),
            )
          : _body(c, moved),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
    );
  }

  Widget _body(MiscordColors c, DiscordMoved moved) {
    final busy = _working != null;
    final share = moved.members == 0 ? 0.0 : (moved.moved / moved.members).clamp(0.0, 1.0);
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 6),
      child: Text(
        text,
        style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.5),
      ),
    );
    Widget note(String text) => Text(text, style: TextStyle(color: c.textMuted, fontSize: 13));
    final others = moved.people.length - 4;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          moved.members == 0 ? '${moved.moved} moved' : '${moved.moved} of ${moved.members} have moved',
          key: const Key('discord-moved'),
          style: TextStyle(color: c.text, fontSize: 22, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(value: share, minHeight: 8, backgroundColor: c.chat),
        ),
        const SizedBox(height: 6),
        note(
          moved.invited == 0
              ? 'Nobody has asked for their link yet.'
              : '${moved.invited} ${moved.invited == 1 ? 'has' : 'have'} their own link.',
        ),
        if (moved.people.isNotEmpty) ...[
          const SizedBox(height: 10),
          for (final person in moved.people.take(4))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: person.name,
                      style: TextStyle(color: c.text),
                    ),
                    TextSpan(
                      text: '  is now ${person.userId}',
                      style: TextStyle(color: c.textMuted),
                    ),
                  ],
                ),
                style: const TextStyle(fontSize: 13),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          if (others > 0) note('and $others more'),
        ],
        heading('TELL EVERYONE'),
        note(
          moved.commands
              ? 'Posts in Discord that the server is moving. Each person types /\u2060miscord there to get their own '
                    'link, which only they see.'
              : 'Discord can\'t reach your server for /\u2060miscord (it has to be reachable from the internet), so the '
                    'post says links come by DM.',
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: busy ? null : _announce,
                icon: const Icon(Icons.campaign_outlined, size: 18),
                label: const Text('Post in Discord'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy ? null : _sendLinks,
                icon: const Icon(Icons.mail_outline_rounded, size: 18),
                label: const Text('DM everyone'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        note('DMs go to everyone who hasn\'t moved or had one yet, a second apart.'),
        if (_done case final done?) ...[
          const SizedBox(height: 8),
          Text(done, style: TextStyle(color: c.online, fontSize: 13)),
        ],
        heading('DISCORD\'S SIDE'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: moved.readOnly,
          onChanged: busy ? null : (on) => _run('read only', () => widget.calls.setReadOnly(on)),
          title: Text('Read only on Discord', style: TextStyle(color: c.text)),
          subtitle: Text(
            'Nobody posts there but Miscord, so everyone follows here. What\'s said here still shows there, '
            'and it\'s posted how to get your link.',
            style: TextStyle(color: c.textMuted, fontSize: 12),
          ),
        ),
      ],
    );
  }
}

/// On the sign-in screen: the Discord server a person's link takes them
/// to, and their invite code for signing up (copied as it's shown).
class DiscordJoinCard extends StatelessWidget {
  const DiscordJoinCard({super.key, required this.info});

  final DiscordJoinInfo info;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final token = info.registrationToken;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: c.chat, borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            info.claimed ? 'This link has been used' : 'Joining ${info.guild} as ${info.name}',
            style: TextStyle(color: c.text, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            info.claimed
                ? 'Sign in with the account that used it, and ${info.guild} is there.'
                : 'Sign in, or make an account, and you\'ll be in ${info.guild} with your roles.',
            style: TextStyle(color: c.textMuted, fontSize: 13),
          ),
          if (token != null && !info.claimed) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: 'Your invite code, if it asks: '),
                        TextSpan(
                          text: token,
                          style: TextStyle(color: c.text, fontFamily: 'monospace', fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    style: TextStyle(color: c.textMuted, fontSize: 13),
                  ),
                ),
                IconButton(
                  tooltip: 'Copy',
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  onPressed: () => Clipboard.setData(ClipboardData(text: token)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
