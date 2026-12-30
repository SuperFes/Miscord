/// Telling people a newer Miscord is out, where nothing else will: the
/// AppImage, the Windows zip, and the Flatpak, a bundle from the release
/// with no repository behind it for `flatpak update` to ask. At most once
/// a day, it asks GitHub for the latest release; it can be turned off
/// under Settings → About.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'about.dart';
import 'flatpak.dart';
import 'sailfish.dart' show isSailfish;
import 'self_update.dart';
import 'tray.dart' show AppWindow;
import 'theme.dart';
import 'whats_new.dart';
import 'voice.dart' show VoiceScope;
import 'widgets/server_setup.dart' show SetupDialog, confirmDanger;
import 'errors.dart';
import 'l10n.dart';

/// A release newer than this one.
class Update {
  const Update({required this.version, required this.page, required this.notes, this.assets = const {}});

  factory Update.fromJson(Map<String, Object?> json) => Update(
    version: json['version']! as String,
    page: json['page']! as String,
    notes: json['notes'] as String? ?? '',
    assets: (json['assets'] as Map<String, Object?>? ?? const {}).cast<String, String>(),
  );

  final String version;

  /// The release's page, with its files.
  final String page;
  final String notes;

  /// The release's files, by name: where each downloads from.
  final Map<String, String> assets;

  Map<String, Object?> toJson() => {'version': version, 'page': page, 'notes': notes, 'assets': assets};
}

/// Fetches [url]'s body. Tests give [UpdateCheck] their own.
typedef Fetch = Future<String> Function(Uri url);

class UpdateCheck {
  UpdateCheck({Fetch? fetch, DateTime Function()? now}) : _fetch = fetch ?? _get, _now = now ?? DateTime.now;

  final Fetch _fetch;
  final DateTime Function() _now;

  static const _enabledKey = 'updates.check';
  static const _checkedKey = 'updates.checked';
  static const _latestKey = 'updates.latest';
  static const _dismissedKey = 'updates.dismissed';

  static final releases = Uri.parse('https://api.github.com/repos/SuperFes/Miscord/releases?per_page=10');

  /// Whether this install has no other way to hear of updates: an AppImage,
  /// the Windows zip, or the Flatpak bundle. Package managers and app
  /// stores do it themselves. Only the AppImage puts one in place itself
  /// ([SelfUpdate]); the others download the new one from its page.
  static bool get supported =>
      !kIsWeb &&
      (Platform.isLinux && (Platform.environment.containsKey('APPIMAGE') || inFlatpak || isSailfish) ||
          Platform.isWindows);

  static Future<bool> enabled() async {
    try {
      return (await SharedPreferences.getInstance()).getBool(_enabledKey) ?? true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setEnabled(bool on) async => (await SharedPreferences.getInstance()).setBool(_enabledKey, on);

  /// A newer release than [current], to show a banner for: asks GitHub if
  /// it's been a day since it last did (or [now] says so), otherwise
  /// answers from what it heard then. Null when there's none, or it was
  /// dismissed, or checking is off or not for this install.
  Future<Update?> check(AppVersion current, {bool now = false}) async {
    if (current.dev) return null;
    final prefs = await SharedPreferences.getInstance();
    if (!(prefs.getBool(_enabledKey) ?? true)) return null;
    final checked = prefs.getInt(_checkedKey);
    final due = now || checked == null || _now().difference(DateTime.fromMillisecondsSinceEpoch(checked)).inHours >= 24;
    if (due) {
      final latest = await _latest();
      await prefs.setInt(_checkedKey, _now().millisecondsSinceEpoch);
      if (latest == null) {
        await prefs.remove(_latestKey);
      } else {
        await prefs.setString(_latestKey, jsonEncode(latest.toJson()));
      }
    }
    final raw = prefs.getString(_latestKey);
    if (raw == null) return null;
    final latest = Update.fromJson(jsonDecode(raw) as Map<String, Object?>);
    if (!isNewer(latest.version, current.version)) return null;
    if (!now && prefs.getString(_dismissedKey) == latest.version) return null;
    return latest;
  }

  /// No more banners for [update]; the next release brings one again.
  static Future<void> dismiss(Update update) async =>
      (await SharedPreferences.getInstance()).setString(_dismissedKey, update.version);

  /// The newest published release, pre-releases too (they're all
  /// pre-releases so far).
  Future<Update?> _latest() async {
    final list = jsonDecode(await _fetch(releases)) as List<Object?>;
    for (final r in list.cast<Map<String, Object?>>()) {
      if (r['draft'] == true) continue;
      final tag = r['tag_name'] as String? ?? '';
      if (!tag.startsWith('v')) continue;
      return Update(
        version: tag.substring(1),
        page: r['html_url']! as String,
        notes: r['body'] as String? ?? '',
        assets: {
          for (final a in (r['assets'] as List<Object?>? ?? const []).cast<Map<String, Object?>>())
            if ((a['name'], a['browser_download_url']) case (final String name, final String url)) name: url,
        },
      );
    }
    return null;
  }

  static Future<String> _get(Uri url) async {
    final client = HttpClient()..userAgent = words.miscordUpdateCheck;
    try {
      final request = await client.getUrl(url);
      request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      final response = await request.close().timeout(const Duration(seconds: 20));
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) throw HttpException('GitHub said ${response.statusCode}', uri: url);
      return body;
    } finally {
      client.close();
    }
  }
}

/// Whether version [a] comes after [b]: `0.10.0` after `0.9.1`, and a
/// release after its own pre-releases (`1.0.0` after `1.0.0-beta.2`).
bool isNewer(String a, String b) {
  List<int> numbers(String v) => [for (final p in v.split('-').first.split('.')) int.tryParse(p) ?? 0];
  final x = numbers(a), y = numbers(b);
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d > 0;
  }
  final preA = a.contains('-'), preB = b.contains('-');
  if (preA != preB) return preB;
  return preA && a.compareTo(b) > 0;
}

