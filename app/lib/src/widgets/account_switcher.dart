import 'package:material_ui/material_ui.dart';

import '../session_store.dart';
import '../theme.dart';
import 'avatar.dart' show userColor;
import 'server_rail.dart' show initials;

/// The accounts signed in on this device, and switching between them.
@immutable
class AccountChoices {
  const AccountChoices({required this.current, required this.accounts, required this.onSwitch, required this.onAdd});

  /// Which of [accounts] is open.
  final String current;
  final List<AccountInfo> accounts;
  final ValueChanged<String> onSwitch;

  /// Signs in to another.
  final VoidCallback onAdd;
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
                  'Switch accounts',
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
      title: const Text('Switch accounts'),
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final account in choices.accounts)
          _Row(
            key: ValueKey('account-${account.id}'),
            leading: AccountPicture(account: account, size: 36),
            title: account.name ?? account.userId,
            subtitle: account.userId,
            trailing: account.id == choices.current ? Icon(Icons.check_rounded, color: c.accent) : null,
            onTap: account.id == choices.current ? onDone : () => _then(() => choices.onSwitch(account.id)),
          ),
        _Row(
          key: const ValueKey('add-account'),
          leading: Container(
            width: 36,
            height: 36,
            decoration: ShapeDecoration(color: c.panel, shape: const CircleBorder()),
            child: Icon(Icons.add_rounded, color: c.online),
          ),
          title: 'Add account',
          onTap: () => _then(choices.onAdd),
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
