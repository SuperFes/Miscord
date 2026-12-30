/// Updating in place. Nothing is put in place unless the release's
/// SHA256SUMS carries Miscord's own signature (SHA256SUMS.sig, made by the
/// release workflow) and the download matches it.
///
/// On Windows, installed by the installer: the new
/// release's installer is downloaded, checked against SHA256SUMS, and run
/// quietly on restart, which closes Miscord, puts the new one in place and
/// opens it (windows/installer/miscord.iss).
///
/// The AppImage: the new release's AppImage is
/// downloaded beside the one running (by its changed pieces where the
/// release has a `.zsync` for it, the running one giving the rest; whole
/// if that fails), checked against the release's
/// SHA256SUMS, and renamed over it (the running copy keeps its own file
/// open, so nothing breaks); a restart then opens the new one. One still
/// named as the releases are (Miscord-0.20.0-x86_64.AppImage) takes the new
/// release's name, so the name says what it is; one named otherwise keeps
/// its name.
///
/// On Sailfish OS: the new release's RPM is downloaded to Downloads,
/// checked the same way, and handed to Sailfish's installer, which asks
/// first and needs untrusted software allowed (Settings → Untrusted
/// software); installing it closes Miscord (the RPM's %post). Anywhere
/// that can't be done (a folder we can't write to, say), the release page
/// opens instead, as before.
library;

import 'dart:async';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'appimage_entry.dart';
import 'flatpak.dart';
import 'resuming.dart';
import 'rust/api/self_update.dart' as bridge;
import 'sailfish.dart';
import 'updates.dart';
import 'l10n.dart';

/// Where an in-place update has got to.
sealed class SelfUpdateState {
  const SelfUpdateState();
}

class SelfUpdateIdle extends SelfUpdateState {
  const SelfUpdateIdle();
}

class SelfUpdateDownloading extends SelfUpdateState {
  const SelfUpdateDownloading(this.version, this.progress);

  final String version;

  /// From 0 to 1, or null while the size isn't known.
  final double? progress;
}

/// Downloaded and in place: a restart opens it.
class SelfUpdateReady extends SelfUpdateState {
  const SelfUpdateReady(this.version);

  final String version;
}

class SelfUpdateFailed extends SelfUpdateState {
  const SelfUpdateFailed(this.version, this.reason);

  final String version;
  final String reason;
}

/// Downloads [url] into [sink], telling [progress] how far it's got (out of
/// the length, when known); [cancel] stops it.
typedef Download = Future<void> Function(
  Uri url,
  DownloadSink sink,
  void Function(int got, int? total) progress,
  DownloadCancel cancel,
);

/// Fetches a small text file (SHA256SUMS).
typedef FetchText = Future<String> Function(Uri url);

/// Whether [signature] is Miscord's own over [sums].
typedef Signed = bool Function(String sums, String signature);

/// Writes the file the `.zsync` at [control] describes to [out], from
/// [seed] and the pieces it lacks, telling [progress] how far it's got;
/// throws if it can't, [DownloadCancelled] once [cancel] stops it.
typedef Pieces = Future<void> Function(
  Uri control,
  String seed,
  String out,
  void Function(int got, int? total) progress,
  DownloadCancel cancel,
);

class SelfUpdate extends ChangeNotifier {
  SelfUpdate({
    String? appImage,
    String? windowsApp,
    String? arch,
    Download? download,
    FetchText? fetch,
    Pieces? pieces,
    Signed? signed,
    this.restarter,
    this.installer,
    Future<void> Function(String placed)? renamed,
    String? sailfishDownloads,
  }) : appImage = appImage ?? (kIsWeb || inFlatpak ? null : Platform.environment['APPIMAGE']),
       sailfishDownloads = sailfishDownloads ?? (isSailfish ? '${Platform.environment['HOME']}/Downloads' : null),
       windowsApp = windowsApp ?? _installedWindows(),
       arch = arch ?? _arch(),
       _download = download ?? _httpDownload,
       _fetch = fetch ?? _httpText,
       _pieces = pieces ?? _rustPieces,
       _signed = signed ?? ((sums, signature) => bridge.releaseSigned(sums: sums, signature: signature)),
       _renamed = renamed ?? _followRename;

  /// The AppImage running, or null when this isn't one.
  final String? appImage;

  /// Where Miscord is installed on Windows, by the installer; null for the
  /// zip, or anywhere else.
  final String? windowsApp;

  /// Runs the downloaded installer quietly, to reopen Miscord when it's
  /// done; tests give their own.
  final Future<void> Function(String installer)? installer;

