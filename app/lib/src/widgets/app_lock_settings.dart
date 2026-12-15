import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_lock.dart';
import '../theme.dart';
import '../l10n.dart';

/// Settings → Privacy's app lock: on with a PIN, when it locks, the
/// fingerprint or face, and a new PIN.
class AppLockSettings extends StatefulWidget {
  AppLockSettings({super.key, AppLock? lock}) : lock = lock ?? AppLock.instance;

  final AppLock lock;

  @override
  State<AppLockSettings> createState() => _AppLockSettingsState();
}

class _AppLockSettingsState extends State<AppLockSettings> {
  bool _biometricsAvailable = false;

  @override
  void initState() {
    super.initState();
    widget.lock.biometrics.available().then((a) {
      if (mounted) setState(() => _biometricsAvailable = a);
    });
  }

  Future<void> _turnOn() async {
    final pin = await askNewPin(context);
    if (pin != null) await widget.lock.setPin(pin);
  }

  Future<void> _turnOff() async {
    if (await askPin(context, widget.lock, context.l.turnTheLockOff) && mounted) await widget.lock.turnOff();
  }

  Future<void> _changePin() async {
    if (!await askPin(context, widget.lock, context.l.changeYourPin) || !mounted) return;
    final pin = await askNewPin(context);
    if (pin != null) await widget.lock.setPin(pin);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ListenableBuilder(
      listenable: widget.lock,
      builder: (context, _) {
        final lock = widget.lock;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              key: const ValueKey('app-lock'),
              contentPadding: EdgeInsets.zero,
              value: lock.on,
              onChanged: (on) => on ? _turnOn() : _turnOff(),
              title: Text(
                context.l.appLock,
                style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
              ),
              subtitle: Text(
                'A PIN${_biometricsAvailable ? ', fingerprint or face' : ''} to open Miscord after time away. '
                'While it\'s locked, notifications only say there\'s something new. Kept on this device.',
                style: TextStyle(color: c.textMuted, height: 1.3),
              ),
            ),
            if (lock.on) ...[
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.l.lock, style: TextStyle(color: c.text)),
                trailing: DropdownButton<int>(
                  key: const ValueKey('app-lock-after'),
                  value: AppLock.choices.contains(lock.afterMinutes) ? lock.afterMinutes : 0,
                  dropdownColor: c.panel,
                  onChanged: (m) {
                    if (m != null) lock.setAfter(m);
                  },
                  items: [
                    for (final m in AppLock.choices)
                      DropdownMenuItem(
                        value: m,
                        child: Text(switch (m) {
                          0 => context.l.asSoonAsILeave,
                          60 => context.l.afterAnHourAway,
                          1 => context.l.afterAMinuteAway,
                          _ => context.l.afterMinutesAway(m),
                        }, style: TextStyle(color: c.text)),
                      ),
                  ],
                ),
              ),
              if (_biometricsAvailable)
                SwitchListTile(
                  key: const ValueKey('app-lock-biometrics'),
                  contentPadding: EdgeInsets.zero,
                  value: lock.useBiometrics,
                  onChanged: (on) async {
                    // Checked first, so it's known to work.
                    if (on && !await lock.biometrics.check(context.l.useYourFingerprintOrFaceFor)) return;
                    await lock.setUseBiometrics(on);
                  },
                  title: Text(context.l.unlockWithFingerprintOrFace, style: TextStyle(color: c.text)),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      key: const ValueKey('app-lock-change'),
                      onPressed: _changePin,
                      child: Text(context.l.changePin),
                    ),
                    OutlinedButton(
                      key: const ValueKey('app-lock-now'),
                      onPressed: lock.lockNow,
                      child: Text(context.l.lockNow),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Asks for a new PIN, twice; null if not given.
Future<String?> askNewPin(BuildContext context) =>
    showDialog<String>(context: context, builder: (context) => const _NewPinDialog());

/// Asks for the PIN set, for [why]; true once it's given right.
Future<bool> askPin(BuildContext context, AppLock lock, String why) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => _PinDialog(lock: lock, title: why),
    ) ??
    false;

TextField _pinField(
  TextEditingController controller, {
  required Key key,
  String? label,
  String? error,
  bool autofocus = false,
  ValueChanged<String>? onSubmitted,
}) => TextField(
  key: key,
  controller: controller,
  autofocus: autofocus,
  obscureText: true,
  keyboardType: TextInputType.number,
  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(AppLock.pinLengths.max)],
  onSubmitted: onSubmitted,
  decoration: InputDecoration(labelText: label, errorText: error),
);

class _NewPinDialog extends StatefulWidget {
  const _NewPinDialog();

  @override
  State<_NewPinDialog> createState() => _NewPinDialogState();
}

class _NewPinDialogState extends State<_NewPinDialog> {
  final _first = TextEditingController();
  final _again = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _first.dispose();
    _again.dispose();
    super.dispose();
  }

  void _done() {
    final pin = _first.text;
    if (pin.length < AppLock.pinLengths.min) {
      setState(() => _error = context.l.atLeastDigits(AppLock.pinLengths.min));
    } else if (_again.text != pin) {
      setState(() => _error = context.l.theTwoDontMatch);
    } else {
      Navigator.pop(context, pin);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      title: Text(context.l.chooseAPin),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l.toDigitsIfYouForgetIt(AppLock.pinLengths.min, AppLock.pinLengths.max),
              style: TextStyle(color: c.textMuted, fontSize: 13),
            ),
            _pinField(_first, key: const ValueKey('new-pin'), label: context.l.pin, autofocus: true),
            _pinField(
              _again,
              key: const ValueKey('new-pin-again'),
              label: context.l.again,
              error: _error,
              onSubmitted: (_) => _done(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
        FilledButton(key: const ValueKey('new-pin-save'), onPressed: _done, child: Text(context.l.save)),
      ],
    );
  }
}

class _PinDialog extends StatefulWidget {
  const _PinDialog({required this.lock, required this.title});

  final AppLock lock;
  final String title;

  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  final _pin = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final ok = await widget.lock.checkPin(_pin.text);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context, true);
    } else {
      setState(() => _error = context.l.thatsNotIt);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 320,
      child: _pinField(
        _pin,
        key: const ValueKey('current-pin'),
        label: context.l.yourPin,
        error: _error,
        autofocus: true,
        onSubmitted: (_) => _check(),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.l.cancel)),
      FilledButton(key: const ValueKey('current-pin-ok'), onPressed: _check, child: Text(context.l.ok)),
    ],
  );
}
