import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../rust/api/verification.dart';
import '../theme.dart';
import 'emoji_verification.dart';
import '../errors.dart';

/// Verifies this session by comparing emoji with another of ours.
Future<void> verifyWithAnotherDevice(BuildContext context, MiscordClient client) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) => EmojiVerificationDialog(
    flow: client.verifyThisSession().then(RustVerificationFlow.new),
    trusted: client.watchSecurity().map((s) => s.verified),
  ),
);

/// Shown across the top while this session can't read encrypted history.
/// This session's keys were made anew under the same session ID (as when
/// its store was lost), so no other session will trust it again, however
/// it's verified: signing in again, as a new session, is the way out.
class KeysChangedBanner extends StatelessWidget {
  const KeysChangedBanner({super.key, required this.onSignInAgain});

  final VoidCallback onSignInAgain;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      width: double.infinity,
      color: c.mentionFill,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          const Text(
            'This session\'s encryption keys changed, so your other sessions can\'t trust it again. '
            'Sign in again to start a new session.',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: c.mention,
              visualDensity: VisualDensity.compact,
              minimumSize: const Size(0, 36),
            ),
            onPressed: onSignInAgain,
            child: const Text('Sign in again'),
          ),
        ],
      ),
    );
  }
}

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
          if (noBackup)
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1A1300),
                foregroundColor: context.colors.warning,
                visualDensity: VisualDensity.compact,
                minimumSize: const Size(0, 36),
              ),
              onPressed: () => showDialog<void>(
                context: context,
                barrierDismissible: false,
                builder: (_) => RecoveryDialog(client: client),
              ),
              child: const Text('Set up backup'),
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
      if (mounted) setState(() => _error = errorText(e));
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
                  tooltip: _hidden ? 'Show the key' : 'Hide the key',
                  onPressed: () => setState(() => _hidden = !_hidden),
                  icon: Icon(_hidden ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                ),
              ),
            ),
            if (_error != null) ...[const SizedBox(height: 12), Text(_error!, style: TextStyle(color: c.mention))],
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: _busy
                    ? null
                    : () {
                        final navigator = Navigator.of(context)..pop();
                        showDialog<void>(
                          context: navigator.context,
                          barrierDismissible: false,
                          builder: (_) => ResetIdentityDialog(client: widget.client),
                        );
                      },
                child: const Text('Lost your recovery key and every other session?'),
              ),
            ),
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

/// Where a reset of identity has got to.
enum _ResetStep { warning, starting, password, browser, unsupported, finishing }

/// Starts again with a new identity, when every other session and the
/// recovery key are lost: warns what goes, asks the server's way of
/// knowing it's you (the password, or approval on the account's page), then
/// sets up a new recovery key.
class ResetIdentityDialog extends StatefulWidget {
  const ResetIdentityDialog({super.key, required this.client});

  final MiscordClient client;

  @override
  State<ResetIdentityDialog> createState() => _ResetIdentityDialogState();
}

class _ResetIdentityDialogState extends State<ResetIdentityDialog> {
  final _password = TextEditingController();
  var _step = _ResetStep.warning;
  String? _url;
  String? _error;

