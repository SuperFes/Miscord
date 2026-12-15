import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/resuming.dart';

const _body = '0123456789abcdefghijklmnopqrstuvwxyz';

/// Serves [_body], each request by the next of [answers]: how much to send
/// before stalling, and whether a Range is honoured. What each asked for
/// goes in the list returned.
Future<(ServerSocket, List<String>)> _serve(List<(int, bool)> answers) async {
  final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final asked = <String>[];
  var i = 0;
  server.listen((socket) {
    final (send, ranges) = i < answers.length ? answers[i] : (_body.length, true);
    i++;
    var head = '';
    late final StreamSubscription<List<int>> reading;
    reading = socket.listen((data) {
      head += String.fromCharCodes(data);
      if (!head.contains('\r\n\r\n')) return;
      reading.onData(null);
      final lines = head.toLowerCase().split('\r\n');
      final path = lines.first.split(' ')[1];
      final range = lines.where((l) => l.startsWith('range: bytes=')).firstOrNull;
      final from = range == null ? null : int.parse(range.substring('range: bytes='.length).replaceAll('-', ''));
      asked.add(from == null ? 'whole' : 'from $from');
      if (path == '/missing') {
        socket.write('HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n');
        return;
      }
      var start = 0;
      if (from != null && ranges) {
        start = from;
        socket.write(
          'HTTP/1.1 206 Partial Content\r\nContent-Range: bytes $from-${_body.length - 1}/${_body.length}\r\n'
          'Content-Length: ${_body.length - start}\r\n\r\n',
        );
      } else {
        socket.write('HTTP/1.1 200 OK\r\nContent-Length: ${_body.length}\r\n\r\n');
      }
      final end = (start + send).clamp(0, _body.length);
      socket.write(_body.substring(start, end));
      // Short of the whole, it stalls with the connection open until given up on.
    });
  });
  return (server, asked);
}

void main() {
  const quick = Duration(milliseconds: 300);
  const noWait = [Duration.zero, Duration.zero, Duration.zero];

  test('a stalled download carries on where it stopped', () async {
    final (server, asked) = await _serve([(10, true), (10, true)]);
    addTearDown(server.close);
    final sink = MemoryDownload();
    final seen = <(int, int?)>[];
    await downloadResuming(
      Uri.parse('http://127.0.0.1:${server.port}/file'),
      sink,
      silence: quick,
      waits: noWait,
      progress: (got, total) => seen.add((got, total)),
    );
    expect(String.fromCharCodes(sink.takeBytes()), _body);
    expect(asked, ['whole', 'from 10', 'from 20']);
    expect(seen.last, (_body.length, _body.length));
  });

  test('a server that won\'t give part starts over', () async {
    final (server, asked) = await _serve([(10, false), (100, false)]);
    addTearDown(server.close);
    final sink = MemoryDownload();
    await downloadResuming(Uri.parse('http://127.0.0.1:${server.port}/file'), sink, silence: quick, waits: noWait);
    expect(String.fromCharCodes(sink.takeBytes()), _body);
    expect(asked, ['whole', 'from 10']);
  });

  test('it gives up after its tries, and a missing file isn\'t asked again', () async {
    final (server, asked) = await _serve([(0, true), (0, true), (0, true), (0, true), (0, true)]);
    addTearDown(server.close);
    await expectLater(
      downloadResuming(
        Uri.parse('http://127.0.0.1:${server.port}/file'),
        MemoryDownload(),
        silence: quick,
        waits: noWait,
      ),
      throwsA(isA<TimeoutException>()),
    );
    expect(asked, hasLength(4));
    asked.clear();
    await expectLater(
      downloadResuming(Uri.parse('http://127.0.0.1:${server.port}/missing'), MemoryDownload(), waits: noWait),
      throwsA(isA<HttpException>()),
    );
    expect(asked, hasLength(1));
  });

  test('a cancelled download stops', () async {
    final (server, _) = await _serve([(10, true)]);
    addTearDown(server.close);
    final cancel = DownloadCancel();
    final done = downloadResuming(
      Uri.parse('http://127.0.0.1:${server.port}/file'),
      MemoryDownload(),
      cancel: cancel,
      progress: (got, _) => cancel.cancel(),
    );
    await expectLater(done, throwsA(isA<DownloadCancelled>()));
  });

  test('one bigger than it may be is refused', () async {
    final (server, _) = await _serve([]);
    addTearDown(server.close);
    await expectLater(
      downloadResuming(Uri.parse('http://127.0.0.1:${server.port}/file'), MemoryDownload(), limit: 10),
      throwsA(isA<DownloadTooBig>()),
    );
  });
}