/// A newer Miscord is out: what's in it, and where to get it.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({super.key, required this.update, required this.onDismiss, this.self});

  final Update update;
  final VoidCallback onDismiss;

  /// For tests; the app's otherwise.
  final SelfUpdate? self;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final buttonStyle = TextButton.styleFrom(
      foregroundColor: c.onAccent,
      visualDensity: VisualDensity.compact,
      minimumSize: const Size(0, 36),
    );
    return Container(
      width: double.infinity,
      color: c.accent,
      padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
      child: Row(
        children: [
          Icon(Icons.system_update_alt_rounded, color: c.onAccent, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Text(
                  context.l.miscordIsOut(update.version),
                  style: TextStyle(color: c.onAccent, fontWeight: FontWeight.w600),
                ),
                if (update.notes.trim().isNotEmpty)
                  TextButton(
                    style: buttonStyle,
                    onPressed: () => showUpdateNotes(context, update),
                    child: Text(context.l.whatsNew),
                  ),
                UpdateAction(update: update, banner: true, self: self),
              ],
            ),
          ),
          IconButton(
            tooltip: context.l.notNow,
            icon: Icon(Icons.close_rounded, color: c.onAccent, size: 20),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}

/// What can be done about [update] here: put in place and restarted into,
/// where Miscord can update itself (the AppImage), or downloaded by hand.
class UpdateAction extends StatelessWidget {
  const UpdateAction({super.key, required this.update, this.banner = false, this.self});

  final Update update;

  /// In the banner, on the accent colour; About's otherwise.
  final bool banner;

  /// For tests; the app's otherwise.
  final SelfUpdate? self;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final self = this.self ?? selfUpdate;
    final fg = banner ? c.onAccent : c.text;
    Widget button(String label, IconData icon, VoidCallback onPressed) => banner
        ? TextButton(
            style: TextButton.styleFrom(
              foregroundColor: c.onAccent,
              visualDensity: VisualDensity.compact,
              minimumSize: const Size(0, 36),
            ),
            onPressed: onPressed,
            child: Text(label),
          )
        : FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
            onPressed: onPressed,
            icon: Icon(icon, size: 18),
            label: Text(label),
          );
    final download = button('Download', Icons.download_rounded, () => downloadUpdate(update));
    if (!self.canUpdate(update)) return download;
    return ListenableBuilder(
      listenable: self,
      builder: (context, _) => switch (self.state) {
        SelfUpdateDownloading(:final version, :final progress) when version == update.version => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox.square(
              dimension: 16,
              child: CircularProgressIndicator(strokeWidth: 2, value: progress, color: fg),
            ),
            const SizedBox(width: 8),
            Text(
              progress == null ? 'Downloading…' : 'Downloading… ${(progress * 100).floor()}%',
              style: TextStyle(color: fg),
            ),
            const SizedBox(width: 4),
            IconButton(
              key: const ValueKey('update-cancel'),
              tooltip: context.l.stopDownloading,
              visualDensity: VisualDensity.compact,
              onPressed: self.cancel,
              icon: Icon(Icons.close_rounded, size: 18, color: fg),
            ),
          ],
        ),
        SelfUpdateReady(:final version) when version == update.version && self.installs => Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            button(context.l.installUpdate, Icons.install_mobile_rounded, () => self.restart(quit: AppWindow.quit)),
            Text(context.l.needsUntrustedSoftwareAllowed, style: TextStyle(color: fg, fontSize: 12)),
          ],
        ),
        SelfUpdateReady(:final version) when version == update.version => button(
          context.l.restartToUpdate,
          Icons.restart_alt_rounded,
          () async {
            // Restarting leaves the call.
            if (VoiceScope.read(context)?.roomId != null &&
                !await confirmDanger(
                  context,
                  title: context.l.restartNow,
                  body: context.l.youllLeaveTheCallYoureIn,
                  action: context.l.restart,
                )) {
              return;
            }
            await self.restart(quit: AppWindow.quit);
          },
        ),
        SelfUpdateFailed(:final version, :final reason) when version == update.version => Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(context.l.couldntUpdate(reason), style: TextStyle(color: fg)),
            button(context.l.tryAgain, Icons.refresh_rounded, () => self.start(update)),
            download,
          ],
        ),
        _ => button('Update', Icons.system_update_alt_rounded, () => self.start(update)),
      },
    );
  }
}