  /// On Sailfish OS, where its RPM is downloaded to; null elsewhere.
  final String? sailfishDownloads;

  /// `x86_64` or `aarch64`, as the release's files are named.
  final String? arch;

  final Download _download;
  final FetchText _fetch;
  final Pieces _pieces;
  final Signed _signed;

  /// Told where the new AppImage went when it took a new name, for the
  /// menu entry and starting at login to follow it.
  final Future<void> Function(String placed) _renamed;

  /// Opens the new AppImage once this one has gone; tests give their own.
  final Future<void> Function(String appImage)? restarter;

  /// Where the new AppImage was put: the running one's file, or beside it
  /// under the new release's name.
  String? _placed;

  /// Stops the download under way.
  DownloadCancel? _cancel;

  SelfUpdateState _state = const SelfUpdateIdle();
  SelfUpdateState get state => _state;

  /// The release being put in place, or last tried: for a screen opened
  /// meanwhile to show how it's going.
  Update? get update => _update;
  Update? _update;

  set _to(SelfUpdateState state) {
    _state = state;
    notifyListeners();
  }

  /// Whether [update] can be put in place here, rather than downloaded by
  /// hand: we're an AppImage, and the release has one for this machine.
  bool canUpdate(Update update) =>
      (appImage != null || windowsApp != null || sailfishDownloads != null) && assetFor(update) != null;

  /// Whether the update is installed by Sailfish's installer, rather than
  /// by restarting.
  bool get installs => sailfishDownloads != null;

  /// The release's file that puts it in place: its installer on Windows,
  /// otherwise its AppImage for this machine.
  String _fileFor(Update update) => switch ((windowsApp, sailfishDownloads)) {
    (_?, _) => 'Miscord-${update.version}-windows-x64-setup.exe',
    (_, _?) => 'Miscord-${update.version}-sailfish-aarch64.rpm',
    _ => 'Miscord-${update.version}-$arch${kProfileMode ? '-profile' : ''}.AppImage',
  };

  Uri? assetFor(Update update) => switch (update.assets[_fileFor(update)]) {
    final url? => Uri.tryParse(url),
    null => null,
  };

  /// Downloads [update] and puts it in place of the AppImage running.
  Future<void> start(Update update) async {
    if (_state is SelfUpdateDownloading) return;
    // Already downloaded and checked: there's nothing to fetch again.
    if (_state case SelfUpdateReady(:final version) when version == update.version) return;
    final windows = windowsApp != null;
    final rpm = sailfishDownloads;
    final target = appImage ?? windowsApp ?? rpm;
    final url = assetFor(update);
    if (target == null || url == null) return;
    final name = _fileFor(update);
    _update = update;
    _to = SelfUpdateDownloading(update.version, null);
    // Over the file itself, not a link to it; an installer goes with the
    // system's temporary files.
    final real = windows || rpm != null
        ? target
        : await File(target).resolveSymbolicLinks().catchError((Object _) => target);
    final part = File(switch ((windows, rpm)) {
      (true, _) => '${Directory.systemTemp.path}${Platform.pathSeparator}$name.part',
      (_, final dir?) => '$dir/.$name.part',
      _ => '${File(real).parent.path}/.$name.part',
    });
    final cancel = _cancel = DownloadCancel();
    try {
      if (rpm != null) await Directory(rpm).create(recursive: true);
      final sums = switch (update.assets['SHA256SUMS']) {
        final u? => await _fetch(Uri.parse(u)),
        null => throw const _Unverifiable(),
      };
      final signature = switch (update.assets['SHA256SUMS.sig']) {
        final u? => await _fetch(Uri.parse(u)),
        null => throw const _Unsigned(),
      };
      if (!_signed(sums, signature)) throw const _Unsigned();
      final expected = expectedSum(sums, name);
      if (expected == null) throw const _Unverifiable();
      if (cancel.cancelled) throw const DownloadCancelled();
      var last = -1.0;
      void progress(int got, int? total) {
        final p = total == null || total == 0 ? null : got / total;
        // A notification a percent, not a chunk.
        if (p != null && p - last < 0.01 && p < 1) return;
        last = p ?? last;
        _to = SelfUpdateDownloading(update.version, p);
      }

      // By its pieces, where the release has a list of them: only what
      // changed since this one is downloaded. Whole if that fails.
      var whole = true;
      final control = windows || rpm != null ? null : update.assets['$name.zsync'];
      if (control != null) {
        try {
          await _pieces(Uri.parse(control), real, part.path, progress, cancel);
          whole = false;
        } on DownloadCancelled {
          rethrow;
        } catch (e) {
          debugPrint('self update: by pieces failed, downloading it whole: $e');
          last = -1;
          _to = SelfUpdateDownloading(update.version, null);
          try {
            if (await part.exists()) await part.delete();
          } catch (_) {}
        }
      }
      if (whole) {
        final sink = FileDownload(part);
        try {
          await _download(url, sink, progress, cancel);
        } finally {
          await sink.close();
        }
      }
      _cancel = null;
      final got = (await sha256.bind(part.openRead()).first).toString();
      if (got != expected) throw const _Corrupt();
      if (windows || rpm != null) {
        // Under its own name: on Sailfish, hidden while it downloaded.
        final setup = rpm != null ? '$rpm/$name' : part.path.substring(0, part.path.length - '.part'.length);
        await part.rename(setup);
        _placed = setup;
        _to = SelfUpdateReady(update.version);
        return;
      }
      // Runnable, as the one it replaces is.
      final chmod = await Process.run('chmod', ['755', part.path]);
      if (chmod.exitCode != 0) throw FileSystemException('chmod failed', part.path);
      final placed = placeFor(real, name);
      await part.rename(placed);
      if (placed != real) {
        // The old one goes: the running copy keeps its open file.
        try {
          await File(real).delete();
        } catch (e) {
          debugPrint('self update: the old AppImage stays: $e');
        }
        await _renamed(placed);
      }
      _placed = placed;
      _to = SelfUpdateReady(update.version);
    } catch (e) {
      debugPrint('self update: $e');
      try {
        if (await part.exists()) await part.delete();
      } catch (_) {}
      _cancel = null;
      if (e is DownloadCancelled) {
        _to = const SelfUpdateIdle();
        return;
      }
      _to = SelfUpdateFailed(update.version, switch (e) {
        _Unverifiable() => 'the release has no checksum to check it against',
        _Unsigned() => 'the release isn\'t signed as Miscord\'s releases are',
        _Corrupt() => 'the download didn\'t match its checksum',
        FileSystemException(:final osError?) when osError.errorCode == 13 => words.miscordsFolderCantBeWrittenTo,
        _ => 'the download failed',
      });
    }
  }

