/// Problem reports, if you choose: when Miscord breaks, what went wrong is
/// kept on this device (the core's panics, and the app's errors nothing
/// caught), scrubbed first of message text, names, room and user IDs,
/// homeservers and addresses (see [scrub], and the core's problems.rs).
/// Nothing is sent unless you send it: on the next start, or in Settings →
/// About, you see exactly what would go, take out anything you like, and
/// send it to Miscord's collector (GlitchTip, by Sentry's protocol) or as a
/// GitHub issue. Sending them by themselves is a setting, off unless you
/// turn it on.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'about.dart';
import 'rust/api/client.dart' show logFilePath;
import 'clock.dart';

/// The collector reports go to, as a Sentry DSN: set in release builds
/// (--dart-define=PROBLEMS_DSN=...). Without one, only a GitHub issue.
const problemsDsn = String.fromEnvironment('PROBLEMS_DSN');

const _autoKey = 'problems.send_automatically';

/// At most this many are kept; older ones go.
const _keep = 20;

/// One thing that went wrong.
@immutable
class ProblemReport {
  const ProblemReport({
    required this.id,
    required this.at,
    required this.kind,
    required this.message,
    this.stack = '',
    this.version = '',
  });

  factory ProblemReport.fromJson(Map<String, Object?> json) => ProblemReport(
    id: json['id']! as String,
    at: (json['at']! as num).toInt(),
    kind: json['kind'] as String? ?? 'app',
    message: json['message'] as String? ?? '',
    stack: json['stack'] as String? ?? '',
    version: json['version'] as String? ?? '',
  );

  final String id;

  /// When, in milliseconds.
  final int at;

  /// `core` (a panic in Rust) or `app`.
  final String kind;
  final String message;
  final String stack;

  /// The version it happened in (`AppVersion.report`), as the one sending
  /// it may be newer; empty in reports kept before this was.
  final String version;

  Map<String, Object?> toJson() => {
    'id': id,
    'at': at,
    'kind': kind,
    'message': message,
    'stack': stack,
    'version': version,
  };
}

final _rules = <(RegExp, String Function(Match))>[
  // Quoted text: what someone wrote, a name, a room's.
  (RegExp(r'"[^"\n]*"'), (_) => '"<text>"'),
  // Single quotes that open a quotation, not an apostrophe (couldn't).
  (RegExp(r"(^|[\s(\[{:=,])'[^'\n]*'"), (m) => "${m[1]}'<text>'"),
  (RegExp(r'\bmxc://\S+', caseSensitive: false), (_) => '<media>'),
  (RegExp(r'\b(?:https?|wss?)://\S+', caseSensitive: false), (_) => '<link>'),
  (RegExp(r'\b[\w.+-]+@[\w-]+(?:\.[\w-]+)+\b'), (_) => '<email>'),
  // Matrix IDs: @user:server, !room:server, #alias:server, $event.
  (RegExp(r"@[^\s:'<>]+:[\w.-]+(?::\d+)?"), (_) => '<user>'),
  (RegExp(r"![^\s:'<>]+:[\w.-]+(?::\d+)?"), (_) => '<room>'),
  (RegExp(r"#[^\s:'<>]+:[\w.-]+(?::\d+)?"), (_) => '<alias>'),
  (RegExp(r'\$[\w+/=-]{10,}(?::[\w.-]+)?'), (_) => '<event>'),
  (RegExp(r'\b\d{1,3}(?:\.\d{1,3}){3}(?::\d+)?\b'), (_) => '<ip>'),
  (RegExp(r'\b(?:[0-9a-f]{1,4}:){3,7}[0-9a-f]{1,4}\b', caseSensitive: false), (_) => '<ip>'),
  // Hosts (a homeserver, a site), but not a file of ours.
  (
    RegExp(
      r'\b(?:[a-z0-9-]+\.)+(?:com|org|net|io|me|im|dev|chat|app|xyz|space|social|de|fr|uk|eu|nl|ru|jp|cn|br|ca|au|ch|se|no|fi|pl|it|es|cz|at|be|dk|us|info|online|site|tech|cloud|host|zone|club|one|page|link|tv|cc|co|gg|is)\b(?::\d+)?',
      caseSensitive: false,
    ),
    (_) => '<server>',
  ),
  // Tokens and keys: long runs of base64 or hex.
  (RegExp(r'\b[A-Za-z0-9+/_-]{32,}={0,2}'), (_) => '<secret>'),
];

