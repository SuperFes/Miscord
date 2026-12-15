/// Home's folders for conversations: the row of them above the direct
/// messages, and making or changing one.
library;

import 'package:material_ui/material_ui.dart';

import '../chat_folders.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'avatar.dart';
import 'server_setup.dart' show SetupDialog;
import '../l10n.dart';

/// What sort of conversation [room] is, on Home: [orphan] for a room in no
/// server.
ChatKind chatKindOf(RoomSummary room, {required bool orphan}) => orphan
    ? ChatKind.rooms
    : room.memberCount > BigInt.two
    ? ChatKind.groups
    : ChatKind.people;

/// The folders as chips: All, each folder (with how many of its
/// conversations are unread), and a way to make one. A right click or a
/// long press on a folder changes it.
class ChatFolderBar extends StatelessWidget {
  const ChatFolderBar({
    super.key,
    required this.folders,
    required this.open,
    required this.unreadIn,
    required this.onOpen,
    required this.onEdit,
  });

  final List<ChatFolder> folders;

  /// The open folder's ID; none for All.
  final String? open;
  final int Function(ChatFolder folder) unreadIn;
  final ValueChanged<String?> onOpen;

  /// Changes a folder, or with none makes one.
  final ValueChanged<ChatFolder?> onEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget chip({
      Key? key,
      required String label,
      required bool selected,
      required VoidCallback onTap,
      VoidCallback? onEdit,
      int unread = 0,
    }) => Padding(
      padding: const EdgeInsets.only(right: 6),
      child: GestureDetector(
        onSecondaryTap: onEdit,
        onLongPress: onEdit,
        child: Material(
          key: key,
          color: selected ? c.accent : c.panel,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: TextStyle(color: selected ? c.onAccent : c.text, fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  if (unread > 0) ...[
                    const SizedBox(width: 6),
                    Text(
                      '$unread',
                      style: TextStyle(
                        color: selected ? c.onAccent : c.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
        children: [
          chip(
            key: const ValueKey('folder-all'),
            label: context.l.all,
            selected: open == null,
            onTap: () => onOpen(null),
          ),
          for (final f in folders)
            chip(
              key: ValueKey('folder-${f.id}'),
              label: f.emoji == null ? f.name : '${f.emoji} ${f.name}',
              selected: open == f.id,
              unread: unreadIn(f),
              onTap: () => onOpen(f.id),
              onEdit: () => onEdit(f),
            ),
          if (folders.length < ChatFolder.most)
            IconButton(
              key: const ValueKey('folder-new'),
              tooltip: folders.isEmpty ? context.l.makeAFolder : context.l.newFolder,
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              onPressed: () => onEdit(null),
              icon: Icon(Icons.create_new_folder_outlined, color: c.textMuted),
            ),
        ],
      ),
    );
  }
}

/// What came of [ChatFolderDialog]: a folder to keep, or one to delete.
sealed class FolderEdit {
  const FolderEdit();
}

class FolderKept extends FolderEdit {
  const FolderKept(this.folder);

  final ChatFolder folder;
}

class FolderDeleted extends FolderEdit {
  const FolderDeleted(this.id);

  final String id;
}

/// Makes a folder, or with [folder] changes it: its name, whole kinds of
/// conversation, what it leaves out, and conversations put in by hand.
class ChatFolderDialog extends StatefulWidget {
  const ChatFolderDialog({super.key, this.folder, required this.conversations, this.putIn});

  final ChatFolder? folder;

  /// A new folder starts with this conversation in it.
  final String? putIn;

  /// Every conversation that can go in: DMs and rooms in no server.
  final List<RoomSummary> conversations;

  @override
  State<ChatFolderDialog> createState() => _ChatFolderDialogState();
}

class _ChatFolderDialogState extends State<ChatFolderDialog> {
  late final _name = TextEditingController(text: widget.folder?.name ?? '');
  late final _emoji = TextEditingController(text: widget.folder?.emoji ?? '');
  final _filter = TextEditingController();
  late var _kinds = {...?widget.folder?.kinds};
  late var _exclude = {...?widget.folder?.exclude};
  late final _rooms = [...?widget.folder?.rooms, if (widget.folder == null) ?widget.putIn];

  @override
  void dispose() {
    _name.dispose();
    _emoji.dispose();
    _filter.dispose();
    super.dispose();
  }

  bool get _ready => _name.text.trim().isNotEmpty && (_rooms.isNotEmpty || _kinds.isNotEmpty);

  void _save() {
    if (!_ready) return;
    final base = widget.folder ?? newChatFolder(_name.text.trim());
    final emoji = _emoji.text.trim();
    Navigator.pop(
      context,
      FolderKept(
        base.copyWith(
          name: _name.text.trim(),
          emoji: emoji.isEmpty ? null : emoji,
          clearEmoji: emoji.isEmpty,
          rooms: _rooms,
          kinds: _kinds,
          exclude: _exclude,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Text label(String text) => Text(
      text,
      style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700),
    );
    Widget check(String title, bool value, ValueChanged<bool> onChanged, {Key? key}) => CheckboxListTile(
      key: key,
      dense: true,
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: value,
      onChanged: (v) => onChanged(v ?? false),
      title: Text(title, style: TextStyle(color: c.text, fontSize: 14)),
    );
    final needle = _filter.text.trim().toLowerCase();
    final shown = [
      for (final r in widget.conversations)
        if (needle.isEmpty || (r.name ?? r.roomId).toLowerCase().contains(needle)) r,
    ];
    return SetupDialog(
      title: widget.folder == null ? context.l.newFolder : context.l.changeFolder,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              SizedBox(
                width: 64,
                child: TextField(
                  key: const ValueKey('folder-emoji'),
                  controller: _emoji,
                  maxLength: 8,
                  decoration: InputDecoration(labelText: context.l.emoji, counterText: ''),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  key: const ValueKey('folder-name'),
                  controller: _name,
                  autofocus: widget.folder == null,
                  maxLength: 24,
                  decoration: InputDecoration(
                    labelText: context.l.name,
                    hintText: context.l.workFamilyBots,
                    counterText: '',
                  ),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _save(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          label(context.l.everyOneOfThese),
          check(
            context.l.oneToOneMessages,
            _kinds.contains(ChatKind.people),
            (on) => setState(() => _kinds = on ? {..._kinds, ChatKind.people} : ({..._kinds}..remove(ChatKind.people))),
            key: const ValueKey('folder-people'),
          ),
          check(
            context.l.groupMessages,
            _kinds.contains(ChatKind.groups),
            (on) => setState(() => _kinds = on ? {..._kinds, ChatKind.groups} : ({..._kinds}..remove(ChatKind.groups))),
            key: const ValueKey('folder-groups'),
          ),
          check(
            context.l.roomsInNoServer,
            _kinds.contains(ChatKind.rooms),
            (on) => setState(() => _kinds = on ? {..._kinds, ChatKind.rooms} : ({..._kinds}..remove(ChatKind.rooms))),
            key: const ValueKey('folder-rooms'),
          ),
          const SizedBox(height: 8),
          label(context.l.leaveOut),
          check(
            'Muted',
            _exclude.contains(ChatExclusion.muted),
            (on) => setState(
              () => _exclude = on ? {..._exclude, ChatExclusion.muted} : ({..._exclude}..remove(ChatExclusion.muted)),
            ),
            key: const ValueKey('folder-no-muted'),
          ),
          check(
            'Read',
            _exclude.contains(ChatExclusion.read),
            (on) => setState(
              () => _exclude = on ? {..._exclude, ChatExclusion.read} : ({..._exclude}..remove(ChatExclusion.read)),
            ),
            key: const ValueKey('folder-no-read'),
          ),
          const SizedBox(height: 8),
          label('AND THESE CONVERSATIONS${_rooms.isEmpty ? '' : ' — ${_rooms.length}'}'),
          if (widget.conversations.length > 6)
            TextField(
              controller: _filter,
              decoration: InputDecoration(isDense: true, hintText: context.l.findAConversation),
              onChanged: (_) => setState(() {}),
            ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 260),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final r in shown)
                  CheckboxListTile(
                    key: ValueKey('folder-room-${r.roomId}'),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: _rooms.contains(r.roomId),
                    onChanged: (on) => setState(() {
                      _rooms.remove(r.roomId);
                      if (on ?? false) _rooms.add(r.roomId);
                    }),
                    secondary: Avatar(
                      userId: r.dmPartner ?? r.roomId,
                      name: r.name ?? r.roomId,
                      mxc: r.avatarUrl,
                      size: 28,
                    ),
                    title: Text(
                      r.name ?? r.roomId,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.text, fontSize: 14),
                    ),
                  ),
                if (widget.conversations.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: Text(context.l.noConversationsYet, style: TextStyle(color: c.textFaint, fontSize: 13)),
                  ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        if (widget.folder case final folder?)
          TextButton(
            key: const ValueKey('folder-delete'),
            onPressed: () => Navigator.pop(context, FolderDeleted(folder.id)),
            child: Text(context.l.delete2, style: TextStyle(color: c.mention)),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
        FilledButton(
          key: const ValueKey('folder-save'),
          style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
          onPressed: _ready ? _save : null,
          child: Text(widget.folder == null ? context.l.makeIt : context.l.save),
        ),
      ],
    );
  }
}

/// Opens [ChatFolderDialog] and keeps what comes of it in [folders].
Future<void> editChatFolder(
  BuildContext context,
  ChatFolders folders, {
  ChatFolder? folder,
  required List<RoomSummary> conversations,
  String? putIn,
}) async {
  final edit = await showDialog<FolderEdit>(
    context: context,
    builder: (_) => ChatFolderDialog(folder: folder, conversations: conversations, putIn: putIn),
  );
  try {
    switch (edit) {
      case FolderKept(:final folder):
        await folders.put(folder);
      case FolderDeleted(:final id):
        await folders.remove(id);
        if (openChatFolder.value == id) await setOpenChatFolder(null);
      case null:
    }
  } catch (e) {
    debugPrint('chat folders: $e');
  }
}
