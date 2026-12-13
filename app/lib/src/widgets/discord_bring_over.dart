import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../errors.dart';
import '../rust/api/client.dart';
import '../theme.dart';
import 'avatar.dart';
import 'server_setup.dart';

/// Where a Discord bot is made.
const discordDeveloperPortal = 'https://discord.com/developers/applications';

/// The privileged intents the bridge needs, by the names the guide gives
/// them, as Discord's Developer Portal labels them.
const discordIntentNames = {'server_members': 'Server Members Intent', 'message_content': 'Message Content Intent'};

/// Brings a Discord server over through our server's Discord bridge: a
/// bot of the server's own (made once by its owner), then the server picked
/// from those the bot is in. Returns the new server's space ID.
Future<String?> showDiscordBringOverDialog(
  BuildContext context,
  MiscordClient client, {
  Future<bool> Function(Uri url)? openUrl,
}) => showDialog<String>(
  context: context,
  builder: (_) => DiscordBringOverDialog(
    bridge: DiscordBridgeCalls(
      status: client.discordBridgeStatus,
      check: (token) => client.checkDiscordBot(token: token),
      signIn: (token) => client.signInDiscordBot(token: token),
      signOut: client.signOutDiscordBot,
      bringOver: (guild) => client.bringOverDiscord(guildId: guild),
      setUpRelays: (space) => client.setUpDiscordRelays(space: space),
    ),
    openUrl: openUrl ?? _openExternally,
  ),
);

/// What the dialog asks of our server's Discord bridge.
class DiscordBridgeCalls {
  const DiscordBridgeCalls({
    required this.status,
    required this.check,
    required this.signIn,
    required this.signOut,
    required this.bringOver,
    this.setUpRelays,
  });

  final Future<DiscordBridgeStatus> Function() status;
  final Future<DiscordTokenCheck> Function(String token) check;
  final Future<DiscordBridgeStatus> Function(String token) signIn;
  final Future<DiscordBridgeStatus> Function() signOut;

  /// Brings a Discord server over and joins it: its space ID.
  final Future<String> Function(String guildId) bringOver;

  /// Gives a server brought over the relays its channels are still without
  /// (bringing it over does this too): how many are left without one.
  final Future<int> Function(String space)? setUpRelays;
}

Future<bool> _openExternally(Uri url) => launchUrl(url, mode: LaunchMode.externalApplication);

enum _Step { loading, bot, pick }

class DiscordBringOverDialog extends StatefulWidget {
  const DiscordBringOverDialog({super.key, required this.bridge, this.openUrl = _openExternally});

  final DiscordBridgeCalls bridge;
  final Future<bool> Function(Uri url) openUrl;

  @override
  State<DiscordBringOverDialog> createState() => _DiscordBringOverDialogState();
}

class _DiscordBringOverDialogState extends State<DiscordBringOverDialog> {
  var _step = _Step.loading;
  final _token = TextEditingController();
  DiscordBridgeStatus? _status;
  String? _picked;
  bool _working = false;
  String? _error;
  Timer? _poll;

  /// The link that adds the bot to a server, from the check before signing
  /// in: the bridge may not say it yet while it's still connecting.
  String? _checkedInvite;

  @override
  void initState() {
    super.initState();
    _refresh(first: true);
  }

  @override
  void dispose() {
    _poll?.cancel();
    _token.dispose();
    super.dispose();
  }