/// [text] without what could say who someone is or what they wrote: quoted
/// text, Matrix IDs, media, links, addresses, hosts, tokens. Kept: what
/// went wrong, and where in Miscord. The same rules as the core's.
String scrub(String text) {
  var out = text;
  for (final (pattern, replace) in _rules) {
    out = out.replaceAllMapped(pattern, replace);
  }
  return out;
}

/// Where reports are kept: `reports` beside the log, as the core keeps its.
class ProblemReports extends ChangeNotifier {
  ProblemReports({String? Function()? logPath}) : _logPath = logPath ?? logFilePath;

  final String? Function() _logPath;

  /// The same error again soon after isn't another report.
  final _lately = <String, int>{};

  Directory? get _dir {
    try {
      final log = _logPath();
      if (log == null) return null;
      return Directory('${File(log).parent.path}${Platform.pathSeparator}reports');
    } catch (_) {
      return null;
    }
  }

  /// Keeps [error], scrubbed, unless it's the kind that isn't Miscord's to
  /// fix (the network, a file the system wouldn't give) or came just now.
  Future<void> keep(Object error, StackTrace? stack) async {
    if (error is SocketException || error is HttpException || error is TlsException || error is TimeoutException) {
      return;
    }
    final message = scrub('${error.runtimeType}: $error');
    final now = clock().millisecondsSinceEpoch;
    final last = _lately[message];
    if (last != null && now - last < 60 * 1000) return;
    _lately[message] = now;
    final dir = _dir;
    if (dir == null) return;
    try {
      await dir.create(recursive: true);
      final id = '$now-app-${Random().nextInt(1 << 20)}';
      final report = ProblemReport(
        id: id,
        at: now,
        kind: 'app',
        message: message,
        stack: scrub(_frames(stack)),
        version: await _version(),
      );
      await File('${dir.path}${Platform.pathSeparator}$id.json').writeAsString(jsonEncode(report.toJson()));
      await _prune(dir);
      notifyListeners();
    } catch (e) {
      debugPrint('problem report not kept: $e');
    }
  }

  /// What's kept, newest first.
  Future<List<ProblemReport>> pending() async {
    final dir = _dir;
    if (dir == null || !await dir.exists()) return const [];
    final reports = <ProblemReport>[];
    await for (final file in dir.list()) {
      if (file is! File || !file.path.endsWith('.json')) continue;
      try {
        reports.add(ProblemReport.fromJson(jsonDecode(await file.readAsString()) as Map<String, Object?>));
      } catch (_) {
        await file.delete().catchError((Object _) => file);
      }
    }
    return reports..sort((a, b) => b.at.compareTo(a.at));
  }

  Future<void> discard(String id) async {
    final dir = _dir;
    if (dir == null) return;
    final file = File('${dir.path}${Platform.pathSeparator}$id.json');
    if (await file.exists()) await file.delete();
    notifyListeners();
  }

  Future<void> _prune(Directory dir) async {
    final files = [
      await for (final f in dir.list())
        if (f is File && f.path.endsWith('.json')) f,
    ]..sort((a, b) => a.path.compareTo(b.path));
    for (final old in files.take(max(0, files.length - _keep))) {
      await old.delete().catchError((Object _) => old);
    }
  }

  /// The log's last warnings and errors up to [until] (milliseconds; now
  /// when not given), scrubbed: what led up to it, not what came after, as
  /// a report may be sent hours later. The log goes on across runs, and the
  /// one before it rolled over (`.1`) is read first.
  Future<String> logTail({int lines = 40, int? until}) async {
    try {
      final path = _logPath();
      if (path == null) return '';
      final all = [
        for (final file in [File('$path.1'), File(path)])
          if (await file.exists()) ...await file.readAsLines(),
      ];
      final kept = collapseRepeats(
        logUpTo(all, until).where((l) => l.contains(' WARN ') || l.contains(' ERROR ')).toList(),
      );
      return scrub(kept.skip(max(0, kept.length - lines)).join('\n'));
    } catch (_) {
      return '';
    }
  }

