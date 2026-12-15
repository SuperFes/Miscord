import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

import '../appearance.dart';
import '../clock.dart';
import '../message_header.dart';
import '../theme.dart';
import '../widgets/chat_preview.dart';
import '../l10n.dart';

/// Lays out the line above each message: which pieces show, in what order,
/// and how its time is written, with the chat shown as it'll look. Cozy and
/// compact each have their own, and phones and computers theirs.
class MessageHeaderScreen extends StatefulWidget {
  const MessageHeaderScreen({super.key, required this.appearance});

  final Appearance appearance;

  @override
  State<MessageHeaderScreen> createState() => _MessageHeaderScreenState();
}

/// The shown pieces of [layout], for a line under the setting that opens
/// this.
String headerSummary(HeaderLayout layout) => layout.shown.map((p) => p.label).join(' · ');

IconData _icon(HeaderPiece piece) => switch (piece) {
  HeaderPiece.name => Icons.person_outline_rounded,
  HeaderPiece.serverTag => Icons.shield_outlined,
  HeaderPiece.pronouns => Icons.record_voice_over_outlined,
  HeaderPiece.role => Icons.military_tech_outlined,
  HeaderPiece.tags => Icons.sell_outlined,
  HeaderPiece.time => Icons.schedule_rounded,
  HeaderPiece.localTime => Icons.public_rounded,
  HeaderPiece.status => Icons.chat_bubble_outline_rounded,
  HeaderPiece.playing => Icons.sports_esports_outlined,
};

String _about(HeaderPiece piece) => switch (piece) {
  HeaderPiece.name => 'Always shown. In their role\'s colour, or the one they picked',
  HeaderPiece.serverTag => 'The tag of a server they chose to wear',
  HeaderPiece.pronouns => 'From their profile',
  HeaderPiece.role => 'Their highest role in the server',
  HeaderPiece.tags => 'The labels you gave them; only you see them',
  HeaderPiece.time => 'When they sent it, written as you choose below',
  HeaderPiece.localTime =>
    'The time where they were, if they show their time zone on their profile; left out when it was the same as yours',
  HeaderPiece.status => 'The status they had when they sent it, if they send it with their messages',
  HeaderPiece.playing => 'The game or music they had on when they sent it, if they share that with their messages',
};

class _MessageHeaderScreenState extends State<MessageHeaderScreen> {
  late MessageDensity _editing = widget.appearance.value.density;

  Appearance get _appearance => widget.appearance;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListenableBuilder(
      listenable: _appearance,
      builder: (context, _) {
        final s = _appearance.value;
        final compact = _editing == MessageDensity.compact;
        final layout = compact ? s.compactHeader : s.cozyHeader;
        final standard = compact ? HeaderLayout.compact : HeaderLayout.cozy;
        void save(HeaderLayout next) => _appearance.setHeader(_editing, next);
        Text detail(String text) => Text(text, style: TextStyle(color: c.textMuted, height: 1.3));
        Widget heading(String text) => Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 8),
          child: Text(
            text.toUpperCase(),
            style: TextStyle(color: c.textFaint, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
          ),
        );
        final tagsOff = !s.showsFlair(Flair.serverTags);

        return Scaffold(
          backgroundColor: c.chat,
          appBar: AppBar(
            backgroundColor: c.sidebar,
            foregroundColor: c.text,
            title: Text(context.l.messageHeader),
            actions: [
              TextButton(onPressed: layout == standard ? null : () => save(standard), child: Text(context.l.reset)),
              const SizedBox(width: 8),
            ],
          ),
          body: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Kept in sight while the pieces below are moved about.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SegmentedButton<MessageDensity>(
                          segments: [
                            for (final (density, name) in const [
                              (MessageDensity.cozy, 'Cozy'),
                              (MessageDensity.compact, 'Compact'),
                            ])
                              ButtonSegment(
                                value: density,
                                label: Text(density == s.density ? '$name (in use)' : name),
                              ),
                          ],
                          selected: {_editing},
                          showSelectedIcon: false,
                          onSelectionChanged: (picked) => setState(() => _editing = picked.single),
                        ),
                        const SizedBox(height: 12),
                        ChatPreview(look: s.copyWith(density: _editing)),
                      ],
                    ),
                  ),
                  Divider(height: 1, color: c.border),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          heading('What shows, in order'),
                          detail(
                            'Drag a piece by its handle to move it; switch it off to leave it out. '
                            '${_appearance.phone ? 'Your phones' : 'Your computers'} share this; '
                            '${_appearance.phone ? 'computers' : 'phones'} keep their own.',
                          ),
                          const SizedBox(height: 4),
                          ReorderableListView(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            buildDefaultDragHandles: false,
                            onReorderItem: (from, to) => save(layout.moved(from, to)),
                            children: [
                              for (final (i, piece) in layout.pieces.indexed)
                                _PieceRow(
                                  key: ValueKey(piece),
                                  index: i,
                                  piece: piece,
                                  icon: _icon(piece),
                                  about: piece == HeaderPiece.serverTag && tagsOff
                                      ? 'Off while server tags are hidden, under Other people\'s flair'
                                      : _about(piece),
                                  on: layout.shows(piece) && !(piece == HeaderPiece.serverTag && tagsOff),
                                  onChanged: piece == HeaderPiece.name || (piece == HeaderPiece.serverTag && tagsOff)
                                      ? null
                                      : (on) => save(layout.withShown(piece, on)),
                                  onMove: (by) {
                                    final to = (i + by).clamp(0, layout.pieces.length - 1);
                                    if (to != i) save(layout.moved(i, to));
                                  },
                                  first: i == 0,
                                  last: i == layout.pieces.length - 1,
                                ),
                            ],
                          ),
                          heading('The time'),
                          RadioGroup<StampStyle>(
                            groupValue: layout.stamp,
                            onChanged: (stamp) {
                              if (stamp != null) save(layout.withStamp(stamp));
                            },
                            child: Column(
                              children: [
                                for (final stamp in StampStyle.values)
                                  RadioListTile<StampStyle>(
                                    contentPadding: EdgeInsets.zero,
                                    value: stamp,
                                    title: Text(stamp.label, style: TextStyle(color: c.text)),
                                    subtitle: detail(_examples(context, stamp, s.clock)),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            context.l.clock,
                            style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
                          ),
                          const SizedBox(height: 4),
                          detail('For every time in Miscord, cozy or compact.'),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final style in ClockStyle.values)
                                ChoiceChip(
                                  label: Text(
                                    style == ClockStyle.system
                                        ? '${style.label} (${const ClockLook().use24(context) ? '24' : '12'}-hour)'
                                        : style.label,
                                  ),
                                  selected: s.clock.style == style,
                                  onSelected: (_) =>
                                      _appearance.setClock(ClockLook(style: style, seconds: s.clock.seconds)),
                                ),
                            ],
                          ),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: s.clock.seconds,
                            onChanged: (on) => _appearance.setClock(ClockLook(style: s.clock.style, seconds: on)),
                            title: Text(context.l.seconds, style: TextStyle(color: c.text)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// A time of a few minutes ago and one of days ago, written as [stamp].
  String _examples(BuildContext context, StampStyle stamp, ClockLook look) {
    final now = clock();
    final recent = now.subtract(const Duration(minutes: 5));
    final older = DateTime(now.year, now.month, now.day - 3, 21, 40);
    return '${formatStampAs(context, recent, stamp, look, now: now)}  ·  '
        '${formatStampAs(context, older, stamp, look, now: now)}';
  }
}

