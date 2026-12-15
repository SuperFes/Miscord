/// A room's activity (settings changed, renamed, its topic, who changed
/// what) kept out of the conversation and in a panel of its own, opened
/// from the header, as Discord keeps it in the audit log. The conversation
/// is what people said.
library;

import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../rust/api/timeline_types.dart';
import '../theme.dart';
import 'message_tile.dart' show formatStamp;
import 'threads.dart' show PanelHeader;
import 'timeline_controller.dart';

/// The header's icon for it.
const roomActivityIcon = Icons.history_rounded;

/// Whether [entry] is the room's activity rather than something said.
bool isRoomActivity(TimelineEntry entry) => entry is TimelineEntry_Event && entry.field0.content is EntryContent_Notice;

/// Which of [entries] the conversation leaves out: the room's activity, and
/// a day's divider or the new-messages line with only that after it.
Set<int> hiddenFromConversation(List<TimelineEntry> entries) {
  final hidden = <int>{};
  // From the newest back: whether anything said comes after.
  var saidAfter = false;
  for (var i = entries.length - 1; i >= 0; i--) {
    final entry = entries[i];
    switch (entry) {
      case TimelineEntry_Event() when isRoomActivity(entry):
        hidden.add(i);
      case TimelineEntry_Event():
        saidAfter = true;
      case TimelineEntry_DateDivider():
        if (!saidAfter) hidden.add(i);
        saidAfter = false;
      case TimelineEntry_ReadMarker():
        if (!saidAfter) hidden.add(i);
      default:
        break;
    }
  }
  return hidden;
}

class RoomActivityPanel extends StatelessWidget {
  const RoomActivityPanel({
    super.key,
    required this.controller,
    required this.roomName,
    required this.resolveRoom,
    required this.onClose,
  });

  final TimelineController controller;
  final String roomName;
  final String? Function(String roomId) resolveRoom;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      color: c.chatFill,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelHeader(title: context.l.roomActivity, subtitle: '#$roomName', icon: roomActivityIcon, onClose: onClose),
          Expanded(
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) {
                // Newest first.
                final notices = [
                  for (final e in controller.entries.reversed)
                    if (e case TimelineEntry_Event(:final field0) when field0.content is EntryContent_Notice) field0,
                ];
                final more = !controller.reachedStart;
                if (notices.isEmpty && !more) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      context.l.noRoomActivity,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.textMuted),
                    ),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: notices.length + (more ? 1 : 0),
                  itemBuilder: (context, i) {
                    if (i == notices.length) {
                      return Padding(
                        padding: const EdgeInsets.all(12),
                        child: Center(
                          child: TextButton(
                            onPressed: () => controller.loadOlder().catchError((Object _) {}),
                            child: Text(context.l.loadEarlierActivity),
                          ),
                        ),
                      );
                    }
                    final e = notices[i];
                    final notice = e.content as EntryContent_Notice;
                    final subject = notice.room == null ? null : resolveRoom(notice.room!);
                    final text = notice.room == null
                        ? notice.text
                        : '${notice.text} ${subject == null ? context.l.aChannel : '#$subject'}';
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(Icons.arrow_forward_rounded, size: 16, color: c.online),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(text, style: TextStyle(color: c.text, fontSize: 14)),
                                Text(
                                  formatStamp(context, e.timestampMs),
                                  style: TextStyle(color: c.textFaint, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
