/// Problem reports, on screen: offered on the start after something broke,
/// and in Settings → About; each shown in full, to edit, before it's sent
/// anywhere (see problem_reports.dart).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../about.dart';
import '../jobs.dart';
import '../l10n.dart';
import '../problem_reports.dart';
import '../theme.dart';

/// On start: reports kept last time are sent, if that's been chosen, or
/// offered with a note to look at them.
Future<void> offerProblemReports({ProblemReports? reports}) async {
  final kept = reports ?? problemReports;
  final pending = await kept.pending();
  if (pending.isEmpty) return;
  if (problemsDsn.isNotEmpty && await ProblemReports.sendsAutomatically()) {
    final version = (await AppVersion.current()).report;
    for (final report in pending) {
      if (await sendToCollector(
        reportText(
          report,
          version: version,
          log: await kept.logTail(until: report.at),
        ),
        version: report.version.isNotEmpty ? report.version : version,
        fingerprint: problemFingerprint(report),
        kind: report.kind,
      )) {
        await kept.discard(report.id);
      }
    }
    return;
  }
  tellApp(
    words.miscordRanIntoAProblem,
    action: SnackBarAction(
      label: words.review,
      onPressed: () {
        final context = appNavigator.currentContext;
        if (context != null) unawaited(showProblemReport(context, pending.first));
      },
    ),
  );
}

/// [report] in full, to change, then send, post as an issue, or delete.
Future<void> showProblemReport(BuildContext context, ProblemReport report, {ProblemReports? reports}) async {
  final kept = reports ?? problemReports;
  final version = (await AppVersion.current()).report;
  final log = await kept.logTail(until: report.at);
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (dialog) => _ReportDialog(
      report: report,
      text: reportText(report, version: version, log: log),
      kept: kept,
      version: report.version.isNotEmpty ? report.version : version,
    ),
  );
}

class _ReportDialog extends StatefulWidget {
  const _ReportDialog({required this.report, required this.text, required this.kept, required this.version});

  final ProblemReport report;
  final String text;
  final ProblemReports kept;
  final String version;

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  late final _text = TextEditingController(text: widget.text);
  bool _sending = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    final sent = await sendToCollector(
      _text.text,
      version: widget.version,
      fingerprint: problemFingerprint(widget.report),
      kind: widget.report.kind,
    );
    if (!mounted) return;
    setState(() => _sending = false);
    if (!sent) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(context.l.reportNotSent)));
      return;
    }
    await widget.kept.discard(widget.report.id);
    if (!mounted) return;
    Navigator.pop(context);
    tellApp(words.reportSentThankYou);
  }

  Future<void> _issue() async {
    await launchUrl(githubIssue(_text.text), mode: LaunchMode.externalApplication);
    await widget.kept.discard(widget.report.id);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    await widget.kept.discard(widget.report.id);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      title: Text(context.l.problemReport),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.l.problemReportHelp, style: TextStyle(color: c.textMuted, height: 1.35)),
            const SizedBox(height: 12),
            Flexible(
              child: TextField(
                key: const ValueKey('problem-text'),
                controller: _text,
                maxLines: null,
                minLines: 8,
                style: TextStyle(color: c.text, fontFamily: 'monospace', fontSize: 12),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _sending ? null : _delete, child: Text(context.l.delete2)),
        TextButton(onPressed: _sending ? null : _issue, child: Text(context.l.asAGithubIssue)),
        if (problemsDsn.isNotEmpty)
          FilledButton(onPressed: _sending ? null : _send, child: Text(context.l.sendToMiscord)),
      ],
    );
  }
}

/// Settings → Troubleshooting: the log's end, scrubbed, to look over and
/// change, with what went wrong in the person's words, then sent to
/// Miscord's collector. [send] is the collector, for tests.
Future<void> showLogReport(
  BuildContext context, {
  ProblemReports? reports,
  Future<bool> Function(String text, String version)? send,
}) async {
  final kept = reports ?? problemReports;
  final version = (await AppVersion.current()).report;
  final log = await kept.recentLog();
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (dialog) => _LogDialog(
      log: log,
      version: version,
      send: send ?? (text, version) => sendToCollector(text, version: version, log: true),
    ),
  );
}

