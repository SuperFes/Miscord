import 'package:material_ui/material_ui.dart';

import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'emoji_verification.dart';

/// Verifies this session by comparing emoji with another of ours.
Future<void> verifyWithAnotherDevice(BuildContext context, MiscordClient client) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => EmojiVerificationDialog(flow: client.verifyThisSession().then(RustVerificationFlow.new)),
);

/// Shown across the top while this session can't read encrypted history.
class VerifyBanner extends StatelessWidget {
  const VerifyBanner({super.key, required this.client, required this.security});

  final MiscordClient client;
  final Security security;

  @override
  Widget build(BuildContext context) {
    final noBackup = security.recovery == Recovery.disabled;
    return Container(
      width: double.infinity,
      color: context.colors.warning,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          Text(
            noBackup
                ? 'Your account has no secure backup, so older encrypted messages can\'t be recovered here.'
                : 'Verify this session to read your encrypted messages.',
            style: const TextStyle(color: Color(0xFF1A1300), fontWeight: FontWeight.w600),
          ),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF1A1300),
              side: const BorderSide(color: Color(0xFF1A1300)),
              visualDensity: VisualDensity.compact,
            ),
            // Without a backup, only another device can vouch for this one.
            onPressed: () => noBackup
                ? verifyWithAnotherDevice(context, client)
                : showDialog<void>(
                    context: context,
                    builder: (_) => VerifyDialog(client: client),
                  ),
            child: const Text('Verify'),
          ),
        ],
      ),
    );
  }
}

class VerifyDialog extends StatefulWidget {
  const VerifyDialog({super.key, required this.client});

  final MiscordClient client;

  @override
  State<VerifyDialog> createState() => _VerifyDialogState();
}

class _VerifyDialogState extends State<VerifyDialog> {
  final _key = TextEditingController();
  bool _busy = false;
  bool _hidden = true;
  String? _error;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_key.text.trim().isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.client.recover(key: _key.text);
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Session verified. Older messages will decrypt as they load.')));
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      backgroundColor: c.sidebar,
      title: const Text('Verify this session'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Enter the recovery key (Element calls it the Security Key) or the recovery passphrase '
              'you set up for this account.',
              style: TextStyle(color: c.textMuted),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _key,
              autofocus: true,
              obscureText: _hidden,
              enableSuggestions: false,
              autocorrect: false,
              onSubmitted: (_) => _busy ? null : _submit(),
              decoration: InputDecoration(
                labelText: 'Recovery key or passphrase',
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _hidden = !_hidden),
                  icon: Icon(_hidden ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                ),
              ),
            ),
            if (_error != null) ...[const SizedBox(height: 12), Text(_error!, style: TextStyle(color: c.mention))],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy
              ? null
              : () {
                  // This dialog's context goes with it.
                  final navigator = Navigator.of(context)..pop();
                  verifyWithAnotherDevice(navigator.context, widget.client);
                },
          child: const Text('Use another device'),
        ),
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Verify'),
        ),
      ],
    );
  }
}
