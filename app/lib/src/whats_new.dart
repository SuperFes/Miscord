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
import 'l10n.dart';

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

/// A version's number as parts to compare: `0.12.3` as (0, 12, 3).
List<int> _parts(String version) => version.split('-').first.split('.').map((p) => int.tryParse(p) ?? 0).toList();

/// Whether version [a] comes after [b].
bool versionAfter(String a, String b) {
  final x = _parts(a), y = _parts(b);
  for (var i = 0; i < x.length || i < y.length; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d > 0;
  }
  return false;
}

/// One version's notes.
typedef VersionNotes = ({String version, String notes});

/// Every version's notes bundled with the app, newest first.
Future<List<VersionNotes>> allReleaseNotes({AssetBundle? bundle}) async {
  final b = bundle ?? rootBundle;
  try {
    final manifest = await AssetManifest.loadFromAssetBundle(b);
    final versions = [
      for (final key in manifest.listAssets())
        if (key.startsWith('assets/notes/') && key.endsWith('.md'))
          key.substring('assets/notes/'.length, key.length - '.md'.length),
    ]..sort((a, b) => versionAfter(a, b) ? -1 : (versionAfter(b, a) ? 1 : 0));
    return [
      for (final version in versions)
        if (await releaseNotes(version, bundle: b) case final notes?) (version: version, notes: notes),
    ];
  } catch (_) {
    return const [];
  }
}

/// This version and what's new in it, if that hasn't been shown yet: on the
/// first launch after an update. Updating past versions brings their notes
/// too, newest first. Never for a new install (nothing's new to someone
/// who's never used Miscord) or a development build. Only answers once per
/// version.
Future<(String, List<VersionNotes>)?> whatsNewDue({AssetBundle? bundle}) async {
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
    if (await releaseNotes(v.version, bundle: bundle) == null) return null;
    final since = [
      for (final n in await allReleaseNotes(bundle: bundle))
        if (!versionAfter(n.version, v.version) && (seen == null || versionAfter(n.version, seen))) n,
    ];
    // Without the version seen last, only this one's: there's no knowing
    // how far back to go.
    return (v.version, seen == null ? since.take(1).toList() : since);
  } catch (e) {
    // Without a version or preferences (in tests), there's nothing to say.
    return null;
  }
}

/// The notes as a card over the app, after an update: [version]'s, and
/// those of any versions skipped on the way.
Future<void> showWhatsNew(BuildContext context, String version, List<VersionNotes> notes) => showDialog<void>(
  context: context,
  builder: (context) => SetupDialog(
    title: context.l.whatsNewIn(version),
    body: notes.length == 1 ? ReleaseNotes(notes.single.notes) : ChangelogNotes(notes),
    actions: [
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
        onPressed: () => Navigator.pop(context),
        child: Text(context.l.nice),
      ),
    ],
  ),
);

/// Every version's notes, newest first, from Settings → About.
class ChangelogPage extends StatelessWidget {
  const ChangelogPage({super.key, required this.notes, this.current});

  final List<VersionNotes> notes;

  /// The version running, marked as such.
  final String? current;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(backgroundColor: c.sidebar, foregroundColor: c.text, title: Text(context.l.changelog)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
            itemCount: notes.length,
            itemBuilder: (context, i) => _Version(notes[i], current: notes[i].version == current, first: i == 0),
          ),
        ),
      ),
    );
  }
}

/// Several versions' notes, each under its number.
class ChangelogNotes extends StatelessWidget {
  const ChangelogNotes(this.notes, {super.key});

  final List<VersionNotes> notes;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [for (final (i, n) in notes.indexed) _Version(n, first: i == 0)],
  );
}

class _Version extends StatelessWidget {
  const _Version(this.notes, {this.current = false, this.first = false});

  final VersionNotes notes;
  final bool current;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: EdgeInsets.only(top: first ? 0 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                notes.version,
                key: ValueKey('version-${notes.version}'),
                style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
              ),
              if (current) ...[
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(4)),
                  child: Text(
                    context.l.thisVersion,
                    style: TextStyle(color: c.onAccent, fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          ReleaseNotes(notes.notes),
        ],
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
