/// A server's audit log, as Discord's: who kicked and banned, deleted
/// others' messages, and changed roles, pins, channels and settings,
/// newest first, gathered from the server and every channel we're in.
library;

import 'package:material_ui/material_ui.dart';

import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../timeline/message_tile.dart' show formatStamp;
import '../widgets/avatar.dart';
import '../l10n.dart';

/// Which entries to show.
enum AuditFilter {
  all,
  members,
  messages,
  roles,
  settings;

  const AuditFilter();
  String get label => switch (this) {
    AuditFilter.all => words.everything,
    AuditFilter.members => words.kicksBansAndTimeouts,
    AuditFilter.messages => words.messagesAndPins,
    AuditFilter.roles => words.rolesAndPermissions,
    AuditFilter.settings => words.channelsAndSettings,
  };

  bool shows(AuditAction a) => switch (this) {
    all => true,
    members => a == AuditAction.kick || a == AuditAction.ban || a == AuditAction.unban || a == AuditAction.timeout,
    messages => a == AuditAction.deleteMessage || a == AuditAction.pin,
    roles => a == AuditAction.roles,
    settings => a == AuditAction.channels || a == AuditAction.settings,
  };
}

IconData auditIcon(AuditAction a) => switch (a) {
  AuditAction.kick => Icons.logout_rounded,
  AuditAction.ban => Icons.block_rounded,
  AuditAction.unban => Icons.lock_open_rounded,
  AuditAction.timeout => Icons.timer_outlined,
  AuditAction.deleteMessage => Icons.delete_outline_rounded,
  AuditAction.pin => Icons.push_pin_outlined,
  AuditAction.roles => Icons.shield_outlined,
  AuditAction.channels => Icons.tag_rounded,
  AuditAction.settings => Icons.settings_outlined,
};

class AuditLogScreen extends StatefulWidget {
  const AuditLogScreen({super.key, required this.client, required this.serverId, required this.places});

  final MiscordClient client;
  final String serverId;

  /// What to call the server and its rooms: `#general`, a category's name.
  final Map<String, String> places;

  @override
  State<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<AuditLogScreen> {
  List<AuditEntry>? _entries;
  Object? _error;
  AuditFilter _filter = AuditFilter.all;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _entries = null;
      _error = null;
    });
    try {
      final entries = await widget.client.auditLog(serverId: widget.serverId);
      if (mounted) setState(() => _entries = entries);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final entries = _entries;
    final shown = [...?entries?.where((e) => _filter.shows(e.action))];
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(
        backgroundColor: c.sidebar,
        foregroundColor: c.text,
        title: Text(context.l.auditLog),
        actions: [IconButton(tooltip: context.l.refresh, icon: const Icon(Icons.refresh_rounded), onPressed: _load)],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    for (final f in AuditFilter.values) ...[
                      ChoiceChip(
                        label: Text(f.label),
                        selected: _filter == f,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _filter = f),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: switch ((entries, _error)) {
                  (_, final error?) => Center(
                    child: Text(context.l.couldntLoadTheAuditLog(error), style: TextStyle(color: c.textMuted)),
                  ),
                  (null, _) => const Center(child: CircularProgressIndicator()),
                  _ when shown.isEmpty => Center(
                    child: Text(context.l.nothingHereYet, style: TextStyle(color: c.textMuted)),
                  ),
                  _ => ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, i) => _AuditRow(entry: shown[i], place: widget.places[shown[i].roomId]),
                  ),
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Text(
                  context.l.fromTheRecentHistoryOfThe,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.textFaint, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AuditRow extends StatelessWidget {
  const _AuditRow({required this.entry, required this.place});

  final AuditEntry entry;
  final String? place;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final e = entry;
    final actor = e.actorName ?? e.actor;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: ShapeDecoration(color: c.sidebar, shape: context.shapes.surface(8)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(auditIcon(e.action), size: 20, color: e.action == AuditAction.ban ? c.mention : c.textMuted),
          const SizedBox(width: 12),
          Avatar(userId: e.actor, name: actor, size: 24),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: actor,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: ' ${e.text}'),
                    ],
                  ),
                  style: TextStyle(color: c.text),
                ),
                const SizedBox(height: 2),
                Text(
                  [?place, formatStamp(context, e.timestampMs)].join(' · '),
                  style: TextStyle(color: c.textFaint, fontSize: 12),
                ),
                if (e.reason case final reason?)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '“$reason”',
                      style: TextStyle(color: c.textMuted, fontStyle: FontStyle.italic),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