  /// The server has been asked: closing now has to say we gave up.
  bool _started = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _step = _ResetStep.starting;
      _error = null;
    });
    try {
      final auth = await widget.client.startIdentityReset();
      _started = true;
      if (!mounted) return;
      switch (auth) {
        case IdentityResetAuth_None():
          _done();
        case IdentityResetAuth_Password():
          setState(() => _step = _ResetStep.password);
        case IdentityResetAuth_Browser(:final url):
          setState(() {
            _url = url;
            _step = _ResetStep.browser;
          });
        case IdentityResetAuth_Unsupported():
          setState(() => _step = _ResetStep.unsupported);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _step = _ResetStep.warning;
          _error = errorText(e);
        });
      }
    }
  }

  Future<void> _finish({String? password}) async {
    final back = _step;
    setState(() {
      _step = _ResetStep.finishing;
      _error = null;
    });
    try {
      await widget.client.finishIdentityReset(password: password);
      if (mounted) _done();
    } catch (e) {
      if (mounted) {
        setState(() {
          _step = back;
          _error = back == _ResetStep.password ? 'That password didn\'t work. (${errorText(e)})' : errorText(e);
        });
      }
    }
  }

  Future<void> _approve() async {
    final url = _url;
    if (url == null) return;
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    // Waits, asking now and then, until it's approved.
    await _finish();
  }

  /// The new identity is in place: a new recovery key next.
  void _done() {
    final navigator = Navigator.of(context)..pop();
    showDialog<void>(
      context: navigator.context,
      barrierDismissible: false,
      builder: (_) => RecoveryDialog(client: widget.client, afterReset: true),
    );
  }

  void _cancel() {
    if (_started) widget.client.cancelIdentityReset();
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final busy = _step == _ResetStep.starting || _step == _ResetStep.finishing;
    Widget text(String s) => Text(s, style: TextStyle(color: c.textMuted, height: 1.4));
    final body = switch (_step) {
      _ResetStep.warning || _ResetStep.starting => [
        text(
          'Only do this if you have no other signed-in session and no recovery key or passphrase. '
          'You\'ll get a new identity and a new recovery key:',
        ),
        const SizedBox(height: 10),
        text(
          '• Encrypted messages from before can\'t be read again, here or on new sessions.\n'
          '• People who verified you will see your identity changed, and can verify you again.\n'
          '• Your other sessions, if any turn up, will need verifying again.',
        ),
      ],
      _ResetStep.password => [
        text('Enter your account\'s password to confirm it\'s you.'),
        const SizedBox(height: 16),
        TextField(
          controller: _password,
          autofocus: true,
          obscureText: true,
          enableSuggestions: false,
          autocorrect: false,
          onSubmitted: (p) => p.isEmpty ? null : _finish(password: p),
          decoration: const InputDecoration(labelText: 'Password'),
        ),
      ],
      _ResetStep.browser => [
        text(
          'Your homeserver wants you to approve this on your account\'s page. Open it, approve the reset, '
          'and come back: Miscord carries on by itself.',
        ),
      ],
      _ResetStep.unsupported => [
        text(
          'Your homeserver confirms it\'s you in a way Miscord can\'t offer here. Your old backup is gone '
          'already; reset your identity from another Matrix app, then verify this session with its new '
          'recovery key.',
        ),
      ],
      _ResetStep.finishing => [
        text(_url != null ? 'Waiting for you to approve it on your account\'s page…' : 'Making your new identity…'),
        const SizedBox(height: 16),
        const Center(child: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))),
      ],
    };
    return AlertDialog(
      backgroundColor: c.sidebar,
      title: const Text('Reset your identity'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ...body,
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              Text(error, style: TextStyle(color: c.mention)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _step == _ResetStep.starting ? null : _cancel, child: const Text('Cancel')),
        switch (_step) {
          _ResetStep.warning || _ResetStep.starting => FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: c.mentionFill,
              foregroundColor: Colors.white,
              minimumSize: const Size(110, 40),
            ),
            onPressed: busy ? null : _start,
            child: busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Reset'),
          ),
          _ResetStep.password => ListenableBuilder(
            listenable: _password,
            builder: (context, _) => FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(110, 40)),
              onPressed: _password.text.isEmpty ? null : () => _finish(password: _password.text),
              child: const Text('Confirm'),
            ),
          ),
          _ResetStep.browser => FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(110, 40)),
            onPressed: _approve,
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            label: const Text('Open account page'),
          ),
          _ResetStep.unsupported || _ResetStep.finishing => const SizedBox.shrink(),
        },
      ],
    );
  }
}

/// Sets up secure backup, or makes a new recovery key, and shows the key
/// once to write down.
class RecoveryDialog extends StatefulWidget {
  const RecoveryDialog({super.key, required this.client, this.replacing = false, this.afterReset = false});

  final MiscordClient client;

  /// The identity was just reset: this sets up its new backup.
  final bool afterReset;

  /// The account has backup already: a new key replaces the old.
  final bool replacing;

  @override
  State<RecoveryDialog> createState() => _RecoveryDialogState();
}

class _RecoveryDialogState extends State<RecoveryDialog> {
  final _passphrase = TextEditingController();
  bool _busy = false;
  String? _key;
  String? _error;
  bool _copied = false;

