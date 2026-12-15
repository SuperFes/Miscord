import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../rust/api/auth.dart';
import '../screens/qr_login_dialog.dart' show QrPainter;
import '../theme.dart';
import '../errors.dart';
import '../l10n.dart';

/// Signs in a new device from this one: it scans the code shown here, the
/// account's server approves it, and this device hands over its keys, so
/// it starts verified. Pops true once it's linked.
class LinkDeviceDialog extends StatefulWidget {
  const LinkDeviceDialog({super.key, required this.start, this.openPage});

  /// Prepares linking.
  final PendingLink Function() start;

  /// Opens the approval page; the browser when not given.
  final Future<void> Function(String url)? openPage;

  @override
  State<LinkDeviceDialog> createState() => _LinkDeviceDialogState();
}

class _LinkDeviceDialogState extends State<LinkDeviceDialog> {
  PendingLink? _link;
  StreamSubscription<LinkStep>? _steps;
  LinkStep? _step;
  String? _error;
  final _code = TextEditingController();
  bool _sending = false;

  /// Linked: nothing left to stop.
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    try {
      final link = widget.start();
      _link = link;
      _steps = link.run().listen(
        (step) {
          if (step is LinkStep_Approve) unawaited(_open(step.url));
          if (step is LinkStep_Done) {
            _finished = true;
            if (mounted) Navigator.pop(context, true);
            return;
          }
          if (mounted) setState(() => _step = step);
        },
        onError: (Object e) {
          if (mounted) setState(() => _error = errorText(e));
        },
      );
    } catch (e) {
      _error = errorText(e);
    }
  }

  Future<void> _open(String url) async {
    final open = widget.openPage;
    if (open != null) return open(url);
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  @override
  void dispose() {
    // Closed another way (Back on Android): linking stops too, or opening it
    // again would run a second beside it.
    if (!_finished) _link?.cancel();
    _steps?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _close() {
    _link?.cancel();
    Navigator.pop(context, false);
  }

  Future<void> _sendCode() async {
    final code = int.tryParse(_code.text.trim());
    if (code == null || code < 0 || code > 99 || _sending) return;
    setState(() => _sending = true);
    try {
      await _link?.sendCheckCode(code: code);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Text note(String text) => Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(color: c.textMuted, height: 1.4),
    );
    final Widget body = switch ((_error, _step)) {
      (final error?, _) => Text(context.l.couldntLinkIt(errorText(error)), style: TextStyle(color: c.mention)),
      (_, null) => const Center(
        child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
      ),
      (_, LinkStep_Show(:final modules, :final width)) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(12),
            child: SizedBox.square(
              dimension: 240,
              child: CustomPaint(
                painter: QrPainter(modules: modules, width: width),
              ),
            ),
          ),
          const SizedBox(height: 16),
          note(context.l.onTheNewDeviceChooseTo),
        ],
      ),
      (_, LinkStep_EnterCheckCode()) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          note(context.l.typeTheTwoDigitsTheNew),
          const SizedBox(height: 16),
          TextField(
            controller: _code,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 2,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 28, letterSpacing: 8),
            decoration: const InputDecoration(counterText: ''),
            onSubmitted: (_) => _sendCode(),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: _sending ? null : _sendCode, child: Text(context.l.continueLabel)),
        ],
      ),
      (_, LinkStep_Approve(:final url)) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          note(context.l.approveTheNewDeviceOnThe),
          TextButton(onPressed: () => _open(url), child: Text(context.l.openItAgain)),
        ],
      ),
      (_, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          note(context.l.handingOverYourKeysAndVerification),
        ],
      ),
    };
    return AlertDialog(
      backgroundColor: c.sidebar,
      title: Text(context.l.linkANewDevice, style: TextStyle(color: c.text)),
      content: SizedBox(width: 320, child: body),
      actions: [TextButton(onPressed: _close, child: Text(_error == null ? context.l.cancel : context.l.close))],
    );
  }
}
