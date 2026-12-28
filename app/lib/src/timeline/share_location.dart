import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../l10n.dart';
import '../live_location.dart';
import '../rust/api/client.dart';
import '../theme.dart';

/// Whether this device can share where it is.
bool get canShareLocation => liveLocations.source != null;

/// What a live share's length is called: "For 15 minutes".
String liveLengthLabel(L l, Duration length) =>
    length.inHours >= 1 ? l.liveForHours(length.inHours) : l.liveForMinutes(length.inMinutes);

/// Shares where we are with [roomId]: once, now, or live for a while; or
/// stops a live share going there.
Future<void> showShareLocation(
  BuildContext context, {
  required MiscordClient client,
  required String roomId,
  required String roomName,
  void Function(Object error)? onError,
}) => showModalBottomSheet<void>(
  context: context,
  backgroundColor: context.colors.sidebar,
  showDragHandle: true,
  builder: (sheet) => ShareLocationSheet(client: client, roomId: roomId, roomName: roomName, onError: onError),
);

class ShareLocationSheet extends StatefulWidget {
  const ShareLocationSheet({
    super.key,
    required this.client,
    required this.roomId,
    required this.roomName,
    this.onError,
  });

  final MiscordClient client;
  final String roomId;
  final String roomName;
  final void Function(Object error)? onError;

  @override
  State<ShareLocationSheet> createState() => _ShareLocationSheetState();
}

class _ShareLocationSheetState extends State<ShareLocationSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _do(Future<void> Function() work) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await work();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e is PositionUnavailable ? e.reason : errorText(e);
      });
    }
  }

  Future<void> _now() => _do(() async {
    final here = await liveLocations.source!.current();
    await widget.client.sendLocation(
      roomId: widget.roomId,
      latitude: here.latitude,
      longitude: here.longitude,
      accuracy: here.accuracy,
    );
  });

  Future<void> _live(Duration length) => _do(
    () => liveLocations.start(widget.client, widget.roomId, length, text: context.l.sharingLocationIn(widget.roomName)),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final until = liveLocations.sharing[widget.roomId];
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                context.l.shareYourLocation,
                style: TextStyle(color: c.text, fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ),
            if (_busy)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    const SizedBox(width: 12),
                    Text(context.l.findingWhereYouAre, style: TextStyle(color: c.textMuted)),
                  ],
                ),
              )
            else ...[
              if (until != null)
                ListTile(
                  key: const ValueKey('location-stop'),
                  leading: Icon(Icons.location_off_rounded, color: c.mention),
                  title: Text(context.l.stopSharingLocation, style: TextStyle(color: c.mention)),
                  subtitle: Text(
                    context.l.sharingLiveUntil(TimeOfDay.fromDateTime(until).format(context)),
                    style: TextStyle(color: c.textMuted),
                  ),
                  onTap: () => _do(() => liveLocations.stop(widget.roomId)),
                ),
              ListTile(
                key: const ValueKey('location-now'),
                leading: Icon(Icons.my_location_rounded, color: c.accent),
                title: Text(context.l.sendWhereIAmNow, style: TextStyle(color: c.text)),
                subtitle: Text(context.l.sendWhereIAmNowHelp, style: TextStyle(color: c.textMuted)),
                onTap: _now,
              ),
              for (final length in liveLengths)
                ListTile(
                  key: ValueKey('location-live-${length.inMinutes}'),
                  leading: Icon(Icons.share_location_rounded, color: c.accent),
                  title: Text(liveLengthLabel(context.l, length), style: TextStyle(color: c.text)),
                  subtitle: length == liveLengths.first
                      ? Text(context.l.shareLiveHelp, style: TextStyle(color: c.textMuted))
                      : null,
                  onTap: () => _live(length),
                ),
            ],
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(error, style: TextStyle(color: c.mention)),
              ),
          ],
        ),
      ),
    );
  }
}

/// Above the composer while we're sharing where we are live with
/// [roomId]: until when, and Stop.
class LiveLocationBar extends StatelessWidget {
  const LiveLocationBar({super.key, required this.roomId});

  final String roomId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: liveLocations,
    builder: (context, _) {
      final until = liveLocations.sharing[roomId];
      if (until == null) return const SizedBox.shrink();
      final c = context.colors;
      return Container(
        key: const ValueKey('live-location-bar'),
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
        decoration: BoxDecoration(color: c.accent.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(8)),
        child: Row(
          children: [
            Icon(Icons.share_location_rounded, size: 18, color: c.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                context.l.sharingLiveUntil(TimeOfDay.fromDateTime(until).format(context)),
                style: TextStyle(color: c.text, fontSize: 13),
              ),
            ),
            TextButton(
              onPressed: () => unawaited(liveLocations.stop(roomId)),
              child: Text(context.l.stopSharingLocation),
            ),
          ],
        ),
      );
    },
  );
}