  @override
  void dispose() {
    _passphrase.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final passphrase = _passphrase.text.trim().isEmpty ? null : _passphrase.text;
    try {
      final key = widget.replacing
          ? await widget.client.resetRecoveryKey(passphrase: passphrase)
          : await widget.client.enableRecovery(passphrase: passphrase);
      if (mounted) setState(() => _key = key);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final key = _key;
    return AlertDialog(
      backgroundColor: c.sidebar,
      title: Text(
        key != null
            ? 'Save your recovery key'
            : widget.replacing
            ? 'Make a new recovery key'
            : widget.afterReset
            ? 'Your identity is new: set up backup'
            : 'Set up secure backup',
      ),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: key != null
              ? [
                  Text(
                    'Keep it somewhere safe, like a password manager. With it'
                    '${_passphrase.text.trim().isEmpty ? '' : ', or your passphrase,'} you can read your encrypted '
                    'messages on a new device. Miscord can\'t show it again.',
                    style: TextStyle(color: c.textMuted, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: ShapeDecoration(color: c.chat, shape: context.shapes.surface(8)),
                    child: SelectableText(
                      key,
                      style: TextStyle(color: c.text, fontFamily: 'monospace', fontSize: 15, height: 1.5),
                    ),
                  ),
                ]
              : [
                  Text(
                    widget.replacing
                        ? 'Your current recovery key and passphrase will stop working. Sessions already signed in '
                              'keep their messages.'
                        : 'Your message keys are stored on your homeserver, encrypted, so you can read your history '
                              'when you sign in somewhere new. You\'ll get a recovery key to unlock them.',
                    style: TextStyle(color: c.textMuted, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _passphrase,
                    obscureText: true,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'Passphrase (optional)',
                      helperText: 'Something you\'ll remember, to use instead of the key',
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: TextStyle(color: c.mention)),
                  ],
                ],
        ),
      ),
      actions: key != null
          ? [
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: key));
                  if (mounted) setState(() => _copied = true);
                },
                icon: Icon(_copied ? Icons.check_rounded : Icons.copy_rounded, size: 18),
                label: Text(_copied ? 'Copied' : 'Copy'),
              ),
              FilledButton(onPressed: () => Navigator.pop(context), child: const Text('I\'ve saved it')),
            ]
          : [
              TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(110, 40)),
                onPressed: _busy ? null : _start,
                child: _busy
                    ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(widget.replacing ? 'Make new key' : 'Set up'),
              ),
            ],
    );
  }
}

/// Someone signed in to the account: was it us? Verify it if so, or go
/// sign it out.
class NewSessionBanner extends StatelessWidget {
  const NewSessionBanner({
    super.key,
    required this.client,
    required this.session,
    required this.canVerify,
    required this.onReview,
  });

  final MiscordClient client;
  final NewSession session;

  /// This session is verified, so it can vouch for the new one.
  final bool canVerify;

  /// Opens the sessions list, to sign it out.
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final name = session.name ?? session.deviceId;
    const ink = Color(0xFF1A1300);
    return Container(
      width: double.infinity,
      color: c.warning,
      padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
      child: Row(
        children: [
          const Icon(Icons.security_rounded, color: ink, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: [
                Text(
                  'New sign-in to your account: $name. Was this you?',
                  style: const TextStyle(color: ink, fontWeight: FontWeight.w600),
                ),
                if (canVerify)
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: ink,
                      foregroundColor: c.warning,
                      visualDensity: VisualDensity.compact,
                      minimumSize: const Size(0, 36),
                    ),
                    onPressed: () {
                      client.dismissNewSession(deviceId: session.deviceId);
                      showDialog<void>(
                        context: context,
                        barrierDismissible: false,
                        builder: (_) => EmojiVerificationDialog(
                          flow: client.verifySession(deviceId: session.deviceId).then(RustVerificationFlow.new),
                          other: name,
                        ),
                      );
                    },
                    child: const Text('Yes, verify it'),
                  ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ink,
                    side: const BorderSide(color: ink),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: onReview,
                  child: const Text('Review sessions'),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'It was me',
            onPressed: () => client.dismissNewSession(deviceId: session.deviceId),
            icon: const Icon(Icons.close_rounded, color: ink, size: 20),
          ),
        ],
      ),
    );
  }
}
