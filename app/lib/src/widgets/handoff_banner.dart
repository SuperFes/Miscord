import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../rust/api/identity.dart';
import '../theme.dart';

/// Someone we have a direct message with moved to a new account, linked
/// to the old by a signed claim, and asks back into the conversation: let
/// them in, or not.
class HandoffBanner extends StatefulWidget {
  const HandoffBanner({super.key, required this.handoff, required this.answer});

  final Handoff handoff;

  /// Lets them in (true), or turns them down.
  final Future<void> Function(bool accept) answer;

  @override
  State<HandoffBanner> createState() => _HandoffBannerState();
}

class _HandoffBannerState extends State<HandoffBanner> {
  bool _busy = false;

  Future<void> _answer(bool accept) async {
    setState(() => _busy = true);
    try {
      await widget.answer(accept);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text('Couldn\'t: ${errorText(e)}')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final h = widget.handoff;
    final who = h.oldName ?? h.old;
    return Container(
      key: const ValueKey('handoff-banner'),
      width: double.infinity,
      color: c.sidebar,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Icon(Icons.swap_horiz_rounded, color: c.accent, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$who moved to ${h.new_}',
                        style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                      ),
                      TextSpan(
                        text: ' and asks back into your conversation. Their accounts are linked by a signed key.',
                        style: TextStyle(color: c.textMuted),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  key: const ValueKey('handoff-accept'),
                  style: FilledButton.styleFrom(visualDensity: VisualDensity.compact, minimumSize: const Size(0, 36)),
                  onPressed: _busy ? null : () => _answer(true),
                  child: const Text('Let them in'),
                ),
                TextButton(
                  key: const ValueKey('handoff-decline'),
                  onPressed: _busy ? null : () => _answer(false),
                  child: const Text('Not now'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
