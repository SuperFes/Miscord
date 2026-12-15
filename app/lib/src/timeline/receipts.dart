import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../rust/api/timeline_types.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/pressable.dart';
import '../l10n.dart';

/// Whether others' read receipts show beside messages, on this device.
final showReadReceipts = ValueNotifier(true);

const _showKey = 'show_read_receipts';

Future<void> loadReceiptSettings() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    showReadReceipts.value = prefs.getBool(_showKey) ?? true;
  } catch (e) {
    debugPrint('receipts: $e');
  }
}

Future<void> setShowReadReceipts(bool on) async {
  showReadReceipts.value = on;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_showKey, on);
}

/// Read receipt avatars this size, overlapping by [_overlap].
const _size = 18.0;
const _overlap = 6.0;

/// At most this many faces; beyond it the last gives way to a "+N" count.
const _maxFaces = 3;

/// "Mira", "Mira and Theo", "Mira, Theo and 4 others".
String readersSummary(List<String> names) {
  if (names.length == 1) return names.first;
  if (names.length <= 3) return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
  final others = names.length - 2;
  return '${names.take(2).join(', ')} and $others others';
}

/// How far our messages have got in a DM with one person.
class DmMarks {
  const DmMarks({this.seen, this.readers = const [], this.sent = const {}});

  /// Our newest message they've seen, while they haven't answered since:
  /// highlighted, with their face, to find at a glance.
  final String? seen;
  final List<String> readers;

  /// Ours sent since, not seen yet: a tick each, all at the bottom, so they
  /// go as they're read.
  final Set<String> sent;
}

/// Works out [DmMarks] from [entries], oldest first. They've seen what
/// their receipt is on and everything before it; a message of theirs means
/// they've seen everything before it too, and leaves nothing to mark.
DmMarks dmMarks(List<TimelineEntry> entries) {
  final sent = <String>{};
  for (final entry in entries.reversed) {
    if (entry is! TimelineEntry_Event) continue;
    final e = entry.field0;
    if (e.content is EntryContent_Notice || e.content is EntryContent_Joined) continue;
    if (!e.isOwn) break;
    final id = switch (e.id) {
      ItemId_Event(:final field0) => field0,
      ItemId_Transaction() => null,
    };
    if (e.readBy.isNotEmpty && id != null) return DmMarks(seen: id, readers: e.readBy, sent: sent);
    if (id != null && e.sendState is SendState_Sent) sent.add(id);
  }
  return DmMarks(sent: sent);
}

/// The tick on our message that's gone out but isn't seen yet.
class SentTick extends StatelessWidget {
  const SentTick({super.key});

  @override
  Widget build(BuildContext context) => Tooltip(
    message: context.l.sent,
    child: Icon(Icons.check_rounded, size: 14, color: context.colors.textMuted),
  );
}

/// Small faces of the people who have read up to a message, most recent at
/// the right. Hover for names; tap for the full list.
class ReadReceipts extends StatelessWidget {
  const ReadReceipts({super.key, required this.userIds, this.memberOf});

  final List<String> userIds;
  final Member? Function(String userId)? memberOf;

  String _name(String id) => displayName(id, memberOf?.call(id)?.name);

  void _showAll(BuildContext context) {
    final c = context.colors;
    showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: c.panel,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360, maxHeight: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                child: Text(
                  context.l.readBy(userIds.length),
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 16),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 12),
                  children: [
                    for (final id in userIds)
                      ListTile(
                        dense: true,
                        leading: Avatar(userId: id, name: _name(id), mxc: memberOf?.call(id)?.avatarUrl, size: 32),
                        title: Text(_name(id), style: TextStyle(color: c.text, fontSize: 14)),
                        subtitle: Text(id, style: TextStyle(color: c.textFaint, fontSize: 12)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: showReadReceipts,
    builder: (context, show, _) => show ? _faces(context) : const SizedBox.shrink(),
  );

  Widget _faces(BuildContext context) {
    final c = context.colors;
    final count = userIds.length;
    final faces = count > _maxFaces ? userIds.take(_maxFaces - 1).toList() : userIds;
    final extra = count - faces.length;

    Widget ring(Widget child) => Container(
      width: _size,
      height: _size,
      padding: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(color: c.chat, shape: BoxShape.circle),
      child: child,
    );

    // Left to right, ending with the most recent reader, who is painted on top.
    final slots = [
      for (final id in faces.reversed)
        ring(Avatar(userId: id, name: _name(id), mxc: memberOf?.call(id)?.avatarUrl, size: _size - 3)),
    ];
    final width = _size + (slots.length - 1) * (_size - _overlap);

    final readBy = context.l.readBy2(readersSummary([for (final id in userIds) _name(id)]));
    return Pressable(
      onTap: () => _showAll(context),
      label: readBy,
      shape: const StadiumBorder(),
      child: ExcludeSemantics(
        child: Tooltip(
          message: readBy,
          waitDuration: const Duration(milliseconds: 300),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (extra > 0)
                Padding(
                  padding: const EdgeInsets.only(right: 2),
                  child: Text(
                    '+$extra',
                    style: TextStyle(color: c.textMuted, fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
              SizedBox(
                width: width,
                height: _size,
                child: Stack(
                  children: [
                    for (var i = 0; i < slots.length; i++) Positioned(left: i * (_size - _overlap), child: slots[i]),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
