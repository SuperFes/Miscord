import 'package:material_ui/material_ui.dart';

import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'avatar.dart';
import 'server_setup.dart' show SetupDialog;
import '../errors.dart';
import '../l10n.dart';

/// The bots our homeserver offers, or none when it offers none (or the
/// client can't say). For deciding whether a server's settings show Bots.
Future<List<ServerBot>> offeredBots(MiscordClient client, String serverId) =>
    Future.sync(() => client.serverBots(serverId: serverId)).catchError((Object e) {
      debugPrint('bots: $e');
      return <ServerBot>[];
    });

/// The level a bot gets, said plainly; null for none worth mentioning.
String? botRights(int level) => switch (level) {
  >= 100 => 'Gets admin rights in the channels it\'s in.',
  >= 50 => 'Gets moderator rights in the channels it\'s in, which it needs to work.',
  > 0 => 'Gets a little more than everyone\'s level in the channels it\'s in.',
  _ => null,
};

/// Discord's "Add to server": the bots the homeserver offers, added to
/// channels of a server or taken out of them.
class BotsDialog extends StatefulWidget {
  const BotsDialog({
    super.key,
    required this.client,
    required this.serverId,
    required this.serverName,
    required this.channels,
  });

  final MiscordClient client;
  final String serverId;
  final String serverName;

  /// The server's text channels, as (id, name).
  final List<(String, String)> channels;

  @override
  State<BotsDialog> createState() => _BotsDialogState();
}

class _BotsDialogState extends State<BotsDialog> {
  List<ServerBot>? _bots;
  Object? _error;

  /// The bot just added, whose usage is shown.
  String? _added;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final bots = await widget.client.serverBots(serverId: widget.serverId);
      if (mounted) setState(() => _bots = bots);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _pick(ServerBot bot) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) =>
          BotChannelsDialog(client: widget.client, serverId: widget.serverId, bot: bot, channels: widget.channels),
    );
    if (saved != true || !mounted) return;
    final had = bot.channels.isNotEmpty;
    await _load();
    final now = _bots?.firstWhere((b) => b.userId == bot.userId, orElse: () => bot);
    if (mounted) setState(() => _added = !had && (now?.channels.isNotEmpty ?? false) ? bot.userId : null);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bots = _bots;
    final Widget body;
    if (_error != null) {
      body = Text('Couldn\'t load the bots: $_error', style: TextStyle(color: c.textMuted));
    } else if (bots == null) {
      body = const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (bots.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          context.l.yourHomeserverDoesntOfferAnyBots,
          textAlign: TextAlign.center,
          style: TextStyle(color: c.textFaint, fontSize: 13),
        ),
      );
    } else {
      body = ListView(shrinkWrap: true, children: [for (final b in bots) _row(c, b)]);
    }
    return SetupDialog(
      title: context.l.bots,
      subtitle: context.l.botsYourHomeserverOffersForS(widget.serverName),
      body: body,
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.done))],
    );
  }

  Widget _row(MiscordColors c, ServerBot b) {
    final names = {for (final (id, name) in widget.channels) id: name};
    final where = [
      for (final id in b.channels)
        if (names[id] case final name?) '#$name',
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Avatar(userId: b.userId, name: b.name, mxc: b.avatarUrl, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.name,
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                    ),
                    if (b.description.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(b.description, style: TextStyle(color: c.textMuted, fontSize: 13)),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        where.isEmpty ? 'Not in any channel' : 'In ${where.join(', ')}',
                        style: TextStyle(color: c.textFaint, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // The theme's buttons fill their width, which a row can't give.
              b.channels.isEmpty
                  ? FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size(72, 36)),
                      onPressed: () => _pick(b),
                      child: Text(context.l.add2),
                    )
                  : OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(72, 36)),
                      onPressed: () => _pick(b),
                      child: Text(context.l.channels),
                    ),
            ],
          ),
          if (_added == b.userId && b.usage.isNotEmpty) _usage(c, b),
        ],
      ),
    );
  }

  Widget _usage(MiscordColors c, ServerBot b) => Container(
    margin: const EdgeInsets.fromLTRB(52, 8, 0, 0),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: c.chat, borderRadius: BorderRadius.circular(8)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.l.isOnItsWayToUse(b.name),
          style: TextStyle(color: c.text, fontSize: 13, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 6),
        SelectableText(b.usage, style: TextStyle(color: c.textMuted, fontSize: 13)),
      ],
    ),
  );
}

/// Which of a server's channels a bot is in: ticking adds it there,
/// unticking takes it out. Pops true once saved.
class BotChannelsDialog extends StatefulWidget {
  const BotChannelsDialog({
    super.key,
    required this.client,
    required this.serverId,
    required this.bot,
    required this.channels,
  });

  final MiscordClient client;
  final String serverId;
  final ServerBot bot;
  final List<(String, String)> channels;

  @override
  State<BotChannelsDialog> createState() => _BotChannelsDialogState();
}

class _BotChannelsDialogState extends State<BotChannelsDialog> {
  late final Set<String> _picked = widget.bot.channels.isEmpty && widget.channels.length == 1
      ? {widget.channels.single.$1}
      : {...widget.bot.channels};
  bool _saving = false;
  String? _error;

  Set<String> get _had => widget.bot.channels.toSet();

  bool get _changed => _picked.length != _had.length || !_picked.containsAll(_had);

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final add = _picked.difference(_had).toList();
    final remove = _had.difference(_picked).toList();
    try {
      if (add.isNotEmpty) {
        await widget.client.addBot(serverId: widget.serverId, userId: widget.bot.userId, channels: add);
      }
      if (remove.isNotEmpty) {
        await widget.client.removeBot(serverId: widget.serverId, userId: widget.bot.userId, channels: remove);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final rights = botRights(widget.bot.level);
    return SetupDialog(
      title: widget.bot.channels.isEmpty ? 'Add ${widget.bot.name}' : '${widget.bot.name}\'s channels',
      subtitle: ['Pick the channels it\'s in. Unticking one takes it out.', ?rights].join(' '),
      error: _error,
      body: widget.channels.isEmpty
          ? Text(context.l.theServerHasNoTextChannels, style: TextStyle(color: c.textMuted))
          : ListView(
              shrinkWrap: true,
              children: [
                for (final (id, name) in widget.channels)
                  CheckboxListTile(
                    value: _picked.contains(id),
                    onChanged: _saving
                        ? null
                        : (on) => setState(() => on == true ? _picked.add(id) : _picked.remove(id)),
                    title: Text('#$name', style: TextStyle(color: c.text)),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                  ),
              ],
            ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context), child: Text(context.l.cancel)),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
          onPressed: _saving || !_changed ? null : _save,
          child: _saving
              ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(context.l.save),
        ),
      ],
    );
  }
}