/// Opens [update]'s release page, where its files are.
void downloadUpdate(Update update) => launchUrl(Uri.parse(update.page), mode: LaunchMode.externalApplication);

/// What's in [update], with a way to download it.
Future<void> showUpdateNotes(BuildContext context, Update update) => showDialog<void>(
  context: context,
  builder: (context) => SetupDialog(
    title: context.l.whatsNewIn(update.version),
    body: ReleaseNotes(update.notes),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.close)),
      // As About's: how far the download is, or Restart once it's ready,
      // so pressing it while reading doesn't fetch the update again.
      if (selfUpdate.canUpdate(update))
        UpdateAction(update: update)
      else
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
          onPressed: () {
            Navigator.pop(context);
            downloadUpdate(update);
          },
          child: Text(context.l.download),
        ),
    ],
  ),
);

/// Settings → About's last check, kept while About's closed: what it found
/// stays, and a check under way carries on and is shown on coming back.
class UpdateStatus extends ChangeNotifier {
  bool get checking => _checking;
  bool _checking = false;

  /// What the last check said, if one's been made.
  String? get status => _status;
  String? _status;

  /// The newer release it found.
  Update? get found => _found;
  Update? _found;

  Future<void> checkNow(UpdateCheck check) async {
    if (_checking) return;
    _checking = true;
    _status = null;
    notifyListeners();
    try {
      final current = await AppVersion.current();
      _found = await check.check(current, now: true);
      _status = _found == null ? words.youHaveTheLatestVersion : words.miscordIsOut(_found!.version);
    } catch (e) {
      _found = null;
      _status = words.couldntCheck(errorText(e));
    }
    _checking = false;
    notifyListeners();
  }

  /// The daily check found [update], for About to offer as well.
  void heard(Update? update) {
    if (_checking || update == null || _found?.version == update.version) return;
    _found = update;
    _status = words.miscordIsOut(update.version);
    notifyListeners();
  }

  /// Forgets it all, for tests.
  @visibleForTesting
  void clear() {
    _checking = false;
    _status = null;
    _found = null;
    notifyListeners();
  }
}

final updateStatus = UpdateStatus();

/// Settings → About's switch for the daily check, and a button to check now.
class UpdateSettings extends StatefulWidget {
  const UpdateSettings({super.key, this.check});

  /// For tests; otherwise one asking GitHub.
  final UpdateCheck? check;

  @override
  State<UpdateSettings> createState() => _UpdateSettingsState();
}

class _UpdateSettingsState extends State<UpdateSettings> {
  late final _check = widget.check ?? UpdateCheck();
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    UpdateCheck.enabled().then((on) {
      if (mounted) setState(() => _enabled = on);
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([updateStatus, selfUpdate]),
    builder: (context, _) => _build(context),
  );

  Widget _build(BuildContext context) {
    final c = context.colors;
    final enabled = _enabled;
    // Being put in place, or just tried, though About's been left since.
    final busy = switch (selfUpdate.state) {
      SelfUpdateIdle() => null,
      _ => selfUpdate.update,
    };
    final found = updateStatus.found ?? busy;
    final status = updateStatus.status ?? (found == null ? null : context.l.miscordIsOut(found.version));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: enabled ?? false,
          onChanged: enabled == null
              ? null
              : (on) {
                  setState(() => _enabled = on);
                  UpdateCheck.setEnabled(on);
                },
          title: Text(
            context.l.checkForUpdates,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(context.l.onceADayMiscordAsksGithub, style: TextStyle(color: c.textMuted, height: 1.3)),
        ),
        Row(
          children: [
            OutlinedButton(
              onPressed: updateStatus.checking ? null : () => updateStatus.checkNow(_check),
              child: Text(context.l.checkNow),
            ),
            const SizedBox(width: 12),
            if (updateStatus.checking)
              const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
            else if (status != null)
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(status, style: TextStyle(color: found == null ? c.textMuted : c.text)),
                    if (found case final update?) ...[
                      if (update.notes.trim().isNotEmpty)
                        TextButton(
                          style: TextButton.styleFrom(minimumSize: const Size(0, 36)),
                          onPressed: () => showUpdateNotes(context, update),
                          child: Text(context.l.whatsNew),
                        ),
                      UpdateAction(update: update),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
