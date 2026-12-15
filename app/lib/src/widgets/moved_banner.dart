import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../theme.dart';
import '../l10n.dart';

/// Above an upgraded room's composer: it carries on in a new version,
/// which joining (or, once joined, going to) is one click.
class MovedBanner extends StatefulWidget {
  const MovedBanner({super.key, required this.what, required this.joined, required this.go});

  /// "channel", "server" or "conversation".
  final String what;

  /// We're in the new version already.
  final bool joined;

  /// Joins the new version if need be, and opens it.
  final Future<void> Function() go;

  @override
  State<MovedBanner> createState() => _MovedBannerState();
}

class _MovedBannerState extends State<MovedBanner> {
  bool _busy = false;

  Future<void> _go() async {
    setState(() => _busy = true);
    try {
      await widget.go();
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
    return Container(
      key: const ValueKey('moved-banner'),
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(color: c.elevated, borderRadius: BorderRadius.circular(8)),
      child: Row(
        children: [
          Icon(Icons.upgrade_rounded, color: c.accent, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: context.l.thisMovedToANewVersion(widget.what),
                    style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                  ),
                  TextSpan(
                    text: widget.joined
                        ? 'What\'s said now is said there.'
                        : 'Its admins upgraded it; join the new one to carry on.',
                    style: TextStyle(color: c.textMuted),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            key: const ValueKey('moved-go'),
            style: FilledButton.styleFrom(visualDensity: VisualDensity.compact, minimumSize: const Size(0, 36)),
            onPressed: _busy ? null : _go,
            child: Text(widget.joined ? 'Go there' : 'Join the new version'),
          ),
        ],
      ),
    );
  }
}
