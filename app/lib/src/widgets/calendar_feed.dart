import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../errors.dart';
import '../rust/api/client.dart';
import '../rust/api/server_events.dart';
import '../theme.dart';

/// Offers a server's events as a feed for the person's calendar app: a
/// private link their homeserver's calendar service makes, which Google
/// Calendar, Apple Calendar, Outlook and the rest subscribe to.
Future<void> showCalendarFeed(
  BuildContext context,
  MiscordClient client, {
  required String serverId,
  String? serverName,
}) => showDialog<void>(
  context: context,
  builder: (_) => _CalendarFeedDialog(client: client, serverId: serverId, serverName: serverName),
);

class _CalendarFeedDialog extends StatefulWidget {
  const _CalendarFeedDialog({required this.client, required this.serverId, this.serverName});

  final MiscordClient client;
  final String serverId;
  final String? serverName;

  @override
  State<_CalendarFeedDialog> createState() => _CalendarFeedDialogState();
}

class _CalendarFeedDialogState extends State<_CalendarFeedDialog> {
  CalendarFeed? _feed;
  Object? _error;
  bool _busy = true;
  bool _copied = false;
  bool _stopped = false;

  @override
  void initState() {
    super.initState();
    _get(reset: false);
  }

  Future<void> _get({required bool reset}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final feed = await widget.client.calendarFeed(serverId: widget.serverId, reset: reset);
      if (mounted) {
        setState(() {
          _feed = feed;
          _stopped = false;
          _copied = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop() async {
    setState(() => _busy = true);
    try {
      await widget.client.revokeCalendarFeed(serverId: widget.serverId);
      if (mounted) setState(() => _stopped = true);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(String link) async {
    try {
      final opened = await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        setState(() => _error = 'Nothing on this device opens that kind of link. Copy it instead.');
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Nothing on this device opens that kind of link. Copy it instead.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final feed = _feed;
    final name = widget.serverName ?? 'this server';
    return AlertDialog(
      title: const Text('Subscribe in your calendar'),
      scrollable: true,
      content: SizedBox(
        width: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _stopped
                  ? 'The feed is stopped. Calendars subscribed to it stop getting $name\'s events.'
                  : 'Your calendar app shows $name\'s events and keeps them up to date: new ones, changes and '
                        'cancellations show up there by themselves, within a few hours.',
              style: TextStyle(color: c.textMuted, height: 1.4),
            ),
            const SizedBox(height: 16),
            if (_busy && feed == null)
              const Center(
                child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()),
              )
            else if (feed != null && !_stopped) ...[
              FilledButton.icon(
                key: const ValueKey('calendar-google'),
                onPressed: _busy ? null : () => _open(feed.google),
                icon: const Icon(Icons.calendar_month_rounded, size: 18),
                label: const Text('Add to Google Calendar'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const ValueKey('calendar-app'),
                onPressed: _busy ? null : () => _open(feed.webcal),
                icon: const Icon(Icons.event_available_rounded, size: 18),
                label: const Text('Open in my calendar app'),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                decoration: ShapeDecoration(color: c.panel, shape: context.shapes.control(8)),
                child: Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        feed.url,
                        maxLines: 1,
                        style: TextStyle(color: c.text, fontSize: 13, fontFamily: 'monospace'),
                      ),
                    ),
                    TextButton.icon(
                      key: const ValueKey('calendar-copy'),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: feed.url));
                        if (mounted) setState(() => _copied = true);
                      },
                      icon: Icon(_copied ? Icons.check_rounded : Icons.copy_rounded, size: 16),
                      label: Text(_copied ? 'Copied' : 'Copy'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Outlook, Thunderbird and others: subscribe "from URL" with this link. It\'s yours alone: anyone '
                'with it can see $name\'s events, so get a new one if it gets out.',
                style: TextStyle(color: c.textMuted, fontSize: 12, height: 1.4),
              ),
            ],
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              Text(errorText(error), style: TextStyle(color: c.mention, fontSize: 13)),
            ],
          ],
        ),
      ),
      actions: [
        if (feed != null && !_stopped) ...[
          TextButton(
            key: const ValueKey('calendar-stop'),
            onPressed: _busy ? null : _stop,
            child: Text('Stop feed', style: TextStyle(color: c.mention)),
          ),
          TextButton(
            key: const ValueKey('calendar-reset'),
            onPressed: _busy ? null : () => _get(reset: true),
            child: const Text('New link'),
          ),
        ] else if (_stopped || (_error != null && feed == null))
          TextButton(
            onPressed: _busy ? null : () => _get(reset: _stopped),
            child: Text(_stopped ? 'Start again' : 'Try again'),
          ),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
      ],
    );
  }
}
