import 'package:material_ui/material_ui.dart';

import '../theme.dart';
import '../errors.dart';

/// The server ended this session but kept the device (a soft logout): sign
/// back in with the password, and the messages and keys on this device
/// carry on as they were.
class ReauthScreen extends StatefulWidget {
  const ReauthScreen({super.key, required this.userId, required this.onPassword, required this.onSignOut});

  final String userId;

  /// Signs back in; throws when the password is wrong.
  final Future<void> Function(String password) onPassword;

  /// Gives up on the session instead, as a full sign-out.
  final VoidCallback onSignOut;

  @override
  State<ReauthScreen> createState() => _ReauthScreenState();
}

class _ReauthScreenState extends State<ReauthScreen> {
  final _password = TextEditingController();
  bool _working = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_password.text.isEmpty || _working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await widget.onPassword(_password.text);
    } catch (e) {
      if (mounted) setState(() => _error = 'Couldn\'t sign in: ${errorText(e)}');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [c.rail, Color.lerp(c.rail, c.accent, 0.35)!],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: ShapeDecoration(
                  color: c.sidebar,
                  shape: context.shapes.surface(16),
                  shadows: const [BoxShadow(color: Color(0x66000000), blurRadius: 40, offset: Offset(0, 16))],
                ),
                child: AutofillGroup(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Sign in again',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: c.text, fontSize: 24, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Your homeserver ended this session. Enter the password for ${widget.userId} to carry '
                        'on: this device keeps its messages and encryption keys.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: c.textMuted, height: 1.4),
                      ),
                      const SizedBox(height: 24),
                      TextField(
                        controller: _password,
                        autofocus: true,
                        obscureText: true,
                        enabled: !_working,
                        autofillHints: const [AutofillHints.password],
                        decoration: const InputDecoration(labelText: 'Password'),
                        onSubmitted: (_) => _submit(),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _working ? null : _submit,
                        child: _working
                            ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Sign in'),
                      ),
                      const SizedBox(height: 8),
                      TextButton(onPressed: _working ? null : widget.onSignOut, child: const Text('Sign out instead')),
                      if (_error case final error?) ...[
                        const SizedBox(height: 12),
                        SelectableText(error, style: TextStyle(color: c.mention)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
