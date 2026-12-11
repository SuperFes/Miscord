/// Private tags on people, as Lemmy's: labels only we see ("Argumentative",
/// "Knows Rust") beside their names, everywhere or in one server only. The
/// core keeps them sealed in the account; see `user_tags.rs`.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'errors.dart';
import 'rust/api/client.dart';
import 'rust/api/types.dart';
import 'theme.dart';
import 'themes.dart' show legible;
import 'widgets/avatar.dart' show parseHexColor;
import 'widgets/server_setup.dart' show SetupDialog;

/// The longest label, as the core keeps it.
const tagLabelMax = 32;

/// The most tags on one person, as the core keeps them.
const tagsPerPersonMax = 8;

/// Colours offered for a tag; none is the plain look.
const tagSwatches = [
  ('#ed4245', 'Red'),
  ('#faa61a', 'Orange'),
  ('#fee75c', 'Yellow'),
  ('#57f287', 'Green'),
  ('#00b0f4', 'Blue'),
  ('#eb459e', 'Pink'),
  ('#9b59b6', 'Purple'),
];

/// Our tags as this device sees them, kept up to date.
class UserTagStore extends ChangeNotifier {
  UserTagStore(Stream<UserTagsView> views, this._save) {
    _sub = views.listen(_arrived, onError: (Object e) => debugPrint('user tags: $e'));
  }

  factory UserTagStore.of(MiscordClient client) =>
      UserTagStore(client.watchUserTags(), (userId, tags) => client.setUserTags(userId: userId, tags: tags));

  final Future<void> Function(String userId, List<UserTag> tags) _save;
  late final StreamSubscription<UserTagsView> _sub;
  Map<String, List<UserTag>> _people = const {};

  /// There are tags, but this device has no key for them yet.
  bool locked = false;

  void _arrived(UserTagsView view) {
    _people = {for (final p in view.people) p.userId: p.tags};
    locked = view.locked;
    notifyListeners();
  }

  /// All of [userId]'s tags, wherever they show.
  List<UserTag> all(String userId) => _people[userId] ?? const [];

  /// [userId]'s tags that show in [server] (or outside servers, with none).
  List<UserTag> shownIn(String userId, String? server) => [
    for (final t in all(userId))
      if (t.server == null || t.server == server) t,
  ];

  /// Puts [tags] on [userId], replacing theirs.
  Future<void> set(String userId, List<UserTag> tags) async {
    final before = _people;
    _people = {...before, userId: tags}..removeWhere((_, t) => t.isEmpty);
    notifyListeners();
    try {
      await _save(userId, tags);
    } catch (_) {
      _people = before;
      notifyListeners();
      rethrow;
    }
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

/// The tags, and the server open now, for whatever's under it.
class UserTagScope extends InheritedNotifier<UserTagStore> {
  const UserTagScope({super.key, required UserTagStore store, this.server, this.serverName, required super.child})
    : super(notifier: store);

  /// The server open now (its space's room ID), for tags kept to one.
  final String? server;
  final String? serverName;

  static UserTagScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<UserTagScope>();

  @override
  bool updateShouldNotify(UserTagScope oldWidget) =>
      oldWidget.server != server || oldWidget.serverName != serverName || super.updateShouldNotify(oldWidget);

  /// [child] under the same tags as [context], for a route above it.
  static Widget carry(BuildContext context, Widget child) {
    final scope = context.getInheritedWidgetOfExactType<UserTagScope>();
    if (scope == null) return child;
    return UserTagScope(store: scope.notifier!, server: scope.server, serverName: scope.serverName, child: child);
  }
}

/// One tag, as a small chip with a tag mark, so it isn't taken for a label
/// they gave themselves.
class UserTagChip extends StatelessWidget {
  const UserTagChip({super.key, required this.tag, this.size = 11, this.onDeleted});

  final UserTag tag;
  final double size;
  final VoidCallback? onDeleted;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = switch (parseHexColor(tag.color)) {
      final picked? => legible(picked, c.chat),
      null => c.textMuted,
    };
    return Container(
      padding: EdgeInsets.symmetric(horizontal: size * 0.45, vertical: size * 0.1),
      decoration: ShapeDecoration(
        color: color.withValues(alpha: 0.12),
        shape: StadiumBorder(side: BorderSide(color: color.withValues(alpha: 0.5))),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.sell_outlined, size: size, color: color),
          SizedBox(width: size * 0.3),
          Flexible(
            child: Text(
              tag.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color, fontSize: size, fontWeight: FontWeight.w600, height: 1.2),
            ),
          ),
          if (onDeleted case final onDeleted?) ...[
            SizedBox(width: size * 0.2),
            InkWell(
              onTap: onDeleted,
              customBorder: const CircleBorder(),
              child: Icon(Icons.close_rounded, size: size + 2, color: color),
            ),
          ],
        ],
      ),
    );
  }
}

/// Our tags on [userId] that show here, beside their name; nothing outside
/// a [UserTagScope] or without any.
class UserTagChips extends StatelessWidget {
  const UserTagChips({super.key, required this.userId, this.size = 11, this.leading = 6, this.markOnly = false});

  final String userId;
  final double size;

  /// Space before the chips, when there are any.
  final double leading;

  /// Only a tag mark, in the first tag's colour, the labels on hover: for a
  /// line with little room, such as the member list's.
  final bool markOnly;

  /// Our tags on [userId] that show here.
  static List<UserTag> shownFor(BuildContext context, String userId) {
    final scope = UserTagScope.maybeOf(context);
    return scope?.notifier?.shownIn(userId, scope.server) ?? const <UserTag>[];
  }

