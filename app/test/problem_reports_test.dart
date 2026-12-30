import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/about.dart';
import 'package:miscord/src/problem_reports.dart';

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('problems'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('who and what go; where it went wrong stays', () {
    final said = scrub(
      'couldn\'t send "see you at eight" to !abc:matrix.org for @kai:example.org '
      '(\$Xy7_long_event_id_here_1234) via https://matrix.example.org/_matrix/x '
      'from 192.168.1.20, token syt_bG9uZ3Rva2VuYmFzZTY0YmxhaGJsYWhibGFo, '
      'at package:miscord/src/timeline/composer.dart:120, mxc://example.org/abc',
    );
    for (final gone in ['see you', 'abc:', 'kai', 'matrix.org', 'example.org', '192.168', 'syt_', 'Xy7']) {
      expect(said, isNot(contains(gone)));
    }
    expect(said, contains('couldn\'t send'));
    expect(said, contains('package:miscord/src/timeline/composer.dart:120'));
  });

  test('an error is kept scrubbed, once a minute, then deleted on asking', () async {
    File('${dir.path}/miscord.log').writeAsStringSync(
      '2026-12-15 INFO miscord: fine\n2026-12-15 WARN miscord_core: sync with @me:example.org stalled\n',
    );
    final reports = ProblemReports(logPath: () => '${dir.path}/miscord.log');
    await reports.keep(StateError('no room !abc:example.org'), StackTrace.current);
    await reports.keep(StateError('no room !abc:example.org'), StackTrace.current);
    await reports.keep(const SocketException('offline'), null);
    final pending = await reports.pending();
    expect(pending, hasLength(1), reason: 'the same again soon after, and the network, aren\'t kept');
    expect(pending.single.message, 'StateError: Bad state: no room <room>');
    expect(await reports.logTail(), '2026-12-15 WARN miscord_core: sync with <user> stalled');
    await reports.discard(pending.single.id);
    expect(await reports.pending(), isEmpty);
  });

  test('a report names the version it happened in, not the one sending it', () async {
    AppVersion.debugCurrent = const AppVersion(version: '0.50.0', build: '139', platform: 'Linux');
    addTearDown(() => AppVersion.debugCurrent = null);
    final reports = ProblemReports(logPath: () => '${dir.path}/miscord.log');
    await reports.keep(StateError('broke'), null);
    final kept = (await reports.pending()).single;
    expect(kept.version, contains('0.50.0'));
    final text = reportText(kept, version: 'Miscord 0.51.0 (build 140) · Linux');
    expect(text.split('\n').first, 'StateError: Bad state: broke', reason: 'what went wrong names it');
    expect(text.split('\n')[2], kept.version);
    final older = ProblemReport(id: 'x', at: 0, kind: 'core', message: 'm');
    expect(reportText(older, version: 'Miscord 0.51.0').split('\n')[2], startsWith('Miscord 0.51.0 (sent from'));
  });

  test('one problem is grouped as one, whatever the version, time, line or count', () {
    const a = ProblemReport(
      id: 'a',
      at: 1,
      kind: 'app',
      message: 'RangeError: index 3 out of 2',
      stack: '#0 List.[] (dart:core)\n#1 Thing.build (package:miscord/src/thing.dart:120)',
      version: 'Miscord 0.50.0',
    );
    const b = ProblemReport(
      id: 'b',
      at: 2,
      kind: 'app',
      message: 'RangeError: index 7 out of 5',
      stack: '#0 List.[] (dart:core)\n#1 Thing.build (package:miscord/src/thing.dart:131)',
      version: 'Miscord 0.51.0',
    );
    const c = ProblemReport(id: 'c', at: 3, kind: 'app', message: 'StateError: no', version: 'Miscord 0.51.0');
    expect(problemFingerprint(a), problemFingerprint(b));
    expect(problemFingerprint(a), isNot(problemFingerprint(c)));
    expect(problemFingerprint(a).last, contains('package:miscord/src/thing.dart'));
  });

  test('a GitHub issue has the report in it', () {
    final url = githubIssue('it broke');
    expect(url.queryParameters['body'], '```\nit broke\n```');
    expect(url.path, '/SuperFes/Miscord/issues/new');

    // A log, whose spaces and punctuation grow threefold in an address.
    final log = List.generate(400, (i) => '2026-12-26T20:44:19Z INFO miscord: line $i [done] (ok)').join('\n');
    final long = githubIssue(log);
    expect(long.toString().length, lessThanOrEqualTo(githubIssueMax));
    expect(long.toString().length, greaterThan(githubIssueMax * 0.8), reason: 'as much as fits');
    expect(long.queryParameters['body'], startsWith('```\n2026-12-26T20:44:19Z INFO miscord: line 0 '));
    expect(long.queryParameters['body'], endsWith('\n…\n```'));
  });

  test('sent to the collector as a Sentry event', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final got = <(String, String?, String)>[];
    server.listen((request) async {
      got.add((request.uri.path, request.headers.value('X-Sentry-Auth'), await utf8.decodeStream(request)));
      request.response.statusCode = 200;
      await request.response.close();
    });
    final sent = await sendToCollector(
      'it broke',
      version: 'Miscord 0.33.0',
      dsn: 'http://key123@127.0.0.1:${server.port}/7',
      fingerprint: ['problem', 'core', 'it broke', ''],
      kind: 'core',
    );
    expect(sent, isTrue);
    expect(got.single.$1, '/api/7/envelope/');
    expect(got.single.$2, contains('sentry_key=key123'));
    final lines = got.single.$3.split('\n');
    expect(jsonDecode(lines[2])['message']['formatted'], 'it broke');
    expect(jsonDecode(lines[2])['fingerprint'], ['problem', 'core', 'it broke', '']);
    expect(jsonDecode(lines[2])['tags'], {'kind': 'core'});
    expect(
      await sendToCollector('x', version: 'v', dsn: ''),
      isFalse,
      reason: 'no collector, nothing sent',
    );
  });
  test('a long log keeps its start and its latest in the message, and goes whole beside it', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final got = <String>[];
    server.listen((request) async {
      got.add(await utf8.decodeStream(request));
      request.response.statusCode = 200;
      await request.response.close();
    });
    final log = [
      'Log from Troubleshooting: screen frozen',
      'Miscord 0.48.0',
      for (var i = 0; i < 2000; i++) 'line $i',
      'camera froze',
    ].join('\n');
    expect(log.length, greaterThan(collectorMessageMax));
    await sendToCollector(log, version: 'v', dsn: 'http://k@127.0.0.1:${server.port}/7', log: true);
    final event = jsonDecode(got.single.split('\n')[2]) as Map<String, dynamic>;
    final message = event['message']['formatted'] as String;
    expect(message.length, lessThanOrEqualTo(collectorMessageMax), reason: 'GlitchTip cuts off the rest');
    expect(message, startsWith('Log from Troubleshooting: screen frozen\nMiscord 0.48.0'));
    expect(message, endsWith('camera froze'), reason: 'the latest is what happened');
    expect(event['extra']['whole'], log);
    expect(collectorMessage('short'), 'short');
  });

  test('the same log line over and over is kept once, with how often', () {
    const e = 'ERROR matrix_sdk::http_client: Error while sending request: 404';
    expect(
      collapseRepeats([
        '2026-12-18T18:49:58.1Z WARN first',
        '2026-12-18T18:49:58.2Z $e',
        '2026-12-18T18:49:58.3Z $e',
        '2026-12-18T18:49:58.4Z $e',
        '2026-12-18T18:49:59.0Z WARN between',
        '2026-12-18T18:50:00.0Z $e',
      ]),
      [
        '2026-12-18T18:49:58.1Z WARN first',
        '2026-12-18T18:49:58.4Z $e (occurs 3 times)',
        '2026-12-18T18:49:59.0Z WARN between',
        '2026-12-18T18:50:00.0Z $e',
      ],
    );
    expect(collapseRepeats([]), isEmpty);
  });
  test("the log is what led up to it, not what came after, from the rolled-over one too", () async {
    final reports = ProblemReports(logPath: () => '${dir.path}/miscord.log');
    File('${dir.path}/miscord.log.1').writeAsStringSync('2026-12-18T06:12:00.000Z WARN before rolling over\n');
    File('${dir.path}/miscord.log').writeAsStringSync(
      [
        '2026-12-18T06:12:59.000Z ERROR just before',
        '  and its next line',
        '2026-12-18T06:13:01.500Z WARN as it happened',
        '2026-12-18T18:49:58.000Z ERROR hours later',
        '  and its next line',
      ].join('\n'),
    );
    final crash = DateTime.utc(2026, 12, 18, 6, 13, 1).millisecondsSinceEpoch;
    expect(
      await reports.logTail(until: crash),
      [
        '2026-12-18T06:12:00.000Z WARN before rolling over',
        '2026-12-18T06:12:59.000Z ERROR just before',
        '2026-12-18T06:13:01.500Z WARN as it happened',
      ].join('\n'),
    );
    expect(await reports.logTail(), contains('hours later'));
    expect(logUpTo(['x', '2026-12-18T18:49:58.000Z ERROR later', 'y'], crash), ['x']);
  });
}
