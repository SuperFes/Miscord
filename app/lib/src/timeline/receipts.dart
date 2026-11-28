import 'package:material_ui/material_ui.dart';

import '../rust/api/types.dart';
import '../theme.dart';
import '../widgets/avatar.dart';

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
                  'Read by ${userIds.length}',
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
  Widget build(BuildContext context) {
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

    return Tooltip(
      message: 'Read by ${readersSummary([for (final id in userIds) _name(id)])}',
      waitDuration: const Duration(milliseconds: 300),
      child: GestureDetector(
        onTap: () => _showAll(context),
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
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
