import 'package:material_ui/material_ui.dart';

import '../background_accounts.dart' show Waiting;
import '../incoming.dart' show IncomingShare;
import '../rust/api/client.dart' show MiscordClient;
import '../rust/api/types.dart' show ServerList;
import '../session_store.dart';
import '../share_accounts.dart';
import '../theme.dart';
import 'avatar.dart' show userColor;
import 'server_rail.dart' show RailIcon, initials;
import '../l10n.dart';
import '../streamer_mode.dart';

/// The accounts signed in on this device, and switching between them.
@immutable
class AccountChoices {
  const AccountChoices({
    required this.current,
    required this.accounts,
    required this.onSwitch,
    required this.onAdd,
    this.waiting = const {},
    this.listOf,
    this.clientOf,
    this.onOpenRoom,
    this.onShare,
    this.onReorder,
  });

  /// Each account's client while it's running, open or in the background:
  /// for linking them.
  final MiscordClient? Function(String account)? clientOf;

  /// Switches to [account] and opens its room [roomId].
  final void Function(String account, String roomId)? onOpenRoom;

  /// Keeps a new order for [accounts], dragged in the switcher; no dragging
  /// without it.
  final ValueChanged<List<String>>? onReorder;

  /// Another account's servers, rooms and DMs, for sharing to it.
  final ServerList? Function(String account)? listOf;

  /// Opens another account on the room [share] is for, with it ready to send.
  final void Function(String account, IncomingShare share)? onShare;

  /// Which of [accounts] is open.
  final String current;
  final List<AccountInfo> accounts;
  final ValueChanged<String> onSwitch;

  /// Signs in to another.
  final VoidCallback onAdd;

  /// What's waiting in the others, by ID.
  final Map<String, Waiting> waiting;

  /// The others' mentions, DM messages and invites, all told.
  int get othersMentions => waiting.entries.where((e) => e.key != current).fold(0, (n, e) => n + e.value.mentions);

  /// Whether anything's unread in any of the others.
  bool get othersUnread => waiting.entries.any((e) => e.key != current && e.value.unread);
}

/// Below this width the switcher comes up from the bottom; above it, a
/// dialog.
const _sheetBelowWidth = 600.0;

/// Shows [choices] to pick from: from the profile box, by swiping it up,
/// long-pressing its avatar or from its menu.
Future<void> showAccountSwitcher(BuildContext context, AccountChoices choices) {
  final c = context.colors;
  Widget list(BuildContext route) => AccountList(
    choices: choices,
    // The switcher goes first, so the switch isn't under it.
    onDone: () => Navigator.pop(route),
  );
  if (MediaQuery.sizeOf(context).width < _sheetBelowWidth) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: c.sidebar,
      builder: (route) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  context.l.switchAccounts,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 16),
                ),
              ),
              list(route),
            ],
          ),
        ),
      ),
    );
  }
  return showDialog<void>(
    context: context,
    builder: (route) => AlertDialog(
      title: Text(context.l.switchAccounts),
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      content: SizedBox(width: 380, child: SingleChildScrollView(child: list(route))),
    ),
  );
}

/// One row per account, the open one ticked, then Add account. Also at the
/// top of Settings.
class AccountList extends StatelessWidget {
  const AccountList({super.key, required this.choices, this.onDone});

  final AccountChoices choices;

  /// Called before switching or adding, to close whatever this is in.
  final VoidCallback? onDone;

  void _then(VoidCallback action) {
    onDone?.call();
    action();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget row(AccountInfo account) => _Row(
      key: ValueKey('account-${account.id}'),
      leading: AccountPicture(account: account, size: 36),
      title: account.name ?? account.userId,
      subtitle: account.userId,
      trailing: account.id == choices.current
          ? Icon(Icons.check_rounded, color: c.accent)
          : WaitingBadge(waiting: choices.waiting[account.id] ?? Waiting.none),
      onTap: account.id == choices.current ? onDone : () => _then(() => choices.onSwitch(account.id)),
    );
    final add = _Row(
      key: const ValueKey('add-account'),
      leading: Container(
        width: 36,
        height: 36,
        decoration: ShapeDecoration(color: c.panel, shape: const CircleBorder()),
        child: Icon(Icons.add_rounded, color: c.online),
      ),
      title: context.l.addAccount,
      onTap: () => _then(choices.onAdd),
    );
    final onReorder = choices.onReorder;
    if (onReorder == null || choices.accounts.length < 2) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [...choices.accounts.map(row), add],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Reorderable(accounts: choices.accounts, row: row, onReorder: onReorder),
        add,
      ],
    );
  }
}

/// The accounts, put in order by dragging: by the handle, or pressing a
/// row a moment on a phone. The new order shows at once.
class _Reorderable extends StatefulWidget {
  const _Reorderable({required this.accounts, required this.row, required this.onReorder});

  final List<AccountInfo> accounts;
  final Widget Function(AccountInfo) row;
  final ValueChanged<List<String>> onReorder;

  @override
  State<_Reorderable> createState() => _ReorderableState();
}

class _ReorderableState extends State<_Reorderable> {
  late List<AccountInfo> _accounts = widget.accounts;

