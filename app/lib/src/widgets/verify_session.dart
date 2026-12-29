import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../rust/api/verification.dart';
import '../screens/account_data.dart' show placeFile;
import '../theme.dart';
import 'emoji_verification.dart';
import '../errors.dart';
import '../l10n.dart';
import '../streamer_mode.dart';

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
          Text(
            context.l.thisSessionsEncryptionKeysChangedSo,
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
            child: Text(context.l.signInAgain),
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
            noBackup ? context.l.yourAccountHasNoSecureBackup : context.l.verifyThisSessionToReadYour,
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
              child: Text(context.l.setUpBackup),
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
            child: Text(context.l.verify),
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
          .showSnackBar(SnackBar(content: Text(context.l.sessionVerifiedOlderMessagesWillDecrypt)));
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
      title: Text(context.l.verifyThisSession),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.l.enterTheRecoveryKeyElementCalls, style: TextStyle(color: c.textMuted)),
            const SizedBox(height: 16),
            TextField(
              controller: _key,
              autofocus: true,
              obscureText: _hidden,
              enableSuggestions: false,
              autocorrect: false,
              onSubmitted: (_) => _busy ? null : _submit(),
              decoration: InputDecoration(
                labelText: context.l.recoveryKeyOrPassphrase,
                suffixIcon: IconButton(
                  tooltip: _hidden ? context.l.showTheKey : context.l.hideTheKey,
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
                child: Text(context.l.lostYourRecoveryKeyAndEvery),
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
          child: Text(context.l.useAnotherDevice),
        ),
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(context.l.cancel)),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(context.l.verify),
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
          _error = back == _ResetStep.password ? context.l.thatPasswordDidntWork(errorText(e)) : errorText(e);
        });
      }
    }
  }

  bool _approving = false;

  Future<void> _approve() async {
    final url = _url;
    // Pressed once: a second press would wait a second time.
    if (url == null || _approving) return;
    _approving = true;
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      // Waits, asking now and then, until it's approved.
      await _finish();
    } finally {
      _approving = false;
    }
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
        text(context.l.onlyDoThisIfYouHave),
        const SizedBox(height: 10),
        text(context.l.encryptedMessagesFromBeforeCantBe),
      ],
      _ResetStep.password => [
        text(context.l.enterYourAccountsPasswordToConfirm),
        const SizedBox(height: 16),
        TextField(
          controller: _password,
          autofocus: true,
          obscureText: true,
          enableSuggestions: false,
          autocorrect: false,
          onSubmitted: (p) => p.isEmpty ? null : _finish(password: p),
          decoration: InputDecoration(labelText: context.l.password),
        ),
      ],
      _ResetStep.browser => [text(context.l.yourHomeserverWantsYouToApprove)],
      _ResetStep.unsupported => [text(context.l.yourHomeserverConfirmsItsYouIn)],
      _ResetStep.finishing => [
        text(_url != null ? context.l.waitingForYouToApproveIt : context.l.makingYourNewIdentity),
        const SizedBox(height: 16),
        const Center(child: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2))),
      ],
    };
    return AlertDialog(
      backgroundColor: c.sidebar,
      title: Text(context.l.resetYourIdentity),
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
        TextButton(onPressed: _step == _ResetStep.starting ? null : _cancel, child: Text(context.l.cancel)),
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
                : Text(context.l.reset),
          ),
          _ResetStep.password => ListenableBuilder(
            listenable: _password,
            builder: (context, _) => FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(110, 40)),
              onPressed: _password.text.isEmpty ? null : () => _finish(password: _password.text),
              child: Text(context.l.confirm),
            ),
          ),
          _ResetStep.browser => FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(110, 40)),
            onPressed: _approve,
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            label: Text(context.l.openAccountPage),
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
  const RecoveryDialog({
    super.key,
    required this.client,
    this.replacing = false,
    this.afterReset = false,
    this.firstTime = false,
  });

  final MiscordClient client;

  /// The identity was just reset: this sets up its new backup.
  final bool afterReset;

  /// The account has backup already: a new key replaces the old.
  final bool replacing;

  /// Offered by itself, just signed up or in to an account without one.
  final bool firstTime;

  @override
  State<RecoveryDialog> createState() => _RecoveryDialogState();
}