  /// Asks the bridge where we stand; the bot's servers are asked for
  /// again every few seconds while they're shown, so one it's just been
  /// added to turns up.
  Future<void> _refresh({bool first = false}) async {
    try {
      final status = await widget.bridge.status();
      if (!mounted) return;
      setState(() {
        _status = status;
        if (first) _step = status.signedIn ? _Step.pick : _Step.bot;
        if (first) _error = null;
      });
      _keepPolling();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (first) _step = _Step.bot;
        _error = 'Couldn\'t reach the Discord bridge: ${errorText(e)}';
      });
    }
  }

  void _keepPolling() {
    _poll?.cancel();
    if (_step != _Step.pick) return;
    _poll = Timer(const Duration(seconds: 4), () {
      if (mounted && !_working && _step == _Step.pick) _refresh();
    });
  }

  Future<void> _signIn() async {
    final token = _token.text.trim();
    if (token.isEmpty || _working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final check = await widget.bridge.check(token);
      if (check.missing.isNotEmpty) {
        final names = check.missing.map((m) => discordIntentNames[m] ?? m).join(' and ');
        if (mounted) {
          setState(() {
            _working = false;
            _error =
                '${check.bot.name} still has $names off. Turn ${check.missing.length == 1 ? 'it' : 'them'} on '
                'under Bot in the Developer Portal, save, then try again.';
          });
        }
        return;
      }
      _checkedInvite = check.inviteUrl.isEmpty ? null : check.inviteUrl;
      final status = await widget.bridge.signIn(token);
      if (!mounted) return;
      _token.clear();
      setState(() {
        _status = status;
        _step = _Step.pick;
        _working = false;
      });
      _keepPolling();
    } catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _error = errorText(e);
        });
      }
    }
  }

  Future<void> _signOut() async {
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final status = await widget.bridge.signOut();
      if (!mounted) return;
      setState(() {
        _status = status;
        _picked = null;
        _checkedInvite = null;
        _step = _Step.bot;
        _working = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _error = 'Couldn\'t take the bot back: ${errorText(e)}';
        });
      }
    }
  }

  Future<void> _bringOver() async {
    final guild = _status?.guilds.where((g) => g.id == _picked).firstOrNull;
    if (guild == null || _working) return;
    _poll?.cancel();
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final space = await widget.bridge.bringOver(guild.id);
      if (mounted) Navigator.pop(context, space);
    } catch (e) {
      if (mounted) {
        setState(() {
          _working = false;
          _error = 'Couldn\'t bring ${guild.name} over: ${errorText(e)}';
        });
        _keepPolling();
      }
    }
  }

  /// Opens a server brought over already, catching up on its relays
  /// meanwhile (it may have new channels, or some that timed out).
  void _openBroughtOver(String space) {
    widget.bridge.setUpRelays?.call(space).ignore();
    Navigator.pop(context, space);
  }

  Future<void> _open(String url) async {
    if (!await widget.openUrl(Uri.parse(url)) && mounted) {
      setState(() => _error = 'Couldn\'t open $url');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bot = _status?.bot;
    final picked = _status?.guilds.where((g) => g.id == _picked).firstOrNull;
    return SetupDialog(
      busy: _working,
      title: switch (_step) {
        _Step.loading || _Step.bot => 'Bring over a Discord server',
        _Step.pick => 'Pick the server',
      },
      subtitle: switch (_step) {
        _Step.loading => null,
        _Step.bot =>
          'It arrives with its channels and recent messages, and Discord\'s side keeps talking with this one while '
              'people move. First, the server needs a bot of its own: whoever owns it on Discord makes one, once.',
        _Step.pick =>
          'Add ${bot == null || bot.name.isEmpty ? 'your bot' : bot.name} to your Discord server, then pick it here.',
      },
      error: _error,
      body: switch (_step) {
        _Step.loading => const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
        _Step.bot => _botStep(),
        _Step.pick => _pickStep(),
      },
      actions: switch (_step) {
        _Step.loading => [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel'))],
        _Step.bot => [
          TextButton(onPressed: _working ? null : () => Navigator.pop(context), child: const Text('Cancel')),
          WorkingButton(label: 'Next', working: _working, onPressed: _signIn),
        ],
        _Step.pick => [
          TextButton(onPressed: _working ? null : _signOut, child: const Text('Change bot')),
          WorkingButton(
            label: picked?.space != null ? 'Open it' : 'Bring over',
            working: _working,
            onPressed: picked == null
                ? null
                : picked.space != null
                ? () => _openBroughtOver(picked.space!)
                : _bringOver,
          ),
        ],
      },
    );
  }

  Widget _botStep() {
    final c = context.colors;
    Widget step(int n, List<InlineSpan> text) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: c.accent.withValues(alpha: 0.15), shape: BoxShape.circle),
            child: Text(
              '$n',
              style: TextStyle(color: c.accent, fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(children: text),
              style: TextStyle(color: c.text, fontSize: 14, height: 1.35),
            ),
          ),
        ],
      ),
    );
    const bold = TextStyle(fontWeight: FontWeight.w700);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        step(1, const [
          TextSpan(text: 'In Discord\'s Developer Portal, make a '),
          TextSpan(text: 'New Application', style: bold),
          TextSpan(text: ', named for your community.'),
        ]),
        Padding(
          padding: const EdgeInsets.only(left: 32, bottom: 12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => _open(discordDeveloperPortal),
              icon: const Icon(Icons.open_in_new_rounded, size: 18),
              label: const Text('Open the Developer Portal'),
            ),
          ),
        ),
        step(2, const [
          TextSpan(text: 'Under '),
          TextSpan(text: 'Bot', style: bold),
          TextSpan(text: ', turn on '),
          TextSpan(text: 'Server Members Intent', style: bold),
          TextSpan(text: ' and '),
          TextSpan(text: 'Message Content Intent', style: bold),
          TextSpan(text: ', and save.'),
        ]),
        step(3, const [
          TextSpan(text: 'Still under Bot, '),
          TextSpan(text: 'Reset Token', style: bold),
          TextSpan(text: ', copy it, and paste it here.'),
        ]),
        const SizedBox(height: 4),
        const FieldLabel('Bot token'),
        TextField(
          key: const Key('discord-token'),
          controller: _token,
          enabled: !_working,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _signIn(),
        ),
        const SizedBox(height: 8),
        Text(
          'The token goes to your Matrix server\'s bridge, which signs in to Discord as the bot. Only a bot: '
          'never paste your own account\'s token.',
          style: TextStyle(color: c.textMuted, fontSize: 12),
        ),
      ],
    );
  }

  Widget _pickStep() {
    final c = context.colors;
    final status = _status;
    final guilds = status?.guilds ?? const <DiscordGuild>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (status?.inviteUrl ?? _checkedInvite case final invite?)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: _working ? null : () => _open(invite),
              icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
              label: const Text('Add the bot to a Discord server'),
            ),
          ),
        if (status != null && status.signedIn && !status.connected)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'The bridge isn\'t connected to Discord just now. It keeps trying.',
              style: TextStyle(color: c.textMuted, fontSize: 13),
            ),
          ),
        const SizedBox(height: 16),
        const FieldLabel('Servers the bot is in'),
        if (guilds.isEmpty)
          Text(
            (status?.inviteUrl ?? _checkedInvite) != null
                ? 'Waiting for the bot to join one: open the link above, pick your server in Discord and authorize it.'
                : 'Waiting for the bot to join one. Add it to your Discord server from its page in the Developer '
                      'Portal (OAuth2, then URL Generator, with the bot scope), and it shows here.',
            style: TextStyle(color: c.textMuted, fontSize: 13),
          ),
        RadioGroup<String>(
          groupValue: _picked,
          onChanged: (id) {
            if (id != null && !_working) setState(() => _picked = id);
          },
          child: Column(
            children: [
              for (final guild in guilds)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _GuildTile(guild: guild, selected: guild.id == _picked),
                ),
            ],
          ),
        ),
        if (_working && _picked != null && guilds.any((g) => g.id == _picked && g.space == null))
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Making its channels and bringing in recent messages. A big server takes a minute.',
              style: TextStyle(color: c.textMuted, fontSize: 13),
            ),
          ),
      ],
    );
  }
}

class _GuildTile extends StatelessWidget {
  const _GuildTile({required this.guild, required this.selected});

  final DiscordGuild guild;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: selected ? c.hover : c.elevated,
      shape: context.shapes.control(),
      child: InkWell(
        onTap: () => RadioGroup.maybeOf<String>(context)?.onChanged(guild.id),
        customBorder: context.shapes.control(),
        hoverColor: c.hover,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
          child: Row(
            children: [
              Avatar(
                userId: guild.id,
                name: guild.name,
                mxc: guild.icon.isEmpty ? null : guild.icon,
                size: 36,
                shape: context.shapes.icon(36),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      guild.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                    ),
                    if (guild.space != null)
                      Text('Brought over already', style: TextStyle(color: c.textMuted, fontSize: 12)),
                  ],
                ),
              ),
              Radio<String>(value: guild.id),
            ],
          ),
        ),
      ),
    );
  }
}
