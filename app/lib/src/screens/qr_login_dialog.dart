import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../clock.dart';
import '../errors.dart';

import '../rust/api/auth.dart';
import '../rust/api/client.dart';
import '../theme.dart';
import '../l10n.dart';

/// Signing in by showing a QR code to a device already signed in, which
/// approves this one and hands over its keys. Pops the signed-in client, or
/// null when given up.
class QrLoginDialog extends StatefulWidget {
  const QrLoginDialog({super.key, required this.start, this.onSignedIn});

  /// Prepares the sign-in.
  final Future<PendingQrLogin> Function() start;

  /// Saves the session, before the dialog closes with it.
  final Future<void> Function(MiscordClient client)? onSignedIn;

  @override
  State<QrLoginDialog> createState() => _QrLoginDialogState();
}

class _QrLoginDialogState extends State<QrLoginDialog> {
  PendingQrLogin? _login;
  StreamSubscription<QrStep>? _steps;
  QrStep? _step;
  String? _error;
  final _code = TextEditingController();
  bool _sending = false;

  /// Signed in: nothing left to stop.
  bool _finished = false;

  /// When the code on show went up: one that's been up a while and stops
  /// working has run out unscanned, and a new one takes its place.
  DateTime? _shownAt;

  /// How long a code is up before its failing means it ran out.
  static const _codeLife = Duration(seconds: 30);

  @override
  void initState() {
    super.initState();
    _begin();
  }

  Future<void> _begin() async {
    try {
      final login = await widget.start();
      if (!mounted) {
        login.cancel();
        return;
      }
      _login = login;
      _steps = login.run().listen(
        (step) async {
          if (step is QrStep_Done) {
            _finished = true;
            final client = login.client();
            if (client == null) return;
            await widget.onSignedIn?.call(client);
            if (mounted) Navigator.pop(context, client);
            return;
          }
          if (!mounted) return;
          if (step is QrStep_Show && _step is! QrStep_Show) _shownAt = clock();
          setState(() => _step = step);
        },
        onError: (Object e) {
          if (!mounted) return;
          if (_ranOut) {
            debugPrint('qr sign-in: the code ran out unscanned, showing a new one: $e');
            _again();
          } else {
            setState(() => _error = errorText(e));
          }
        },
      );
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  /// The code was up, unscanned, for long enough to have run out.
  bool get _ranOut =>
      _step is QrStep_Show &&
      switch (_shownAt) {
        final at? => clock().difference(at) >= _codeLife,
        null => false,
      };

  /// Starts over with a new code.
  void _again() {
    _login?.cancel();
    _steps?.cancel();
    _login = null;
    _steps = null;
    _shownAt = null;
    setState(() {
      _step = null;
      _error = null;
      _code.clear();
    });
    _begin();
  }

  @override
  void dispose() {
    // Closed another way (Back on Android): signing in stops too, or opening
    // it again would run a second beside it.
    if (!_finished) _login?.cancel();
    _steps?.cancel();
    _code.dispose();
    super.dispose();
  }

  void _close() {
    _login?.cancel();
    Navigator.pop(context);
  }

  Future<void> _sendCode() async {
    final code = int.tryParse(_code.text.trim());
    if (code == null || code < 0 || code > 99 || _sending) return;
    setState(() => _sending = true);
    try {
      await _login?.sendCheckCode(code: code);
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
      (final error?, _) => Text(context.l.couldntSignInThisWay(error), style: TextStyle(color: c.mention)),
      (_, null) => const Center(
        child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
      ),
      (_, QrStep_Show(:final modules, :final width)) => Column(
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
          note(context.l.onADeviceYoureSignedIn),
        ],
      ),
      (_, QrStep_EnterCheckCode()) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          note(context.l.typeTheTwoDigitsYourOther),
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
      (_, QrStep_WaitingForApproval(:final userCode)) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          note(context.l.approveThisDeviceOnYourOther),
          if (userCode.isNotEmpty) ...[
            const SizedBox(height: 12),
            SelectableText(
              userCode,
              style: TextStyle(color: c.text, fontSize: 24, fontWeight: FontWeight.w700),
            ),
          ],
        ],
      ),
      (_, _) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          note(context.l.bringingOverYourKeysAndVerification),
        ],
      ),
    };
    return AlertDialog(
      backgroundColor: c.sidebar,
      title: Text(context.l.signInWithAQrCode, style: TextStyle(color: c.text)),
      content: SizedBox(width: 320, child: body),
      actions: [
        TextButton(onPressed: _close, child: Text(_error == null ? context.l.cancel : context.l.close)),
        if (_error != null) FilledButton(onPressed: _again, child: Text(context.l.tryAgain)),
      ],
    );
  }
}

/// Draws a QR code's modules, dark on whatever is behind.
class QrPainter extends CustomPainter {
  QrPainter({required this.modules, required this.width});

  final List<bool> modules;
  final int width;

  @override
  void paint(Canvas canvas, Size size) {
    if (width <= 0) return;
    final cell = size.shortestSide / width;
    final dark = Paint()..color = Colors.black;
    for (var i = 0; i < modules.length; i++) {
      if (!modules[i]) continue;
      // A hair larger, so neighbouring modules leave no seams.
      canvas.drawRect(Rect.fromLTWH((i % width) * cell, (i ~/ width) * cell, cell + 0.5, cell + 0.5), dark);
    }
  }

  @override
  bool shouldRepaint(QrPainter old) => old.modules != modules || old.width != width;
}
