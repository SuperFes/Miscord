import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_lock.dart';
import '../theme.dart';

/// Covers [child] with the lock screen while [lock] is locked, and locks it
/// after the time away chosen.
class AppLockGate extends StatefulWidget {
  const AppLockGate({super.key, required this.lock, required this.child});

  final AppLock lock;
  final Widget child;

  @override
  State<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends State<AppLockGate> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      // Out of sight: in the background, minimised or in the tray.
      onHide: () => unawaited(widget.lock.away()),
      onShow: () => unawaited(widget.lock.back()),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.lock,
    builder: (context, _) {
      // Until the settings are read, nothing shows: it may be locked.
      final covered = widget.lock.locked || !widget.lock.loaded;
      return Stack(
        children: [
          // What's behind is neither seen, read out nor touched.
          ExcludeSemantics(
            excluding: covered,
            child: IgnorePointer(ignoring: covered, child: widget.child),
          ),
          if (covered)
            Positioned.fill(
              child: widget.lock.loaded
                  // Its own overlay, for tooltips: it's above the app's navigator.
                  ? Overlay(
                      initialEntries: [OverlayEntry(builder: (_) => LockScreen(lock: widget.lock))],
                    )
                  : ColoredBox(color: context.colors.chat),
            ),
        ],
      );
    },
  );
}

/// The PIN pad, and the fingerprint or face button where chosen.
class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.lock});

  final AppLock lock;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String _pin = '';
  bool _wrong = false;
  bool _checking = false;
  Timer? _tick;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    // The fingerprint or face straight away, as phones' own apps ask.
    if (widget.lock.useBiometrics) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _biometrics());
    }
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (widget.lock.waitUntil != null && mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _biometrics() async {
    if (!mounted) return;
    await widget.lock.unlockWithBiometrics();
  }

  void _press(String digit) {
    if (_checking || widget.lock.waitUntil != null || _pin.length >= AppLock.pinLengths.max) return;
    setState(() {
      _pin += digit;
      _wrong = false;
    });
  }

  void _back() {
    if (_pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Future<void> _submit() async {
    if (_pin.length < AppLock.pinLengths.min || _checking) return;
    setState(() => _checking = true);
    final ok = await widget.lock.unlockWithPin(_pin);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _pin = '';
      _wrong = !ok;
    });
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final char = event.character;
    if (char != null && RegExp(r'^\d$').hasMatch(char)) {
      _press(char);
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.backspace) {
      _back();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter || event.logicalKey == LogicalKeyboardKey.numpadEnter) {
      _submit();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// Asking whether to sign out, for a forgotten PIN.
  bool _forgetting = false;
  bool _signingOut = false;

  Widget _forgotPanel(MiscordColors c) => SizedBox(
    width: 360,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Forgot your PIN?',
          style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        Text(
          'Miscord can sign every account on this device out and turn the lock off. Sign in again afterwards: '
          'with your recovery key or another device, your encrypted messages come back.',
          textAlign: TextAlign.center,
          style: TextStyle(color: c.textMuted, height: 1.4),
        ),
        const SizedBox(height: 20),
        // The theme's filled buttons are full width.
        FilledButton(
          key: const ValueKey('lock-forgot-sign-out'),
          style: FilledButton.styleFrom(backgroundColor: c.mentionFill),
          onPressed: _signingOut
              ? null
              : () async {
                  setState(() => _signingOut = true);
                  await widget.lock.forgot();
                  if (mounted) setState(() => _signingOut = false);
                },
          child: const Text('Sign out'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _signingOut ? null : () => setState(() => _forgetting = false),
          child: const Text('Back'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final wait = widget.lock.waitUntil;
    final String message;
    if (wait != null) {
      final seconds = wait.difference(DateTime.now()).inSeconds + 1;
      message = 'Too many tries. Try again in ${seconds}s.';
    } else if (_wrong) {
      message = 'That\'s not it.';
    } else {
      message = 'Enter your PIN';
    }
    Widget key(String label, {VoidCallback? onTap, Widget? child, Key? key}) => Padding(
      padding: const EdgeInsets.all(6),
      child: SizedBox.square(
        dimension: 68,
        child: Material(
          color: onTap == null ? Colors.transparent : c.elevated,
          shape: const CircleBorder(),
          child: InkWell(
            key: key,
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Center(
              child:
                  child ??
                  Text(
                    label,
                    style: TextStyle(color: c.text, fontSize: 24, fontWeight: FontWeight.w500),
                  ),
            ),
          ),
        ),
      ),
    );
    Widget digit(String d) => key(d, key: ValueKey('lock-digit-$d'), onTap: () => _press(d));
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _key,
      child: Material(
        color: c.chat,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: _forgetting
                  ? _forgotPanel(c)
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.lock_rounded, size: 40, color: c.accent),
                        const SizedBox(height: 12),
                        Text(
                          'Miscord is locked',
                          style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          message,
                          key: const ValueKey('lock-message'),
                          style: TextStyle(color: _wrong || wait != null ? c.mention : c.textMuted),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (var i = 0; i < AppLock.pinLengths.max; i++)
                              if (i < _pin.length || i < AppLock.pinLengths.min)
                                Container(
                                  width: 12,
                                  height: 12,
                                  margin: const EdgeInsets.symmetric(horizontal: 5),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: i < _pin.length ? c.accent : Colors.transparent,
                                    border: Border.all(color: i < _pin.length ? c.accent : c.textFaint, width: 1.5),
                                  ),
                                ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        for (final row in const [
                          ['1', '2', '3'],
                          ['4', '5', '6'],
                          ['7', '8', '9'],
                        ])
                          Row(mainAxisSize: MainAxisSize.min, children: [for (final d in row) digit(d)]),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.lock.useBiometrics)
                              key(
                                '',
                                key: const ValueKey('lock-biometrics'),
                                onTap: _biometrics,
                                child: Tooltip(
                                  message: 'Fingerprint or face',
                                  child: Icon(Icons.fingerprint_rounded, color: c.text, size: 30),
                                ),
                              )
                            else
                              key(
                                '',
                                key: const ValueKey('lock-back'),
                                onTap: _pin.isEmpty ? null : _back,
                                child: Icon(Icons.backspace_outlined, color: c.textMuted),
                              ),
                            digit('0'),
                            key(
                              '',
                              key: const ValueKey('lock-enter'),
                              onTap: _pin.length >= AppLock.pinLengths.min ? _submit : null,
                              child: Icon(
                                Icons.arrow_forward_rounded,
                                color: _pin.length >= AppLock.pinLengths.min ? c.accent : c.textFaint,
                              ),
                            ),
                          ],
                        ),
                        if (widget.lock.useBiometrics && _pin.isNotEmpty)
                          TextButton(onPressed: _back, child: const Text('Delete a digit')),
                        const SizedBox(height: 12),
                        TextButton(
                          key: const ValueKey('lock-forgot'),
                          onPressed: () => setState(() => _forgetting = true),
                          child: Text('Forgot your PIN?', style: TextStyle(color: c.textMuted)),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