  /// Opens the new AppImage once this one has quit, or runs the new
  /// installer, which reopens Miscord; then quits.
  Future<void> restart({required Future<void> Function() quit}) async {
    if (_state is! SelfUpdateReady) return;
    // Sailfish's installer asks, installs, and its %post closes us.
    if (sailfishDownloads != null) {
      final rpm = _placed;
      if (rpm != null) await (installer ?? _openRpm)(rpm);
      return;
    }
    if (windowsApp != null) {
      final setup = _placed;
      if (setup == null) return;
      await (installer ?? _install)(setup);
      await quit();
      return;
    }
    final target = _placed ?? appImage;
    if (target == null) return;
    await (restarter ?? _relaunch)(target);
    await quit();
  }

  /// Back to how it was, after a failure.
  void reset() => _to = const SelfUpdateIdle();

  /// Stops the download under way; what came so far goes.
  void cancel() => _cancel?.cancel();
}

/// The app's.
final selfUpdate = SelfUpdate();

/// The menu entry and starting at login pointed at the AppImage's new name
/// now, so quitting rather than restarting doesn't leave them at a file
/// that's gone.
Future<void> _followRename(String placed) =>
    AppImageEntry(environment: {...Platform.environment, 'APPIMAGE': placed}).refresh();

/// Where the new AppImage [name] goes, in place of [running]: beside it
/// under [name] when [running] is named as a release's AppImage, otherwise
/// [running]'s own file.
@visibleForTesting
String placeFor(String running, String name) {
  final slash = running.lastIndexOf('/');
  final own = running.substring(slash + 1);
  final release = RegExp(r'^Miscord-[0-9][0-9A-Za-z.+-]*-(?:x86_64|aarch64)(?:-profile)?\.AppImage$');
  if (!release.hasMatch(own)) return running;
  return '${running.substring(0, slash + 1)}$name';
}

/// [name]'s SHA-256 in a `sha256sum` listing.
@visibleForTesting
String? expectedSum(String sums, String name) {
  for (final line in sums.split('\n')) {
    final parts = line.trim().split(RegExp(r'\s+\*?'));
    if (parts.length == 2 && parts[1] == name) return parts[0].toLowerCase();
  }
  return null;
}