/// One piece: a handle to drag it by, what it is, and whether it shows.
/// Long-pressing anywhere on it drags it too, as phones expect; arrows in
/// its menu move it for those who'd rather not drag.
class _PieceRow extends StatelessWidget {
  const _PieceRow({
    super.key,
    required this.index,
    required this.piece,
    required this.icon,
    required this.about,
    required this.on,
    required this.onChanged,
    required this.onMove,
    required this.first,
    required this.last,
  });

  final int index;
  final HeaderPiece piece;
  final IconData icon;
  final String about;
  final bool on;
  final ValueChanged<bool>? onChanged;
  final ValueChanged<int> onMove;
  final bool first;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      customSemanticsActions: {
        if (!first) CustomSemanticsAction(label: context.l.moveUp): () => onMove(-1),
        if (!last) CustomSemanticsAction(label: context.l.moveDown): () => onMove(1),
      },
      child: ReorderableDelayedDragStartListener(
        index: index,
        child: Material(
          color: c.chat,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                ReorderableDragStartListener(
                  index: index,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Tooltip(
                      message: context.l.dragToMove,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(0, 12, 12, 12),
                        child: Icon(Icons.drag_indicator_rounded, color: c.textFaint),
                      ),
                    ),
                  ),
                ),
                Icon(icon, size: 20, color: on ? c.text : c.textFaint),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        piece.label,
                        style: TextStyle(color: on ? c.text : c.textMuted, fontWeight: FontWeight.w500),
                      ),
                      Text(about, style: TextStyle(color: c.textMuted, fontSize: 12.5, height: 1.3)),
                    ],
                  ),
                ),
                PopupMenuButton<int>(
                  tooltip: context.l.move,
                  icon: Icon(Icons.more_vert_rounded, color: c.textFaint, size: 20),
                  onSelected: onMove,
                  itemBuilder: (_) => [
                    PopupMenuItem(value: -100, enabled: !first, child: Text(context.l.moveToTheStart)),
                    PopupMenuItem(value: -1, enabled: !first, child: Text(context.l.moveUp)),
                    PopupMenuItem(value: 1, enabled: !last, child: Text(context.l.moveDown)),
                    PopupMenuItem(value: 100, enabled: !last, child: Text(context.l.moveToTheEnd)),
                  ],
                ),
                if (piece == HeaderPiece.name)
                  // Not a switch that can't be moved, which reads as off.
                  SizedBox(
                    width: 60,
                    child: Tooltip(
                      message: context.l.alwaysShown,
                      child: Icon(Icons.lock_outline_rounded, size: 20, color: c.textFaint),
                    ),
                  )
                else
                  Switch(value: on, onChanged: onChanged),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
