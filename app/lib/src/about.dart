/// What Miscord is: its version, where it comes from, and the licences of
/// everything it's built from, for Settings → About.
library;

import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'emoji_style.dart';
import 'theme.dart';
import 'updates.dart';
import 'whats_new.dart';
import 'l10n.dart';
import 'widgets/problem_reports_view.dart';

const repository = 'https://github.com/SuperFes/Miscord';

/// The version this is, as the build named it.
class AppVersion {
  const AppVersion({required this.version, required this.build, required this.platform});

  /// `0.9.0` for a release; `0.0.0-dev.<commit>` for a build from CI between
  /// releases, `0.0.0-dev` for one built by hand.
  final String version;
  final String build;

  /// The system it's running on, like "Linux x64 (6.12.1-gentoo)".
  final String platform;

  static Future<AppVersion>? _current;

  /// This build's version, read once.
  static Future<AppVersion> current() => _current ??= PackageInfo.fromPlatform().then(
    (p) => AppVersion(version: p.version, build: p.buildNumber, platform: _platform()),
  );

  /// Stands in for this build's version, in tests.
  @visibleForTesting
  static set debugCurrent(AppVersion? version) => _current = version == null ? null : Future.value(version);

  /// A build between releases rather than a release.
  bool get dev => version.startsWith('0.0.0-dev');

  /// The commit a CI build between releases was made from.
  String? get commit => dev && version.startsWith('0.0.0-dev.') ? version.substring('0.0.0-dev.'.length) : null;

  /// "0.9.0 (build 123)", or "development build abc1234".
  String get label => dev
      ? 'development build${commit == null ? '' : ' $commit'}'
      : '$version${build.isEmpty || build == '0' ? '' : ' (build $build)'}';

  /// The release's page, with its notes; null between releases.
  Uri? get releasePage => dev ? null : Uri.parse('$repository/releases/tag/v$version');

  /// What to paste into a bug report.
  String get report => 'Miscord $label · $platform';
}

String _platform() {
  final os = switch (defaultTargetPlatform) {
    TargetPlatform.android => 'Android',
    TargetPlatform.iOS => 'iOS',
    TargetPlatform.linux => 'Linux',
    TargetPlatform.macOS => 'macOS',
    TargetPlatform.windows => 'Windows',
    TargetPlatform.fuchsia => 'Fuchsia',
  };
  if (kIsWeb) return os;
  final arch = Abi.current().toString().split('_').last;
  return '$os $arch (${Platform.operatingSystemVersion})';
}

/// A crate's version, after its name.
final _version = RegExp(r' \d\S*$');

/// Adds the licences Flutter doesn't know of to its list: Miscord's own,
/// the Rust crates and C libraries in its core, the Inter font, the
/// emoji data, and read aloud's word list and voices. Flutter adds its
/// own and every Dart package's.
void registerLicenses() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Miscord'], await rootBundle.loadString('assets/licenses/miscord.txt'));
    yield LicenseEntryWithLineBreaks([words.interFont], await rootBundle.loadString('assets/fonts/Inter-LICENSE.txt'));
    yield LicenseEntryWithLineBreaks(['emojibase-data'], await rootBundle.loadString('assets/licenses/emojibase.txt'));
    yield LicenseEntryWithLineBreaks([
      'CMU Pronouncing Dictionary',
    ], await rootBundle.loadString('assets/licenses/cmudict.txt'));
    yield LicenseEntryWithLineBreaks(['Piper voices'], await rootBundle.loadString('assets/licenses/piper-voices.txt'));
    // The emoji styles there are to download.
    for (final style in EmojiStyle.values) {
      if (style.credit case final credit?) yield LicenseEntryWithLineBreaks(['${style.label} emoji'], credit);
    }
    final rust = jsonDecode(await rootBundle.loadString('assets/licenses/rust.json')) as List<Object?>;
    for (final entry in rust.cast<Map<String, Object?>>()) {
      final crates = (entry['crates']! as List<Object?>).cast<String>();
      // The licence page lists packages by name; a crate's version follows
      // its name.
      yield LicenseEntryWithLineBreaks([
        for (final c in crates) c.replaceFirst(_version, ''),
      ], entry['text']! as String);
    }
  });
}

/// Settings → About: the version, links to the source, the release notes
/// and issues, and the licences.
class AboutSection extends StatelessWidget {
  const AboutSection({super.key, this.updates});

