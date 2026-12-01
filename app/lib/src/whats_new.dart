/// What's new: each version's notes, bundled with the app (no fetching),
/// shown once on the first launch after an update and from Settings →
/// About. The same file is the GitHub release's notes.
library;

import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'about.dart';
import 'theme.dart';
import 'widgets/server_setup.dart' show SetupDialog;

/// The version whose notes were last shown, or that was running when the
/// notes were last looked for.
const _seenKey = 'whatsNew.seen';

/// [version]'s notes (`assets/notes/<version>.md`), or null when it has none.
Future<String?> releaseNotes(String version, {AssetBundle? bundle}) async {
  try {
    return (await (bundle ?? rootBundle).loadString('assets/notes/$version.md')).trim();
  } catch (_) {
    return null;
  }
}

/// This version and its notes if they haven't been shown yet: on the first
/// launch after an update. Never for a new install (nothing's new to
/// someone who's never used Miscord) or a development build. Only answers
/// once per version.
Future<(String, String)?> whatsNewDue({AssetBundle? bundle}) async {
  try {
    final v = await AppVersion.current();
    if (v.dev) return null;
    final prefs = await SharedPreferences.getInstance();
    final seen = prefs.getString(_seenKey);
    if (seen == v.version) return null;
    await prefs.setString(_seenKey, v.version);
    // Before this was kept, a place left behind means Miscord was used.
    final used = seen != null || prefs.getKeys().any((k) => k.startsWith('place.'));
    if (!used) return null;
    final notes = await releaseNotes(v.version, bundle: bundle);
    return notes == null ? null : (v.version, notes);
  } catch (e) {
    // Without a version or preferences (in tests), there's nothing to say.
    return null;
  }
}

/// The notes as a card over the app, after an update.
Future<void> showWhatsNew(BuildContext context, String version, String notes) => showDialog<void>(
  context: context,
  builder: (context) => SetupDialog(
    title: 'What\'s new in $version',
    body: ReleaseNotes(notes),
    actions: [
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
        onPressed: () => Navigator.pop(context),
        child: const Text('Nice'),
      ),
    ],
  ),
);

/// The notes as a page, from Settings → About.
class WhatsNewPage extends StatelessWidget {
  const WhatsNewPage({super.key, required this.version, required this.notes});

  final String version;
  final String notes;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(backgroundColor: c.sidebar, foregroundColor: c.text, title: Text('What\'s new in $version')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(16, 20, 16, 32), child: ReleaseNotes(notes)),
        ),
      ),
    );
  }
}

/// Release notes, written in Markdown.
class ReleaseNotes extends StatelessWidget {
  const ReleaseNotes(this.notes, {super.key});

  final String notes;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final theme = Theme.of(context);
    final base = theme.textTheme.bodyMedium!.copyWith(color: c.text, fontSize: 15, height: 1.4);
    return MarkdownBody(
      data: notes,
      selectable: true,
      onTapLink: (_, href, _) {
        if (href != null) launchUrl(Uri.parse(href), mode: LaunchMode.externalApplication);
      },
      styleSheet: MarkdownStyleSheet(
        p: base,
        listBullet: base,
        strong: base.copyWith(fontWeight: FontWeight.w700),
        a: base.copyWith(color: c.link),
        code: base.copyWith(fontFamily: 'monospace', fontSize: 13, backgroundColor: c.sidebar),
        h3: base.copyWith(fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 0.4, height: 2.4),
        blockSpacing: 8,
      ),
    );
  }
}