class _RecoveryDialogState extends State<RecoveryDialog> {
  final _passphrase = TextEditingController();
  bool _busy = false;
  String? _key;
  String? _error;
  bool _copied = false;
  bool _savedFile = false;
  bool _kept = false;

  /// Saves the key as a text file where the person picks, and nowhere else:
  /// the file on the way there is gone as soon as it's placed.
  Future<void> _saveFile(String key) async {
    final title = context.l.saveYourRecoveryKey;
    final temp = File('${(await getTemporaryDirectory()).path}/miscord-recovery-key.txt');
    try {
      await temp.writeAsString('$title\n${widget.client.userId() ?? ''}\n\n$key\n');
      if (!mounted) return;
      final placed = await placeFile(context, temp.path, 'Miscord recovery key.txt');
      if (placed != null && mounted) setState(() => _savedFile = true);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }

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
      // Small screens, and phones on their side, scroll to the key.
      scrollable: true,
      title: Text(
        key != null
            ? context.l.saveYourRecoveryKey
            : widget.replacing
            ? context.l.makeANewRecoveryKey
            : widget.afterReset
            ? context.l.yourIdentityIsNewSetUp
            : widget.firstTime
            ? context.l.keepYourMessagesSafe
            : context.l.setUpSecureBackup,
      ),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: key != null
              ? [
                  Text(
                    _passphrase.text.trim().isEmpty ? context.l.keepRecoveryKey : context.l.keepRecoveryKeyOrPassphrase,
                    style: TextStyle(color: c.textMuted, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: ShapeDecoration(color: c.chat, shape: context.shapes.surface(8)),
                    child: StreamerHidden(
                      what: StreamerHides.personal,
                      child: SelectableText(
                        key,
                        style: TextStyle(color: c.text, fontFamily: 'monospace', fontSize: 15, height: 1.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 4,
                    children: [
                      TextButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: key));
                          if (mounted) setState(() => _copied = true);
                        },
                        icon: Icon(_copied ? Icons.check_rounded : Icons.copy_rounded, size: 18),
                        label: Text(_copied ? context.l.copied : context.l.copy),
                      ),
                      TextButton.icon(
                        onPressed: () => _saveFile(key),
                        icon: Icon(_savedFile ? Icons.check_rounded : Icons.save_alt_rounded, size: 18),
                        label: Text(context.l.saveToAFile),
                      ),
                    ],
                  ),
                  CheckboxListTile(
                    key: const ValueKey('recovery-kept'),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: Text(context.l.iveKeptItSomewhereSafe, style: TextStyle(color: c.text)),
                    value: _kept,
                    onChanged: (v) => setState(() => _kept = v ?? false),
                  ),
                  if (_error != null) Text(_error!, style: TextStyle(color: c.mention)),
                ]
              : [
                  Text(
                    widget.replacing
                        ? context.l.yourCurrentRecoveryKeyAndPassphrase
                        : widget.firstTime
                        ? context.l.yourAccountsReadyNowARecoveryKey
                        : context.l.yourMessageKeysAreStoredOn,
                    style: TextStyle(color: c.textMuted, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _passphrase,
                    obscureText: true,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: context.l.passphraseOptional,
                      helperText: context.l.somethingYoullRememberToUseInstead,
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
          ? [FilledButton(onPressed: _kept ? () => Navigator.pop(context) : null, child: Text(context.l.iveSavedIt))]
          : [
              TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: Text(widget.firstTime ? context.l.notNow : context.l.cancel),
              ),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(110, 40)),
                onPressed: _busy ? null : _start,
                child: _busy
                    ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(widget.replacing ? context.l.makeNewKey : context.l.setUp),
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
                  context.l.newSignInToYourAccount(name),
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
                    child: Text(context.l.yesVerifyIt),
                  ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: ink,
                    side: const BorderSide(color: ink),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: onReview,
                  child: Text(context.l.reviewSessions),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: context.l.itWasMe,
            onPressed: () => client.dismissNewSession(deviceId: session.deviceId),
            icon: const Icon(Icons.close_rounded, color: ink, size: 20),
          ),
        ],
      ),
    );
  }
}