  /// The log's end, everything in it and not only warnings, scrubbed and
  /// cut to the last [chars] characters (whole lines): what's sent from
  /// Troubleshooting. Lines said over and over are kept once, with a count.
  Future<String> recentLog({int chars = 100000}) async {
    try {
      final path = _logPath();
      if (path == null) return '';
      final all = [
        for (final file in [File('$path.1'), File(path)])
          if (await file.exists()) ...await file.readAsLines(),
      ];
      final kept = <String>[];
      var size = 0;
      for (final line in collapseRepeats(all).reversed) {
        final clean = scrub(line);
        if (size + clean.length + 1 > chars) break;
        kept.add(clean);
        size += clean.length + 1;
      }
      return kept.reversed.join('\n');
    } catch (_) {
      return '';
    }
  }

  static Future<bool> sendsAutomatically() async {
    try {
      return (await SharedPreferences.getInstance()).getBool(_autoKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setSendsAutomatically(bool on) async =>
      (await SharedPreferences.getInstance()).setBool(_autoKey, on);
}

/// The app's.
final problemReports = ProblemReports();

/// The log [lines] written by [until] (milliseconds), and a moment after,
/// as the log can say it a little later than the report; all of them
/// without [until]. A line without a time of its own goes with the one
/// before it.
List<String> logUpTo(List<String> lines, int? until) {
  if (until == null) return lines;
  final last = until + 2000;
  final out = <String>[];
  var inTime = true;
  for (final line in lines) {
    final space = line.indexOf(' ');
    final at = DateTime.tryParse(space < 0 ? line : line.substring(0, space));
    if (at != null) inTime = at.millisecondsSinceEpoch <= last;
    if (inTime) out.add(line);
  }
  return out;
}

/// [lines] with each run of the same line, its time aside, kept once with
/// how often it came, so one error said over and over doesn't fill the
/// report: the run's last line, as the latest time.
List<String> collapseRepeats(List<String> lines) {
  // A log line starts with its time; what follows is what was said.
  String said(String line) {
    final space = line.indexOf(' ');
    return space < 0 ? line : line.substring(space + 1);
  }

  final out = <String>[];
  var i = 0;
  while (i < lines.length) {
    var end = i + 1;
    while (end < lines.length && said(lines[end]) == said(lines[i])) {
      end++;
    }
    final count = end - i;
    out.add(count == 1 ? lines[i] : '${lines[end - 1]} (occurs $count times)');
    i = end;
  }
  return out;
}

/// The version as reports name it; empty if it can't be had (no platform,
/// as in tests), as a report is worth keeping without it.
Future<String> _version() async {
  try {
    return (await AppVersion.current()).report;
  } catch (_) {
    return '';
  }
}

/// The stack's first frames, which say where; the rest is the framework.
String _frames(StackTrace? stack) {
  if (stack == null) return '';
  return stack.toString().split('\n').where((l) => l.trim().isNotEmpty).take(15).join('\n');
}

/// What's shown, and sent: the report, the version, and the log's recent
/// warnings.
String reportText(ProblemReport report, {required String version, String log = ''}) {
  final at = DateTime.fromMillisecondsSinceEpoch(report.at, isUtc: true).toIso8601String();
  // What went wrong first: the collector names the problem by its first
  // line.
  return [
    report.message,
    '',
    report.version.isNotEmpty ? report.version : '$version (sent from; the version it happened in wasn\'t kept)',
    '${report.kind == 'core' ? 'In the core' : 'In the app'}, $at',
    if (report.stack.isNotEmpty) ...['', report.stack],
    if (log.isNotEmpty) ...['', 'Log:', log],
  ].join('\n');
}

/// What makes [report] the same problem as another: its kind, what it said
/// and where, without numbers (line numbers move between versions; counts
/// and sizes vary), so every report of one problem is grouped as one, from
/// any version or device.
List<String> problemFingerprint(ProblemReport report) {
  String plain(String s) => s.replaceAll(RegExp(r'\d+'), '#');
  final frames = report.stack.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty);
  final where = frames.firstWhere((l) => l.contains('miscord'), orElse: () => frames.firstOrNull ?? '');
  return ['problem', report.kind, plain(report.message), plain(where)];
}

/// What's shown, and sent, from Troubleshooting: what went wrong in the
/// person's words, the version, and the log.
String logReportText({required String version, required String said, required String log}) =>
    ['Log from Troubleshooting${said.trim().isEmpty ? '' : ': ${said.trim()}'}', version, '', log].join('\n');

/// The longest address [githubIssue] makes: GitHub answers a longer one
/// with an error page.
const githubIssueMax = 8000;

/// A GitHub issue with [text] in it, for the person to look over and post.
/// A long one is cut to fit in an address, keeping its start, which says
/// the most; the address is measured as sent, since a log's spaces and
/// punctuation each take three characters there.
Uri githubIssue(String text, {String title = 'Problem report'}) {
  Uri issue(String body) =>
      Uri.parse('$repository/issues/new')
          .replace(queryParameters: {'title': title, 'body': '```\n$body\n```', 'labels': 'problem report'});
  var url = issue(text);
  var keep = text.length;
  while (url.toString().length > githubIssueMax && keep > 0) {
    keep = (keep * githubIssueMax / url.toString().length * 0.95).floor();
    url = issue('${text.substring(0, keep)}\n…');
  }
  return url;
}

/// The longest message GlitchTip keeps; it cuts the rest off.
const collectorMessageMax = 8192;

/// [text] as an event's message: whole if it fits, else its start (what
/// went wrong, and where) and its end (a log's latest, as the problem
/// happened). The whole goes along beside it.
String collectorMessage(String text) {
  if (text.length <= collectorMessageMax) return text;
  const gap = '\n…\n';
  const start = 2000;
  return '${text.substring(0, start)}$gap${_lastOf(text, collectorMessageMax - start - gap.length)}';
}

String _lastOf(String text, int length) => text.length <= length ? text : text.substring(text.length - length);

/// Sends [text] to the collector [dsn] as a Sentry event; true if it took
/// it.
///
/// A [log] sent from Troubleshooting goes as information rather than an
/// error, tagged `log`, and each is a problem of its own rather than grouped
/// with others that read alike. A problem report's [fingerprint]
/// ([problemFingerprint]) groups it with the others of the same problem.
Future<bool> sendToCollector(
  String text, {
  required String version,
  String dsn = problemsDsn,
  bool log = false,
  List<String>? fingerprint,
  String? kind,
}) async {
  final parsed = Uri.tryParse(dsn);
  if (dsn.isEmpty || parsed == null || parsed.userInfo.isEmpty || parsed.pathSegments.isEmpty) return false;
  final key = parsed.userInfo.split(':').first;
  final project = parsed.pathSegments.last;
  final base = parsed.replace(userInfo: '', path: '/api/$project/envelope/');
  final id = List.generate(32, (_) => Random.secure().nextInt(16).toRadixString(16)).join();
  final event = {
    'event_id': id,
    'timestamp': clock().toUtc().toIso8601String(),
    'platform': 'other',
    'level': log ? 'info' : 'error',
    'release': version,
    'message': {'formatted': collectorMessage(text)},
    // Whole, where the message can't be: see [collectorMessage].
    if (text.length > collectorMessageMax) 'extra': {'whole': _lastOf(text, 1 << 20)},
    if (log) ...{
      'tags': {'kind': 'log'},
      'fingerprint': ['log', id],
    } else ...{
      if (kind != null) 'tags': {'kind': kind},
      'fingerprint': ?fingerprint,
    },
  };
  final envelope = [
    jsonEncode({'event_id': id, 'dsn': dsn}),
    jsonEncode({'type': 'event'}),
    jsonEncode(event),
  ].join('\n');
  final client = HttpClient();
  try {
    final request = await client.postUrl(base).timeout(const Duration(seconds: 20));
    request.headers
      ..set('Content-Type', 'application/x-sentry-envelope')
      ..set('X-Sentry-Auth', 'Sentry sentry_version=7, sentry_client=miscord/1, sentry_key=$key');
    request.add(utf8.encode(envelope));
    final response = await request.close().timeout(const Duration(seconds: 20));
    await response.drain<void>();
    return response.statusCode >= 200 && response.statusCode < 300;
  } catch (e) {
    debugPrint('problem report not sent: $e');
    return false;
  } finally {
    client.close();
  }
}