  /// The update check's settings, where there's one; for tests.
  final UpdateCheck? updates;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return FutureBuilder<AppVersion>(
      future: AppVersion.current(),
      builder: (context, snapshot) {
        final v = snapshot.data;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image.asset('assets/app-icons/default.png', width: 64, height: 64),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l.miscord,
                        style: TextStyle(color: c.text, fontSize: 22, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      SelectableText(v == null ? '' : context.l.version(v.label), style: TextStyle(color: c.textMuted)),
                      Text(v?.platform ?? '', style: TextStyle(color: c.textFaint, fontSize: 12)),
                    ],
                  ),
                ),
                if (v != null)
                  IconButton(
                    tooltip: context.l.copyVersion,
                    icon: Icon(Icons.copy_rounded, color: c.textMuted, size: 20),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: v.report));
                      ScaffoldMessenger.maybeOf(context)
                          ?.showSnackBar(SnackBar(content: Text(context.l.versionCopiedReadyToPasteIn)));
                    },
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(context.l.aMatrixChatClientWithDiscord, style: TextStyle(color: c.textMuted)),
            const SizedBox(height: 20),
            if (updates != null || UpdateCheck.supported) ...[
              UpdateSettings(check: updates),
              const SizedBox(height: 20),
            ],
            const ProblemReportsSection(),
            const SizedBox(height: 20),
            AboutLink(
              icon: Icons.new_releases_outlined,
              title: context.l.changelog,
              subtitle: v == null || v.dev
                  ? context.l.whatsNewInEachVersion
                  : context.l.whatsNewInAndEachVersion(v.version),
              onTap: () async {
                final navigator = Navigator.of(context);
                final notes = await allReleaseNotes();
                if (notes.isEmpty) {
                  await launchUrl(Uri.parse('$repository/releases'), mode: LaunchMode.externalApplication);
                } else {
                  await navigator.push(
                    MaterialPageRoute<void>(
                      builder: (_) => ChangelogPage(notes: notes, current: v?.version),
                    ),
                  );
                }
              },
            ),
            AboutLink(
              icon: Icons.code_rounded,
              title: context.l.sourceCode,
              subtitle: context.l.miscordOnGithub,
              url: Uri.parse(repository),
            ),
            AboutLink(
              icon: Icons.bug_report_outlined,
              title: context.l.reportAProblem,
              subtitle: context.l.orAskForSomethingTheLog,
              url: Uri.parse('$repository/issues'),
            ),
            AboutLink(
              icon: Icons.gavel_rounded,
              title: context.l.openSourceLicences,
              subtitle: context.l.ofTheLibrariesFontsAndData,
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'Miscord',
                applicationVersion: v?.label,
                applicationIcon: Padding(
                  padding: const EdgeInsets.all(8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset('assets/app-icons/default.png', width: 48, height: 48),
                  ),
                ),
                applicationLegalese: context.l.copyright2026AaronNixonAndContributors,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// A row of the About page, opening a page in the browser or in the app.
class AboutLink extends StatelessWidget {
  const AboutLink({super.key, required this.icon, required this.title, required this.subtitle, this.url, this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final Uri? url;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final url = this.url;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        tileColor: c.sidebar,
        shape: context.shapes.surface(),
        leading: Icon(icon, color: c.textMuted),
        title: Text(
          title,
          style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(subtitle, style: TextStyle(color: c.textMuted)),
        trailing: Icon(url != null ? Icons.open_in_new_rounded : Icons.chevron_right_rounded, color: c.textMuted),
        onTap: url != null ? () => launchUrl(url, mode: LaunchMode.externalApplication) : onTap,
      ),
    );
  }
}

/// The version, small and faint, at the foot of Settings, as on Discord.
class VersionFooter extends StatelessWidget {
  const VersionFooter({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return FutureBuilder<AppVersion>(
      future: AppVersion.current(),
      builder: (context, snapshot) => switch (snapshot.data) {
        null => const SizedBox(height: 32),
        final v => Padding(
          padding: const EdgeInsets.only(top: 16),
          child: SelectableText(
            context.l.miscord2(v.label, v.platform),
            textAlign: TextAlign.center,
            style: TextStyle(color: c.textFaint, fontSize: 12, height: 1.5),
          ),
        ),
      },
    );
  }
}
