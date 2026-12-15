/// Updating the AppImage in place: the new release's AppImage is
/// downloaded beside the one running, checked against the release's
/// SHA256SUMS, and renamed over it (the running copy keeps its own file
/// open, so nothing breaks); a restart then opens the new one. One still
/// named as the releases are (Miscord-0.20.0-x86_64.AppImage) takes the new
/// release's name, so the name says what it is; one named otherwise keeps
/// its name. Anywhere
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

class SelfUpdate extends ChangeNotifier {
  SelfUpdate({
    String? appImage,
    String? arch,
    Download? download,
    FetchText? fetch,
    this.restarter,
    Future<void> Function(String placed)? renamed,
  }) : appImage = appImage ?? (kIsWeb || inFlatpak ? null : Platform.environment['APPIMAGE']),
       arch = arch ?? _arch(),
       _download = download ?? _httpDownload,
       _fetch = fetch ?? _httpText,
       _renamed = renamed ?? _followRename;

  /// The AppImage running, or null when this isn't one.
  final String? appImage;

  /// `x86_64` or `aarch64`, as the release's files are named.
  final String? arch;

  final Download _download;
  final FetchText _fetch;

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
  bool canUpdate(Update update) => appImage != null && assetFor(update) != null;

  /// The release's AppImage for this machine.
  Uri? assetFor(Update update) => switch (update.assets['Miscord-${update.version}-$arch.AppImage']) {
    final url? => Uri.tryParse(url),
    null => null,
  };

  /// Downloads [update] and puts it in place of the AppImage running.
  Future<void> start(Update update) async {
    if (_state is SelfUpdateDownloading) return;
    final target = appImage;
    final url = assetFor(update);
    if (target == null || url == null) return;
    final name = 'Miscord-${update.version}-$arch.AppImage';
    _update = update;
    _to = SelfUpdateDownloading(update.version, null);
    // Over the file itself, not a link to it.
    final real = await File(target).resolveSymbolicLinks().catchError((Object _) => target);
    final part = File('${File(real).parent.path}/.$name.part');
    final cancel = _cancel = DownloadCancel();
    try {
      final sums = switch (update.assets['SHA256SUMS']) {
        final u? => await _fetch(Uri.parse(u)),
        null => throw const _Unverifiable(),
      };
      final expected = expectedSum(sums, name);
      if (expected == null) throw const _Unverifiable();
      if (cancel.cancelled) throw const DownloadCancelled();
      final sink = FileDownload(part);
      var last = -1.0;
      try {
        await _download(url, sink, (got, total) {
          final p = total == null || total == 0 ? null : got / total;
          // A notification a percent, not a chunk.
          if (p != null && p - last < 0.01 && p < 1) return;
          last = p ?? last;
          _to = SelfUpdateDownloading(update.version, p);
        }, cancel);
      } finally {
        await sink.close();
      }
      _cancel = null;
      final got = (await sha256.bind(part.openRead()).first).toString();
      if (got != expected) throw const _Corrupt();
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
        _Corrupt() => 'the download didn\'t match its checksum',
        FileSystemException(:final osError?) when osError.errorCode == 13 => words.miscordsFolderCantBeWrittenTo,
        _ => 'the download failed',
      });
    }
  }

  /// Opens the new AppImage once this one has quit, then quits.
  Future<void> restart({required Future<void> Function() quit}) async {
    final target = _placed ?? appImage;
    if (target == null || _state is! SelfUpdateReady) return;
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
  if (!RegExp(r'^Miscord-[0-9][0-9A-Za-z.+-]*-(?:x86_64|aarch64)\.AppImage$').hasMatch(own)) return running;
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

class _Corrupt implements Exception {
  const _Corrupt();
}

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