  @override
  void didUpdateWidget(_Reorderable old) {
    super.didUpdateWidget(old);
    if (old.accounts != widget.accounts) _accounts = widget.accounts;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ReorderableListView(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      proxyDecorator: (child, _, _) => Material(color: c.elevated, elevation: 4, child: child),
      onReorderItem: (from, to) {
        final next = [..._accounts];
        next.insert(to, next.removeAt(from));
        setState(() => _accounts = next);
        widget.onReorder([for (final a in next) a.id]);
      },
      children: [
        for (final (i, account) in _accounts.indexed)
          ReorderableDelayedDragStartListener(
            key: ValueKey('order-${account.id}'),
            index: i,
            child: Row(
              children: [
                Expanded(child: widget.row(account)),
                ReorderableDragStartListener(
                  index: i,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: Tooltip(
                        message: context.l.dragToReorder,
                        child: Icon(Icons.drag_indicator_rounded, size: 20, color: c.textMuted),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({super.key, required this.leading, required this.title, this.subtitle, this.trailing, this.onTap});

  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(
          children: [
            leading,
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                  ),
                  if (subtitle case final subtitle? when subtitle != title)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.textMuted, fontSize: 12),
                    ),
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

/// At the top of the server rail, with several accounts signed in: the open
/// one's picture, one tap from the others, with what's waiting in them on
/// it (their mentions counted, or the pill for anything unread).
class AccountRailButton extends StatelessWidget {
  const AccountRailButton({super.key, required this.choices});

  final AccountChoices choices;

  @override
  Widget build(BuildContext context) {
    final account = choices.accounts.where((a) => a.id == choices.current).firstOrNull;
    final picture = account?.picture;
    final userId = account?.userId ?? '';
    return RailIcon(
      key: const ValueKey('account-rail'),
      tooltip: context.l.switchAccounts,
      selected: false,
      mentions: choices.othersMentions,
      unread: choices.othersUnread,
      onTap: () => showAccountSwitcher(context, choices),
      child: picture != null
          ? Image.memory(picture, width: 48, height: 48, fit: BoxFit.cover, gaplessPlayback: true)
          : Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              color: userColor(userId),
              child: Text(
                initials(account?.name ?? userId).characters.take(2).toString(),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 18),
              ),
            ),
    );
  }
}

/// An account's avatar as last seen while it was open, or its initials.
class AccountPicture extends StatelessWidget {
  const AccountPicture({super.key, required this.account, this.size = 36});

  final AccountInfo account;
  final double size;

  @override
  Widget build(BuildContext context) {
    final picture = account.picture;
    return SizedBox.square(
      dimension: size,
      child: ShapeClip(
        shape: context.shapes.avatar(size),
        child: picture != null
            ? Image.memory(picture, fit: BoxFit.cover, gaplessPlayback: true)
            : Container(
                alignment: Alignment.center,
                color: userColor(account.userId),
                child: Text(
                  initials(account.name ?? account.userId).characters.take(2).toString(),
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.38),
                ),
              ),
      ),
    );
  }
}

/// What's waiting in another account: a red count of its mentions, or a
/// dot for anything unread; nothing when it's all read.
class WaitingBadge extends StatelessWidget {
  const WaitingBadge({super.key, required this.waiting});

  final Waiting waiting;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (waiting.mentions > 0) {
      return Container(
        key: const ValueKey('waiting-mentions'),
        constraints: const BoxConstraints(minWidth: 18),
        height: 18,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        alignment: Alignment.center,
        decoration: ShapeDecoration(color: c.mention, shape: const StadiumBorder()),
        child: Text(
          waiting.mentions > 99 ? '99+' : '${waiting.mentions}',
          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, height: 1),
        ),
      );
    }
    if (waiting.unread) {
      return Container(
        key: const ValueKey('waiting-unread'),
        width: 10,
        height: 10,
        decoration: ShapeDecoration(color: c.text, shape: const CircleBorder()),
      );
    }
    return const SizedBox.shrink();
  }
}

/// Which accounts take what's shared from other apps: each a switch, all
/// on unless turned off.
class ShareAccountsList extends StatelessWidget {
  const ShareAccountsList({super.key, required this.choices});

  final AccountChoices choices;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ValueListenableBuilder(
      valueListenable: ShareAccounts.off,
      builder: (context, off, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
            child: Text(
              context.l.shareFromOtherAppsTo,
              style: TextStyle(color: c.text, fontWeight: FontWeight.w600, fontSize: 15),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
            child: Text(
              context.l.theAccountsWhoseConversationsTheShare,
              style: TextStyle(color: c.textMuted, fontSize: 13),
            ),
          ),
          for (final account in choices.accounts)
            SwitchListTile(
              key: ValueKey('share-to-${account.id}'),
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              secondary: AccountPicture(account: account, size: 28),
              title: Text(account.name ?? streamerId(context, account.userId), style: TextStyle(color: c.text)),
              subtitle: account.name == null
                  ? null
                  : Text(streamerId(context, account.userId), style: TextStyle(color: c.textMuted)),
              value: !off.contains(account.id),
              onChanged: (on) => ShareAccounts.set(account.id, on),
            ),
        ],
      ),
    );
  }
}
