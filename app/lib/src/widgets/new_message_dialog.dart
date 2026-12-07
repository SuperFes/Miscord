import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'avatar.dart';
import '../errors.dart';

/// A conversation the dialog opened or created.
typedef StartedDm = ({String roomId, String name, bool group, bool selfNote});

/// Most people in a new group DM, as on Discord.
const maxGroupDm = 10;

/// A full Matrix user ID: `@name:server`.
final _userId = RegExp(r'^@[^:\s]+:[^\s]+$');

/// Asks who to message, then opens (or creates) the DM. Several people
/// make a group DM.
Future<StartedDm?> showNewMessageDialog(BuildContext context, MiscordClient client) => showDialog<StartedDm>(
  context: context,
  builder: (_) => NewMessageDialog(client: client),
);

/// Finds people as someone types: the homeserver's user directory, plus a
/// full Matrix ID it doesn't list.
mixin UserSearch<T extends StatefulWidget> on State<T> {
  MiscordClient get searchClient;

  /// How long typing has to pause before searching.
  Duration get searchDebounce;

  final query = TextEditingController();
  List<Profile> results = const [];
  bool searching = false;
  Timer? _timer;

  /// Ignores answers to searches that have since been replaced.
  int _search = 0;

  @override
  void dispose() {
    _timer?.cancel();
    query.dispose();
    super.dispose();
  }

  void onQueryChanged(String text) {
    _timer?.cancel();
    final term = text.trim();
    if (term.isEmpty) {
      setState(() {
        results = const [];
        searching = false;
      });
      return;
    }
    setState(() => searching = true);
    _timer = Timer(searchDebounce, () => _find(term));
  }

  Future<void> _find(String term) async {
    final search = ++_search;
    List<Profile> found;
    try {
      found = await searchClient.searchUsers(term: term);
    } catch (e) {
      found = const [];
      debugPrint('user search: $e');
    }
    if (!mounted || search != _search) return;
    // A full ID the directory doesn't know may still be someone on another server.
    if (_userId.hasMatch(term) && !found.any((p) => p.userId == term) && term != searchClient.userId()) {
      found = [Profile(userId: term), ...found];
    }
    setState(() {
      results = found;
      searching = false;
    });
  }
}

class NewMessageDialog extends StatefulWidget {
  const NewMessageDialog({super.key, required this.client, this.debounce = const Duration(milliseconds: 300)});

  final MiscordClient client;

  /// How long typing has to pause before searching.
  final Duration debounce;

  @override
  State<NewMessageDialog> createState() => _NewMessageDialogState();
}

class _NewMessageDialogState extends State<NewMessageDialog> with UserSearch {
  final _selected = <Profile>[];
  bool _starting = false;
  String? _error;

  @override
  MiscordClient get searchClient => widget.client;

  @override
  Duration get searchDebounce => widget.debounce;

  bool _isSelected(Profile p) => _selected.any((s) => s.userId == p.userId);

  void _toggle(Profile p) {
    setState(() {
      _error = null;
      if (_isSelected(p)) {
        _selected.removeWhere((s) => s.userId == p.userId);
      } else if (_selected.length < maxGroupDm - 1) {
        _selected.add(p);
      }
    });
  }

  String _name(Profile p) => displayName(p.userId, p.displayName);

