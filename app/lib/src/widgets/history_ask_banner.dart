import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../rust/api/history.dart';
import '../theme.dart';
import '../l10n.dart';

/// Someone who joined a channel after us asks for what was said before,
/// and sending history is set to ask first: send it, or not.
class HistoryAskBanner extends StatefulWidget {
  const HistoryAskBanner({super.key, required this.ask, required this.answer});

  final HistoryAsk ask;

  /// Sends it (true), or doesn't.
  final Future<void> Function(bool send) answer;

  @override
  State<HistoryAskBanner> createState() => _HistoryAskBannerState();
}

class _HistoryAskBannerState extends State<HistoryAskBanner> {
  bool _busy = false;

  Future<void> _answer(bool send) async {
    setState(() => _busy = true);
    try {
      await widget.answer(send);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(context.l.couldnt(errorText(e)))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final a = widget.ask;
    final who = a.userName ?? a.userId;
    final where = a.roomName ?? 'a channel';
    return Container(
      key: const ValueKey('history-ask-banner'),
      width: double.infinity,
      color: c.sidebar,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Icon(Icons.history_rounded, color: c.accent, size: 20),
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
                        text: context.l.askedForSHistory(who, where),
                        style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                      ),
                      TextSpan(
                        text: context.l.whatWasSaidThereBeforeThey,
                        style: TextStyle(color: c.textMuted),
                      ),
                    ],
                  ),
                ),
                FilledButton(
                  key: const ValueKey('history-ask-send'),
                  style: FilledButton.styleFrom(visualDensity: VisualDensity.compact, minimumSize: const Size(0, 36)),
                  onPressed: _busy ? null : () => _answer(true),
                  child: Text(context.l.sendIt),
                ),
                TextButton(
                  key: const ValueKey('history-ask-decline'),
                  onPressed: _busy ? null : () => _answer(false),
                  child: Text(context.l.notNow),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