class _Unverifiable implements Exception {
  const _Unverifiable();
}

/// No SHA256SUMS.sig, or not Miscord's signature.
class _Unsigned implements Exception {
  const _Unsigned();
}

class _Corrupt implements Exception {
  const _Corrupt();
}

/// The folder Miscord was installed to by the installer, which leaves its
/// uninstaller there; null for the zip, or on other systems.
String? _installedWindows() {
  if (kIsWeb || !Platform.isWindows) return null;
  final dir = File(Platform.resolvedExecutable).parent.path;
  return File('$dir\\unins000.exe').existsSync() ? dir : null;
}

/// Runs [setup] quietly: it closes Miscord, puts the new one in place and
/// opens it again.
Future<void> _install(String setup) async {
  await Process.start(setup, [
    '/VERYSILENT',
    '/SUPPRESSMSGBOXES',
    '/NORESTART',
    '/CLOSEAPPLICATIONS',
    '/RELAUNCH=1',
  ], mode: ProcessStartMode.detached);
}

/// Hands [rpm] to Sailfish's installer, as opening it from Downloads does.
Future<void> _openRpm(String rpm) => sailfishChannel.invokeMethod<bool>('openUrl', Uri.file(rpm).toString());

String? _arch() => switch (Abi.current()) {
  Abi.linuxX64 => 'x86_64',
  Abi.linuxArm64 => 'aarch64',
  _ => null,
};

/// The environment for the new AppImage: ours, less what the old one's
/// launcher set to point inside itself, which is gone once it quits.
@visibleForTesting
Map<String, String> cleanEnvironment(Map<String, String> env) {
  final appDir = env['APPDIR'];
  const own = {'APPDIR', 'APPIMAGE', 'ARGV0', 'OWD'};
  final out = <String, String>{};
  for (final MapEntry(:key, :value) in env.entries) {
    if (own.contains(key)) continue;
    if (appDir != null && appDir.isNotEmpty && value.contains(appDir)) {
      final kept = value.split(':').where((p) => p.isNotEmpty && !p.startsWith(appDir)).join(':');
      if (kept.isNotEmpty) out[key] = kept;
      continue;
    }
    out[key] = value;
  }
  return out;
}

/// Starts a shell that waits for this process to end (one Miscord at a
/// time: started sooner, the new one would hand over to us and close),
/// then opens [appImage].
Future<void> _relaunch(String appImage) async {
  await Process.start(
    '/bin/sh',
    [
      '-c',
      // Half a minute at most, then it opens regardless.
      r'i=0; while kill -0 "$1" 2>/dev/null && [ $i -lt 150 ]; do sleep 0.2; i=$((i+1)); done; exec "$0"',
      appImage,
      '$pid',
    ],
    environment: cleanEnvironment(Platform.environment),
    includeParentEnvironment: false,
    mode: ProcessStartMode.detached,
  );
}

Future<void> _httpDownload(
  Uri url,
  DownloadSink sink,
  void Function(int got, int? total) progress,
  DownloadCancel cancel,
) => downloadResuming(url, sink, progress: progress, cancel: cancel, userAgent: words.miscordUpdate);

/// [Pieces] by the Rust core (zsync.rs).
Future<void> _rustPieces(
  Uri control,
  String seed,
  String out,
  void Function(int got, int? total) progress,
  DownloadCancel cancel,
) async {
  await for (final event in bridge.updateByPieces(controlUrl: control.toString(), seed: seed, out: out)) {
    switch (event) {
      case bridge.PieceUpdate_Progress(:final got, :final total):
        if (cancel.cancelled) {
          bridge.stopUpdateByPieces();
        } else {
          progress(got, total);
        }
      case bridge.PieceUpdate_Done(:final fetched, :final length):
        debugPrint('self update: ${fetched >> 20} of ${length >> 20} MB downloaded, the rest from this one');
        return;
      case bridge.PieceUpdate_Failed(:final reason):
        if (cancel.cancelled) throw const DownloadCancelled();
        throw Exception(reason);
    }
  }
  throw Exception('the update by pieces ended early');
}

Future<String> _httpText(Uri url) async {
  final client = HttpClient()..userAgent = words.miscordUpdate;
  try {
    final request = await client.getUrl(url);
    final response = await request.close().timeout(const Duration(seconds: 20));
    final body = await response.transform(const SystemEncoding().decoder).join();
    if (response.statusCode != 200) throw HttpException('GitHub said ${response.statusCode}', uri: url);
    return body;
  } finally {
    client.close();
  }
}