  Future<void> _start() async {
    if (_selected.isEmpty) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final roomId = await widget.client.startDm(userIds: [for (final p in _selected) p.userId]);
      if (!mounted) return;
      Navigator.pop<StartedDm>(context, (
        roomId: roomId,
        name: _selected.map(_name).join(', '),
        group: _selected.length > 1,
        selfNote: false,
      ));
    } catch (e) {
      if (mounted) {
        setState(() {
          _starting = false;
          _error = 'Couldn\'t start the conversation: ${errorText(e)}';
        });
      }
    }
  }

  /// Opens the note to self, making it the first time.
  Future<void> _noteToSelf() async {
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final roomId = await widget.client.noteToSelf();
      if (!mounted) return;
      Navigator.pop<StartedDm>(context, (roomId: roomId, name: 'Note to self', group: false, selfNote: true));
    } catch (e) {
      if (mounted) {
        setState(() {
          _starting = false;
          _error = 'Couldn\'t open your note to self: ${errorText(e)}';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final group = _selected.length > 1;
    return Dialog(
      backgroundColor: c.sidebar,
      insetPadding: const EdgeInsets.all(16),
      shape: context.shapes.surface(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'New message',
                style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'Pick one person for a DM, or up to ${maxGroupDm - 1} for a group DM.',
                style: TextStyle(color: c.textMuted, fontSize: 13),
              ),
              const SizedBox(height: 14),
              if (_selected.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final p in _selected)
                        InputChip(
                          avatar: Avatar(userId: p.userId, name: _name(p), mxc: p.avatarUrl, size: 22),
                          label: Text(_name(p)),
                          onDeleted: _starting ? null : () => _toggle(p),
                          backgroundColor: c.elevated,
                          side: BorderSide.none,
                          labelStyle: TextStyle(color: c.text, fontSize: 13),
                          deleteIconColor: c.textMuted,
                        ),
                    ],
                  ),
                ),
              TextField(
                controller: query,
                autofocus: true,
                enabled: !_starting,
                onChanged: onQueryChanged,
                style: TextStyle(color: c.text),
                decoration: InputDecoration(
                  hintText: 'Name or @user:server',
                  prefixIcon: Icon(Icons.search_rounded, color: c.textFaint, size: 20),
                  suffixIcon: searching
                      ? const Padding(
                          padding: EdgeInsets.all(14),
                          child: SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 8),
              Flexible(child: _resultList(c)),
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(error, style: TextStyle(color: c.mention, fontSize: 13)),
                ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: _starting ? null : () => Navigator.pop(context), child: const Text('Cancel')),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _selected.isEmpty || _starting ? null : _start,
                    style: FilledButton.styleFrom(minimumSize: const Size(120, 40)),
                    child: _starting
                        ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(group ? 'Create group DM' : 'Message'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _resultList(MiscordColors c) {
    final term = query.text.trim();
    if (term.isEmpty || (!searching && results.isEmpty)) {
      final hint = Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          term.isEmpty
              ? 'Search people you share a room with, or type someone\'s full Matrix ID.'
              : 'Nobody found. Try their full Matrix ID, like @name:example.org.',
          textAlign: TextAlign.center,
          style: TextStyle(color: c.textFaint, fontSize: 13),
        ),
      );
      if (term.isNotEmpty || _selected.isNotEmpty) return hint;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NoteToSelfRow(enabled: !_starting, onTap: _noteToSelf),
          hint,
        ],
      );
    }
    final full = _selected.length >= maxGroupDm - 1;
    return ListView(
      shrinkWrap: true,
      children: [
        for (final p in results)
          PersonRow(
            profile: p,
            name: _name(p),
            enabled: !_starting && (_isSelected(p) || !full),
            onTap: () => _toggle(p),
            trailing: Icon(
              _isSelected(p) ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
              color: _isSelected(p) ? c.accent : c.textFaint,
              size: 22,
            ),
          ),
      ],
    );
  }
}

/// The note to self, offered before any search: a conversation with only
/// you in it, for notes, links and drafts.
class NoteToSelfRow extends StatelessWidget {
  const NoteToSelfRow({super.key, required this.onTap, this.enabled = true});

  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        customBorder: context.shapes.control(),
        hoverColor: c.hover,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle),
                child: const Icon(Icons.edit_note_rounded, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Note to self',
                      style: TextStyle(color: enabled ? c.text : c.textFaint, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      'Notes, links and drafts only you can see',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.textFaint, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: c.textFaint, size: 22),
            ],
          ),
        ),
      ),
    );
  }
}

/// Someone found by a [UserSearch]: avatar, name and ID, with [trailing]
/// on the right.
class PersonRow extends StatelessWidget {
  const PersonRow({
    super.key,
    required this.profile,
    required this.name,
    required this.trailing,
    this.enabled = true,
    this.onTap,
  });

  final Profile profile;
  final String name;
  final Widget trailing;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: enabled ? onTap : null,
        customBorder: context.shapes.control(),
        hoverColor: c.hover,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              Avatar(userId: profile.userId, name: name, mxc: profile.avatarUrl, size: 32),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: enabled ? c.text : c.textFaint, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      profile.userId,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.textFaint, fontSize: 12),
                    ),
                  ],
                ),
              ),
              trailing,
            ],
          ),
        ),
      ),
    );
  }
}
