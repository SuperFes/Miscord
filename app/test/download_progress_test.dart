import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/media.dart';
import 'package:miscord/src/rust/api/types.dart' show CodeCard, LinkPreview, PostCard, StreamSource;

/// Reports progress when told to, and finishes when told to.
class _SlowMedia implements MediaLoader {
  void Function(int, int?)? report;
  final done = Completer<void>();

  @override
  Future<void> save(String sourceJson, String path, {void Function(int, int?)? onProgress}) {
    report = onProgress;
    return done.future;
  }

  @override
  Future<Uint8List> thumbnail(String mxc, int size, {bool animated = false}) => throw UnimplementedError();

  @override
  Future<Uint8List> attachment(String sourceJson, int? maxSize) => throw UnimplementedError();

  @override
  Future<LinkPreview?> linkPreview(String url) async => null;

  @override
  Future<CodeCard?> codeCard(String url) async => null;

  @override
  Future<PostCard?> postCard(String url) async => null;

  @override
  Future<StreamSource?> stream(String sourceJson) async => null;
}

void main() {
  test('a download says how far it has got, then that it has finished', () async {
    final media = _SlowMedia();
    final cache = MediaCache(media);
    final state = cache.download('"mxc://example.org/big"');
    expect(state.value, isNull);
    final saving = cache.saveTo('"mxc://example.org/big"', '/tmp/unused');
    expect(state.value?.fraction, isNull, reason: 'started, size not known yet');
    media.report!(250, 1000);
    expect(state.value?.fraction, 0.25);
    media.report!(1000, null);
    expect(state.value, isNotNull);
    expect(state.value!.fraction, isNull, reason: 'no total: it spins');
    media.done.complete();
    await saving;
    expect(state.value, isNull);
  });
}
