import 'package:material_ui/material_ui.dart';

import '../rust/api/account_export.dart';
import '../theme.dart';
import '../l10n.dart';

/// Reading one conversation kept in an export: its messages oldest first,
/// by day, with a search.
class ArchiveReader extends StatefulWidget {
  const ArchiveReader({super.key, required this.export, required this.history});

  final AccountExport export;
  final ExportedHistory history;

  @override
  State<ArchiveReader> createState() => _ArchiveReaderState();
}

class _ArchiveReaderState extends State<ArchiveReader> {
  late final Future<List<ExportedMessage>> _messages = widget.export.history(roomId: widget.history.roomId);
  final _search = TextEditingController();
  bool _searching = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(
        backgroundColor: c.sidebar,
        foregroundColor: c.text,
        title: _searching
            ? TextField(
                key: const ValueKey('archive-search'),
                controller: _search,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(hintText: context.l.searchTheseMessages, border: InputBorder.none),
              )
            : Text(widget.history.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            key: const ValueKey('archive-search-toggle'),
            tooltip: _searching ? context.l.stopSearching : context.l.search,
            icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
            onPressed: () => setState(() {
              _searching = !_searching;
              _search.clear();
            }),
          ),
        ],
      ),
      body: FutureBuilder<List<ExportedMessage>>(
        future: _messages,
        builder: (context, snapshot) {
          final all = snapshot.data;
          if (all == null) return const Center(child: CircularProgressIndicator());
          final query = _search.text.trim().toLowerCase();
          final shown = query.isEmpty
              ? all
              : all
                    .where(
                      (m) =>
                          m.body.toLowerCase().contains(query) ||
                          (m.note?.toLowerCase().contains(query) ?? false) ||
                          m.senderName.toLowerCase().contains(query),
                    )
                    .toList();
          if (shown.isEmpty) {
            return Center(
              child: Text(
                query.isEmpty ? context.l.noMessages : context.l.nothingMatches,
                style: TextStyle(color: c.textMuted),
              ),
            );
          }
          final byId = {for (final m in all) m.id: m};
          final start = !widget.history.complete && query.isEmpty;
          return SelectionArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 860),
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  itemCount: shown.length + (start ? 1 : 0),
                  itemBuilder: (context, i) {
                    if (start && i == 0) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          context.l.onlyTheLaterMessagesTheEarlier,
                          style: TextStyle(color: c.textFaint, fontSize: 12),
                        ),
                      );
                    }
                    final index = i - (start ? 1 : 0);
                    final m = shown[index];
                    final before = index == 0 ? null : shown[index - 1];
                    return _MessageRow(
                      message: m,
                      before: before,
                      repliesTo: m.replyTo == null ? null : byId[m.replyTo],
                      // A search's matches each say who and when.
                      alwaysNamed: query.isNotEmpty,
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

DateTime _when(ExportedMessage m) => DateTime.fromMillisecondsSinceEpoch(m.timestampMs);

bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

class _MessageRow extends StatelessWidget {
  const _MessageRow({required this.message, required this.before, required this.repliesTo, required this.alwaysNamed});

  final ExportedMessage message;
  final ExportedMessage? before;
  final ExportedMessage? repliesTo;
  final bool alwaysNamed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l = MaterialLocalizations.of(context);
    final m = message;
    final when = _when(m);
    final previous = before;
    final newDay = previous == null || !_sameDay(_when(previous), when);
    final grouped =
        !alwaysNamed &&
        !newDay &&
        previous.sender == m.sender &&
        when.difference(_when(previous)).inMinutes < 7 &&
        repliesTo == null;
    final time = l.formatTimeOfDay(TimeOfDay.fromDateTime(when));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (newDay)
          Padding(
            padding: const EdgeInsets.only(top: 20, bottom: 8),
            child: Row(
              children: [
                Expanded(child: Divider(color: c.textFaint.withValues(alpha: 0.3))),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    l.formatFullDate(when),
                    style: TextStyle(color: c.textFaint, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
                Expanded(child: Divider(color: c.textFaint.withValues(alpha: 0.3))),
              ],
            ),
          ),
        if (!grouped)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: m.senderName,
                    style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                  ),
                  TextSpan(
                    text: '  $time',
                    style: TextStyle(color: c.textFaint, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        if (repliesTo case final quoted?)
          Container(
            margin: const EdgeInsets.symmetric(vertical: 2),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: c.textFaint.withValues(alpha: 0.5), width: 3)),
            ),
            child: Text(
              '${quoted.senderName}: ${quoted.note ?? quoted.body}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c.textMuted, fontSize: 13),
            ),
          ),
        if (m.note case final note?)
          Text(
            note,
            style: TextStyle(color: c.textMuted, fontStyle: FontStyle.italic),
          ),
        if (m.body.isNotEmpty)
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: m.kind == ExportedMessageKind.emote ? '* ${m.senderName} ${m.body}' : m.body),
                if (m.edited)
                  TextSpan(
                    text: context.l.edited,
                    style: TextStyle(color: c.textFaint, fontSize: 11),
                  ),
              ],
            ),
            style: TextStyle(color: m.kind == ExportedMessageKind.notice ? c.textMuted : c.text, height: 1.4),
          ),
      ],
    );
  }
}
