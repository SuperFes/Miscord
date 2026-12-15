/// Deleting the account for good, said plainly first: what goes, and what
/// stays on others' screens. A password account confirms with it here; an
/// account on an authentication service finishes on its page, and Miscord
/// signs out when the service ends the session.
library;

import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../rust/api/types.dart';
import '../screens/sessions_screen.dart' show PasswordDialog;
import '../theme.dart';

/// How it went: deleted, or sent to the account's page to finish.
enum DeleteAccountOutcome { deleted, onAccountPage }

class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog({
    super.key,
    required this.userId,
    required this.delete,
    required this.open,
    this.onServicePage = false,
  });

  final String userId;

  /// Tries it: with the password once asked for, and whether to keep
  /// messages from those who hadn't seen them.
  final Future<SignOut> Function(String? password, bool erase) delete;

  /// Opens the account's page.
  final Future<void> Function(Uri url) open;

  /// The account's deleted on its authentication service's page, which
  /// asks its own questions.
  final bool onServicePage;

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final _confirm = TextEditingController();
  bool _erase = false;
  bool _busy = false;
  String? _error;

  /// What's typed to confirm: the name before the server's.
  String get _name {
    final id = widget.userId;
    final colon = id.indexOf(':');
    return id.startsWith('@') && colon > 1 ? id.substring(1, colon) : id;
  }

  bool get _confirmed => _confirm.text.trim().toLowerCase() == _name.toLowerCase();

  @override
  void dispose() {
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (!_confirmed || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      var result = await widget.delete(null, _erase);
      if (result is SignOut_NeedsPassword && mounted) {
        result =
            await showDialog<SignOut>(
              context: context,
              builder: (_) => PasswordDialog(
                attempt: (password) => widget.delete(password, _erase),
                prompt: 'Enter your password to delete your account. This is the last step.',
                action: 'Delete account',
                danger: true,
              ),
            ) ??
            result;
      }
      if (!mounted) return;
      switch (result) {
        case SignOut_Done():
          Navigator.pop(context, DeleteAccountOutcome.deleted);
        case SignOut_AccountPage(field0: final url):
          await widget.open(Uri.parse(url));
          if (mounted) Navigator.pop(context, DeleteAccountOutcome.onAccountPage);
        case SignOut_NeedsPassword() || SignOut_WrongPassword():
          setState(() => _busy = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Couldn\'t delete it: ${errorText(e)}';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(color: c.textFaint, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
      ),
    );
    Widget point(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 7, right: 8),
            child: Icon(Icons.circle, size: 5, color: c.textMuted),
          ),
          Expanded(
            child: Text(text, style: TextStyle(color: c.text, fontSize: 14, height: 1.35)),
          ),
        ],
      ),
    );
    return AlertDialog(
      title: const Text('Delete your account?'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${widget.userId} goes for good. This can\'t be undone, by you or by your homeserver.',
                style: TextStyle(color: c.text, fontSize: 14, height: 1.35),
              ),
              heading('What goes'),
              point('You\'re signed out on every device, and Miscord forgets the account here.'),
              point('You leave every server, channel, group and DM.'),
              point('Nobody can take ${widget.userId} again, you included.'),
              heading('What stays'),
              point(
                'Messages, pictures and files you sent stay with everyone who has them, under your name. '
                'Deleting them one by one first is the only way to take them back.',
              ),
              point(
                'Servers carry on without you. Where you\'re the only admin, make someone else one first, '
                'or nobody can manage it afterwards.',
              ),
              const SizedBox(height: 6),
              Text(
                'Want a copy first? Settings → Your data downloads it.',
                style: TextStyle(color: c.textMuted, fontSize: 13),
              ),
              if (!widget.onServicePage) ...[
                const SizedBox(height: 8),
                CheckboxListTile(
                  key: const ValueKey('erase'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _erase,
                  onChanged: _busy ? null : (v) => setState(() => _erase = v ?? false),
                  title: Text(
                    'Also hide my messages from anyone who hasn\'t seen them',
                    style: TextStyle(color: c.text, fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    'People who join later won\'t see them. Those who already have them keep them.',
                    style: TextStyle(color: c.textMuted, fontSize: 13),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                'Type $_name to confirm',
                style: TextStyle(color: c.text, fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _confirm,
                enabled: !_busy,
                autocorrect: false,
                decoration: InputDecoration(hintText: _name, errorText: _error),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _go(),
              ),
              if (widget.onServicePage) ...[
                const SizedBox(height: 10),
                Text(
                  'Your homeserver deletes accounts on its own page, which opens next. '
                  'Miscord signs out here once it\'s done.',
                  style: TextStyle(color: c.textMuted, fontSize: 13),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: c.mentionFill, minimumSize: const Size(0, 40)),
          onPressed: _confirmed && !_busy ? _go : null,
          child: Text(widget.onServicePage ? 'Continue on your account page' : 'Delete account'),
        ),
      ],
    );
  }
}
