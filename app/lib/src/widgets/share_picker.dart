import 'package:material_ui/material_ui.dart';

import '../incoming.dart';
import '../rust/api/types.dart';
import '../session_store.dart' show AccountInfo;
import '../theme.dart';
import '../timeline/uploads.dart';
import 'account_switcher.dart' show AccountPicture;
import 'avatar.dart';
import 'home_list.dart' show DmAvatar;
import 'quick_switcher.dart';
import '../l10n.dart';

/// Where something shared from another app can go: conversations people
/// write in (DMs, text channels, rooms), not servers or voice channels.
List<SwitchTarget> shareTargets(ServerList list) => [
  for (final t in switchTargets(list))
    if (t.kind == SwitchKind.dm || t.kind == SwitchKind.channel || t.kind == SwitchKind.room) t,
];

/// The rows with nothing searched: the [recent] places first, then DMs,
/// rooms, and each server's channels, as the lists show them.
List<SwitchTarget> browseTargets(List<SwitchTarget> targets, List<String> recent) {
  final first = _recent(targets, recent);
  return [...first, ...targets.where((t) => !first.contains(t))];
}

/// How many recent places [browseTargets] puts first.
int recentShown(List<SwitchTarget> targets, List<String> recent) => _recent(targets, recent).length;

List<SwitchTarget> _recent(List<SwitchTarget> targets, List<String> recent) {
  final byId = {for (final t in targets) t.id: t};
  return [for (final id in recent) ?byId[id]].take(5).toList();
}

/// One account's conversations to share to.
class ShareAccount {
  const ShareAccount({required this.id, this.info, required this.targets, required this.recent});

  /// Which of [Accounts].
  final String id;

  /// For its chip, with more than one account to pick from.
  final AccountInfo? info;

  final List<SwitchTarget> targets;

  /// Room IDs visited lately, newest first.
  final List<String> recent;
}

/// "Share to": what's being shared, then a search over every conversation
/// with the recent ones first; with more than one account taking shares,
/// which one's, above. Pops with the account and room picked.
class SharePicker extends StatefulWidget {
  const SharePicker({super.key, required this.share, required this.accounts});

  final IncomingShare share;

  /// The open account first.
  final List<ShareAccount> accounts;

  @override
  State<SharePicker> createState() => _SharePickerState();
}

class _SharePickerState extends State<SharePicker> {
  final _search = TextEditingController();
  late ShareAccount _account = widget.accounts.first;
  late List<SwitchTarget> _rows = browseTargets(_account.targets, _account.recent);

  bool get _searching => _search.text.trim().isNotEmpty;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _changed(String query) => setState(() {
    _rows = query.trim().isEmpty
        ? browseTargets(_account.targets, _account.recent)
        : rankTargets(query, _account.targets, _account.recent);
  });

  void _pickAccount(ShareAccount account) {
    _account = account;
    _recentCount = recentShown(account.targets, account.recent);
    _changed(_search.text);
  }

  void _pick(SwitchTarget target) => Navigator.pop(context, (account: _account.id, roomId: target.id));

  /// How many of the rows are the recent ones, browsing.
  late int _recentCount = recentShown(_account.targets, _account.recent);

  /// The heading above row [i], where a new group starts.
  String? _heading(int i) {
    if (_searching) return null;
    if (i < _recentCount) return i == 0 ? context.l.recent : null;
    String group(SwitchTarget t) => switch (t.kind) {
      SwitchKind.dm => context.l.directMessages,
      SwitchKind.room => 'Rooms',
      _ => t.server ?? context.l.channels,
    };
    if (i == _recentCount || group(_rows[i - 1]) != group(_rows[i])) return group(_rows[i]);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.sidebar,
      appBar: AppBar(
        backgroundColor: c.sidebar,
        leading: IconButton(
          tooltip: context.l.cancel,
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(context.l.shareTo),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SharePreview(share: widget.share),
            if (widget.accounts.length > 1)
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (final account in widget.accounts)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          key: ValueKey('share-as-${account.id}'),
                          avatar: account.info == null ? null : AccountPicture(account: account.info!, size: 24),
                          label: Text(account.info?.name ?? account.info?.userId ?? account.id),
                          tooltip: account.info?.userId,
                          selected: account == _account,
                          onSelected: (_) => setState(() => _pickAccount(account)),
                        ),
                      ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextField(
                controller: _search,
                onChanged: _changed,
                textInputAction: TextInputAction.search,
                onSubmitted: (_) {
                  if (_rows.isNotEmpty) _pick(_rows.first);
                },
                decoration: InputDecoration(
                  hintText: context.l.searchPeopleChannelsAndRooms,
                  prefixIcon: Icon(Icons.search_rounded, color: c.textFaint, size: 20),
                ),
              ),
            ),
            Expanded(
              child: _rows.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _searching ? context.l.nowhereCalledThat : context.l.noConversationsYet,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: c.textMuted),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                      itemCount: _rows.length,
                      itemBuilder: (context, i) {
                        final heading = _heading(i);
                        final row = _TargetRow(target: _rows[i], onTap: () => _pick(_rows[i]));
                        if (heading == null) return row;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(8, 16, 8, 6),
                              child: Text(
                                heading.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                            ),
                            row,
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The files and text being shared, as they'll be sent.
class _SharePreview extends StatelessWidget {
  const _SharePreview({required this.share});

  final IncomingShare share;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = share.text?.trim();
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      padding: const EdgeInsets.all(10),
      decoration: ShapeDecoration(color: c.rail, shape: context.shapes.surface(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (share.files.isNotEmpty)
            SizedBox(
              height: 64,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: share.files.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) => _FileThumb(file: share.files[i]),
              ),
            ),
          if (share.files.isNotEmpty && text != null && text.isNotEmpty) const SizedBox(height: 8),
          if (text != null && text.isNotEmpty)
            Text(
              text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: c.text, fontSize: 14),
            ),
          if (share.files.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('${share.files.length} files', style: TextStyle(color: c.textMuted, fontSize: 12)),
            ),
        ],
      ),
    );
  }
}

class _FileThumb extends StatelessWidget {
  const _FileThumb({required this.file});

  final PendingUpload file;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final preview = file.preview;
    if (preview != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image(
          image: ResizeImage(preview, height: 128),
          height: 64,
          width: 64,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Icon(fileIcon(file.name), color: c.accent, size: 32),
        ),
      );
    }
    return Container(
      constraints: const BoxConstraints(maxWidth: 200),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: ShapeDecoration(color: c.sidebar, shape: context.shapes.control(6)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(fileIcon(file.name), color: c.accent, size: 28),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  file.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.text),
                ),
                if (file.size case final size?)
                  Text(formatBytes(size), style: TextStyle(color: c.textMuted, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TargetRow extends StatelessWidget {
  const _TargetRow({required this.target, required this.onTap});

  final SwitchTarget target;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final t = target;
    final icon = switch (t.kind) {
      SwitchKind.channel => Icon(Icons.tag_rounded, size: 24, color: c.textMuted),
      SwitchKind.dm when t.dm != null => DmAvatar(room: t.dm!, size: 36),
      _ => Avatar(userId: t.id, name: t.name, mxc: t.avatarUrl, size: 36),
    };
    return InkWell(
      onTap: onTap,
      customBorder: context.shapes.control(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            SizedBox.square(dimension: 36, child: Center(child: icon)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    t.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w500),
                  ),
                  if (t.server case final server?)
                    Text(
                      server,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.textMuted, fontSize: 12),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