class _LogDialog extends StatefulWidget {
  const _LogDialog({required this.log, required this.version, required this.send});

  final String log;
  final String version;
  final Future<bool> Function(String text, String version) send;

  @override
  State<_LogDialog> createState() => _LogDialogState();
}

class _LogDialogState extends State<_LogDialog> {
  final _said = TextEditingController();
  late final _log = TextEditingController(text: widget.log);
  bool _sending = false;

  @override
  void dispose() {
    _said.dispose();
    _log.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    final text = logReportText(version: widget.version, said: _said.text, log: _log.text);
    final sent = await widget.send(text, widget.version);
    if (!mounted) return;
    setState(() => _sending = false);
    if (!sent) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(context.l.logNotSent)));
      return;
    }
    Navigator.pop(context);
    tellApp(words.reportSentThankYou);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      title: Text(context.l.sendTheLogToMiscord),
      content: SizedBox(
        width: 560,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('log-said'),
              controller: _said,
              autofocus: true,
              maxLines: 3,
              minLines: 1,
              decoration: InputDecoration(hintText: context.l.whatWentWrongOptional),
            ),
            const SizedBox(height: 12),
            Text(context.l.problemReportHelp, style: TextStyle(color: c.textMuted, height: 1.35)),
            const SizedBox(height: 8),
            Flexible(
              child: TextField(
                key: const ValueKey('log-text'),
                controller: _log,
                maxLines: null,
                minLines: 8,
                style: TextStyle(color: c.text, fontFamily: 'monospace', fontSize: 12),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.pop(context),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(onPressed: _sending ? null : _send, child: Text(context.l.sendToMiscord)),
      ],
    );
  }
}

/// Settings → About: what's kept, and whether it's sent by itself.
class ProblemReportsSection extends StatefulWidget {
  const ProblemReportsSection({super.key, this.reports});

  final ProblemReports? reports;

  @override
  State<ProblemReportsSection> createState() => _ProblemReportsSectionState();
}

class _ProblemReportsSectionState extends State<ProblemReportsSection> {
  ProblemReports get _kept => widget.reports ?? problemReports;
  List<ProblemReport>? _pending;
  bool _auto = false;

  @override
  void initState() {
    super.initState();
    _kept.addListener(_load);
    _load();
    ProblemReports.sendsAutomatically().then((on) {
      if (mounted) setState(() => _auto = on);
    });
  }

  @override
  void dispose() {
    _kept.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final pending = await _kept.pending();
    if (mounted) setState(() => _pending = pending);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pending = _pending ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.l.problemReports,
          style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(context.l.problemReportsHelp, style: TextStyle(color: c.textMuted, fontSize: 13, height: 1.35)),
        const SizedBox(height: 8),
        if (pending.isEmpty)
          Text(context.l.nothingKept, style: TextStyle(color: c.textFaint, fontSize: 13))
        else
          for (final report in pending)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(Icons.bug_report_outlined, color: c.textMuted),
              title: Text(
                report.message,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.text),
              ),
              subtitle: Text(
                MaterialLocalizations.of(context).formatMediumDate(DateTime.fromMillisecondsSinceEpoch(report.at)),
                style: TextStyle(color: c.textFaint, fontSize: 12),
              ),
              trailing: TextButton(
                onPressed: () => showProblemReport(context, report, reports: _kept),
                child: Text(context.l.review),
              ),
            ),
        if (problemsDsn.isNotEmpty)
          SwitchListTile(
            key: const ValueKey('problems-auto'),
            contentPadding: EdgeInsets.zero,
            value: _auto,
            onChanged: (on) {
              setState(() => _auto = on);
              unawaited(ProblemReports.setSendsAutomatically(on));
            },
            title: Text(context.l.sendThemByThemselves, style: TextStyle(color: c.text)),
            subtitle: Text(context.l.sendThemByThemselvesHelp, style: TextStyle(color: c.textMuted, fontSize: 13)),
          ),
      ],
    );
  }
}
