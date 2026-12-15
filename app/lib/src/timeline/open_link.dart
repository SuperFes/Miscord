import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../links.dart';
import '../theme.dart';
import '../l10n.dart';

/// Opens a link tapped in a message.
///
/// Matrix links go to [onMatrix] first, which returns whether Miscord could
/// show the place itself; otherwise they open as matrix.to in the browser.
/// A link whose [text] hides where it goes asks first, as Discord does.
/// `javascript:`, `file:` and the like are never opened.
Future<void> openLink(
  BuildContext context,
  String href, {
  String? text,
  bool Function(MatrixLink link)? onMatrix,
}) async {
  final target = LinkTarget.of(href);
  if (target is BlockedLink) {
    _tell(
      context,
      target.scheme.isEmpty ? context.l.linksLikeThisBlocked : context.l.schemeLinksBlocked(target.scheme),
      copy: href,
    );
    return;
  }
  if (target is MatrixLink) {
    if (onMatrix?.call(target) ?? false) return;
    await _launch(context, target.matrixTo);
    return;
  }
  if (text != null && !linkTextMatches(text, href)) {
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => _LeavingDialog(href: href),
    );
    if (go != true || !context.mounted) return;
  }
  await _launch(context, target.href);
}

Future<void> _launch(BuildContext context, String href) async {
  Uri uri;
  try {
    uri = Uri.parse(href);
  } on FormatException {
    _tell(context, context.l.thatLinkIsntAValidAddress, copy: href);
    return;
  }
  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (e) {
    debugPrint('open $href: $e');
  }
  if (!opened && context.mounted) {
    _tell(context, context.l.nothingOnThisDeviceOpensLinks(uri.scheme), copy: href);
  }
}

void _tell(BuildContext context, String message, {required String copy}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  messenger?.showSnackBar(
    SnackBar(
      content: Text(message),
      persist: false,
      action: SnackBarAction(
        label: context.l.copyLink,
        onPressed: () => Clipboard.setData(ClipboardData(text: copy)),
      ),
    ),
  );
}

/// "Leaving Miscord": shows where a masked link really goes.
class _LeavingDialog extends StatelessWidget {
  const _LeavingDialog({required this.href});

  final String href;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      backgroundColor: c.sidebar,
      title: Text(context.l.leavingMiscord),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.l.thisLinkGoesTo, style: TextStyle(color: c.textMuted)),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: ShapeDecoration(color: c.rail, shape: context.shapes.control(6)),
              child: SelectableText(
                href,
                style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 8),
            Text(context.l.areYouSureYouWantTo3, style: TextStyle(color: c.textMuted)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: href));
            Navigator.pop(context, false);
          },
          child: Text(context.l.copyLink),
        ),
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.l.goBack)),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(context.l.visitSite)),
      ],
    );
  }
}
