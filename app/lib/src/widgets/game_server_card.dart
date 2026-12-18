import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../rust/api/timeline_types.dart';
import '../theme.dart';

/// A game server's status, as the Workflows bot keeps it: up or down, who's
/// playing out of how many, the map, and its address with a button to copy
/// it into the game.
class GameServerCard extends StatelessWidget {
  const GameServerCard({super.key, required this.status});

  final GameServerStatus status;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final up = status.up;
    final colour = up ? c.online : c.textFaint;
    final since = status.sinceMs == BigInt.zero ? null : DateTime.fromMillisecondsSinceEpoch(status.sinceMs.toInt());
    final details = [
      if (status.motd.isNotEmpty && status.motd != status.name) status.motd,
      if (status.version.isNotEmpty) status.version,
    ].join(' · ');
    return Container(
      key: const ValueKey('game-server-card'),
      constraints: const BoxConstraints(maxWidth: 420),
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.sidebar,
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: colour, width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                status.game == 'minecraft' ? Icons.grass_rounded : Icons.sports_esports_rounded,
                size: 18,
                color: c.textMuted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  status.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 15),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: colour.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 8, color: colour),
                    const SizedBox(width: 5),
                    Text(
                      up ? context.l.gameServerUp : context.l.gameServerDown,
                      style: TextStyle(color: c.text, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (up) ...[
            const SizedBox(height: 8),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: context.l.gameServerPlayers('${status.players}', '${status.max}'),
                    style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                  ),
                  if (status.map.isNotEmpty) TextSpan(text: ' · ${status.map}'),
                ],
              ),
              style: TextStyle(color: c.textMuted, fontSize: 13),
            ),
          ],
          if (details.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              details,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c.textMuted, fontSize: 12),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  status.address,
                  maxLines: 1,
                  style: TextStyle(color: c.text, fontFamily: 'monospace', fontSize: 13),
                ),
              ),
              IconButton(
                tooltip: context.l.copyServerAddress,
                visualDensity: VisualDensity.compact,
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: status.address));
                  if (context.mounted) {
                    ScaffoldMessenger.maybeOf(context)
                        ?.showSnackBar(SnackBar(content: Text(context.l.serverAddressCopied)));
                  }
                },
                icon: Icon(Icons.copy_rounded, size: 18, color: c.textMuted),
              ),
            ],
          ),
          if (since != null)
            Text(
              context.l.gameServerSince(DateFormat.MMMd().add_jm().format(since)),
              style: TextStyle(color: c.textFaint, fontSize: 11),
            ),
        ],
      ),
    );
  }
}
