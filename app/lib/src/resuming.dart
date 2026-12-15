/// Downloads the app fetches itself (an update, emoji, a picture from the
/// web) that never hang: a connection has a while to open, an answer may go
/// quiet only so long, and one that stalls or breaks off asks again for
/// just the rest, a few times, waiting a little longer each time.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'proxy.dart';

/// Where a download's bytes go.
abstract interface class DownloadSink {
  /// How much it holds: where a fresh try picks up.
  int get length;

  void add(List<int> bytes);

  /// Empties it, when a server hands all of it over again.
  Future<void> restart();
}

/// Kept in memory.
class MemoryDownload implements DownloadSink {
  final _bytes = BytesBuilder(copy: false);

  @override
  int get length => _bytes.length;

  @override
  void add(List<int> bytes) => _bytes.add(bytes);

  @override
  Future<void> restart() async => _bytes.clear();

  Uint8List takeBytes() => _bytes.takeBytes();
}

/// Written to [file], from empty.
class FileDownload implements DownloadSink {
  FileDownload(this.file) : _sink = file.openWrite();

  final File file;
  IOSink _sink;
  int _length = 0;

  @override
  int get length => _length;

  @override
  void add(List<int> bytes) {
    _sink.add(bytes);
    _length += bytes.length;
  }

  @override
  Future<void> restart() async {
    await _sink.close();
    _sink = file.openWrite();
    _length = 0;
  }

  Future<void> close() => _sink.close();
}

/// Lets a download be stopped part way.
class DownloadCancel {
  bool get cancelled => _cancelled;
  bool _cancelled = false;
  HttpClient? _client;

  void cancel() {
    _cancelled = true;
    _client?.close(force: true);
  }
}

/// Thrown by [downloadResuming] once it's been cancelled.
class DownloadCancelled implements Exception {
  const DownloadCancelled();

  @override
  String toString() => 'cancelled';
}

/// A download that came to more than it may.
class DownloadTooBig implements Exception {
  const DownloadTooBig();

  @override
  String toString() => 'too big';
}

/// The waits before each fresh try of a download that broke off.
const resumeAfter = [Duration(seconds: 1), Duration(seconds: 3), Duration(seconds: 8)];

/// Downloads [url] into [sink], telling [progress] how far it's got (out of
/// the whole, when known). A try that got further earns the full count of
/// tries again; an answer that says it's missing or refused isn't asked
/// again.
Future<void> downloadResuming(
  Uri url,
  DownloadSink sink, {
  void Function(int got, int? total)? progress,
  String userAgent = 'Miscord',
  int? limit,
  DownloadCancel? cancel,
  Duration silence = const Duration(seconds: 30),
  List<Duration> waits = resumeAfter,
  HttpClient Function()? newClient,
}) async {
  int? total;
  var tries = 0;
  while (true) {
    if (cancel?.cancelled ?? false) throw const DownloadCancelled();
    final before = sink.length;
    final client = (newClient ?? HttpClient.new)()
      ..userAgent = userAgent
      ..connectionTimeout = proxyInUse.on ? const Duration(seconds: 45) : const Duration(seconds: 15);
    cancel?._client = client;
    Object problem;
    try {
      final request = await client.getUrl(url);
      if (before > 0) request.headers.set(HttpHeaders.rangeHeader, 'bytes=$before-');
      final response = await request.close().timeout(silence);
      final status = response.statusCode;
      if (status >= 400 && status < 500) {
        throw HttpException('HTTP $status', uri: url);
      }
      if (status != HttpStatus.ok && status != HttpStatus.partialContent) {
        problem = HttpException('HTTP $status', uri: url);
        unawaited(response.drain<void>().catchError((_) {}));
      } else {
        if (status == HttpStatus.partialContent) {
          // "bytes 100-199/200": the whole is after the slash.
          final range = response.headers.value(HttpHeaders.contentRangeHeader);
          total ??= int.tryParse(range?.split('/').last ?? '');
        } else {
          // All of it again: what came before goes.
          if (sink.length > 0) await sink.restart();
          if (response.contentLength >= 0) total = response.contentLength;
        }
        if (limit != null && (total ?? 0) > limit) throw const DownloadTooBig();
        await for (final chunk in response.timeout(silence)) {
          sink.add(chunk);
          if (limit != null && sink.length > limit) throw const DownloadTooBig();
          progress?.call(sink.length, total);
        }
        if (total == null || sink.length >= total) return;
        problem = HttpException('it ended early', uri: url);
      }
    } on HttpException catch (e) {
      if (cancel?.cancelled ?? false) throw const DownloadCancelled();
      if (e.message.startsWith('HTTP 4')) rethrow;
      problem = e;
    } on DownloadTooBig {
      rethrow;
    } catch (e) {
      if (cancel?.cancelled ?? false) throw const DownloadCancelled();
      problem = e;
    } finally {
      client.close(force: true);
    }
    if (sink.length > before) tries = 0;
    if (tries >= waits.length) throw problem;
    debugPrint('download of $url broke off at ${sink.length} ($problem); trying again in ${waits[tries]}');
    await Future<void>.delayed(waits[tries]);
    tries++;
  }
}