  @override
  Widget build(BuildContext context) {
    final tags = shownFor(context, userId);
    if (tags.isEmpty) return const SizedBox.shrink();
    final Widget shown;
    if (markOnly) {
      final c = context.colors;
      final color = switch (parseHexColor(tags.first.color)) {
        final picked? => legible(picked, c.chat),
        null => c.textMuted,
      };
      shown = Icon(Icons.sell_outlined, size: size + 3, color: color);
    } else {
      shown = Wrap(
        spacing: 4,
        runSpacing: 2,
        children: [for (final t in tags) UserTagChip(tag: t, size: size)],
      );
    }
    return Padding(
      padding: EdgeInsets.only(left: leading),
      child: Tooltip(
        message: markOnly ? 'Your tags: ${tags.map((t) => t.label).join(', ')}' : 'Your tags: only you see them',
        child: shown,
      ),
    );
  }
}

/// The card's tags: every one on them, and changing them.
class UserTagsSection extends StatelessWidget {
  const UserTagsSection({super.key, required this.userId, required this.name});

  final String userId;
  final String name;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final scope = UserTagScope.maybeOf(context);
    final store = scope?.notifier;
    if (store == null) return const SizedBox.shrink();
    if (store.locked) {
      return Text(
        'Your tags open once this device has their key: verify it, or open Miscord on another of your devices.',
        style: TextStyle(color: c.textMuted, fontSize: 13),
      );
    }
    final tags = store.all(userId);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final t in tags) UserTagChip(tag: t, size: 12),
        ActionChip(
          avatar: Icon(tags.isEmpty ? Icons.add_rounded : Icons.edit_outlined, size: 16, color: c.textMuted),
          label: Text(tags.isEmpty ? 'Add a tag' : 'Edit', style: TextStyle(color: c.text, fontSize: 12)),
          visualDensity: VisualDensity.compact,
          onPressed: () => showUserTagEditor(context, userId: userId, name: name),
        ),
      ],
    );
  }
}

/// The tag editor for [userId], under the tags of [context].
Future<void> showUserTagEditor(BuildContext context, {required String userId, required String name}) {
  final scope = context.getInheritedWidgetOfExactType<UserTagScope>();
  final store = scope?.notifier;
  if (store == null) return Future.value();
  return showDialog<void>(
    context: context,
    builder: (_) =>
        UserTagEditor(store: store, userId: userId, name: name, server: scope!.server, serverName: scope.serverName),
  );
}

/// Our tags on someone, to add to, take from, and save.
class UserTagEditor extends StatefulWidget {
  const UserTagEditor({
    super.key,
    required this.store,
    required this.userId,
    required this.name,
    this.server,
    this.serverName,
  });

  final UserTagStore store;
  final String userId;
  final String name;

  /// The server open now, which a new tag can be kept to.
  final String? server;
  final String? serverName;

  @override
  State<UserTagEditor> createState() => _UserTagEditorState();
}

class _UserTagEditorState extends State<UserTagEditor> {
  late final List<UserTag> _tags = [...widget.store.all(widget.userId)];
  final _label = TextEditingController();
  String? _color;
  bool _here = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _label.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  bool get _full => _tags.length >= tagsPerPersonMax;

  void _add() {
    final label = _label.text.trim();
    if (label.isEmpty || _full) return;
    final server = _here ? widget.server : null;
    setState(() {
      _tags.removeWhere((t) => t.label.toLowerCase() == label.toLowerCase() && t.server == server);
      _tags.add(UserTag(label: label, color: _color, server: server));
      _label.clear();
    });
  }

  Future<void> _save() async {
    _add();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.store.set(widget.userId, _tags);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Couldn\'t save your tags: ${errorText(e)}';
        });
      }
    }
  }

  String _where(UserTag t) => switch (t.server) {
    null => 'Everywhere',
    final s when s == widget.server => 'Only in ${widget.serverName ?? 'this server'}',
    _ => 'Only in another server',
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SetupDialog(
      title: 'Tags for ${widget.name}',
      subtitle: 'Only you see them, beside their name. They\'re kept encrypted in your account.',
      error: _error,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, t) in _tags.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Flexible(child: UserTagChip(tag: t, size: 13)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(_where(t), style: TextStyle(color: c.textMuted, fontSize: 12)),
                  ),
                  IconButton(
                    tooltip: 'Remove ${t.label}',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => setState(() => _tags.removeAt(i)),
                    icon: Icon(Icons.close_rounded, size: 18, color: c.textMuted),
                  ),
                ],
              ),
            ),
          if (_tags.isNotEmpty) const SizedBox(height: 6),
          TextField(
            controller: _label,
            enabled: !_full,
            maxLength: tagLabelMax,
            style: TextStyle(color: c.text),
            decoration: InputDecoration(
              hintText: _full ? 'That\'s as many as one person can have' : 'A new tag, such as "Knows Rust"',
              hintStyle: TextStyle(color: c.textFaint),
              counterText: '',
            ),
            onSubmitted: (_) => _add(),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (hex, name) in [(null, 'Plain'), ...tagSwatches])
                Tooltip(
                  message: name,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => _color = hex),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: ShapeDecoration(
                        color: parseHexColor(hex) ?? c.elevated,
                        shape: CircleBorder(
                          side: BorderSide(color: _color == hex ? c.text : c.border, width: _color == hex ? 2.5 : 1),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          if (widget.server != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _here,
              onChanged: (here) => setState(() => _here = here),
              title: Text(
                'Only in ${widget.serverName ?? 'this server'}',
                style: TextStyle(color: c.text, fontSize: 14),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _label.text.trim().isEmpty || _full ? null : _add,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add tag'),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(80, 36)),
          onPressed: _saving ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
