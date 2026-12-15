/// A place someone shared, from Element or another app: once (`m.location`)
/// or live. A card with the place, not a map: drawing one would tell a
/// tile server where everyone's friends are. Opening it goes to the
/// device's maps app, or OpenStreetMap where there's none.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../clock.dart';
import '../rust/api/timeline_types.dart';
import '../theme.dart';
import 'send_later.dart' show formatSendAt;
import '../l10n.dart';

/// A phone, whose maps app takes `geo:` links.
bool _phone(BuildContext context) => switch (Theme.of(context).platform) {
  TargetPlatform.android || TargetPlatform.iOS => true,
  _ => false,
};

/// Degrees to five places: about a metre.
String coordinates(double latitude, double longitude) =>
    '${latitude.toStringAsFixed(5)}, ${longitude.toStringAsFixed(5)}';

/// The place on OpenStreetMap, with a marker.
Uri openStreetMap(double latitude, double longitude) => Uri.https('www.openstreetmap.org', '/', {
  'mlat': latitude.toStringAsFixed(6),
  'mlon': longitude.toStringAsFixed(6),
}).replace(fragment: 'map=16/${latitude.toStringAsFixed(6)}/${longitude.toStringAsFixed(6)}');

/// The place for a phone's maps app (RFC 5870, with Android's label).
Uri geoUri(double latitude, double longitude, String? label) {
  final at = '${latitude.toStringAsFixed(6)},${longitude.toStringAsFixed(6)}';
  final name = label == null ? '' : '(${Uri.encodeComponent(label)})';
  return Uri.parse('geo:$at?q=$at$name');
}

/// What the card is called: the place's name, else whose it is.
String locationTitle(SharedLocation l, String sender) =>
    l.description ??
    switch ((l.liveUntil != null, l.own)) {
      (true, true) => words.sLiveLocation(sender),
      (true, false) => words.aLivePinFrom(sender),
      (false, true) => '$sender\'s location',
      (false, false) => words.aPlacePinned(sender),
    };

class LocationCard extends StatelessWidget {
  const LocationCard({super.key, required this.location, required this.sender, this.onOpenLink});

  final SharedLocation location;

  /// Who shared it, by name.
  final String sender;

  /// Opens an ordinary link, as messages' links are.
  final void Function(String href)? onOpenLink;

  Future<void> _open(BuildContext context, double lat, double lon) async {
    if (_phone(context)) {
      try {
        if (await launchUrl(geoUri(lat, lon, location.description), mode: LaunchMode.externalApplication)) return;
      } catch (e) {
        debugPrint('open geo: $e');
      }
      if (!context.mounted) return;
    }
    final osm = openStreetMap(lat, lon).toString();
    if (onOpenLink case final open?) {
      open(osm);
    } else {
      await launchUrl(Uri.parse(osm), mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (lat, lon) = (location.latitude, location.longitude);
    final live = location.liveUntil;
    final status = [
      if (live != null)
        location.live
            ? context.l.liveUntil(formatSendAt(context, DateTime.fromMillisecondsSinceEpoch(live.toInt())))
            : context.l.liveLocationEnded,
      if (lat != null && lon != null) coordinates(lat, lon) else context.l.noPlaceSentYet,
      if (location.uncertaintyM case final u? when u > 0) '± ${u.round()} m',
    ].join(' · ');
    final when = location.atMs;
    final updated = live != null && when != null && clock().millisecondsSinceEpoch - when.toInt() > 60000
        ? context.l.lastSent(formatSendAt(context, DateTime.fromMillisecondsSinceEpoch(when.toInt())))
        : null;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 440),
      child: Container(
        key: const ValueKey('location-card'),
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
        decoration: ShapeDecoration(
          color: c.panel,
          shape: context.shapes.surface().copyWith(side: BorderSide(color: c.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: (location.live ? c.online : c.accent).withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    live != null ? Icons.share_location_rounded : Icons.location_on_rounded,
                    color: location.live ? c.online : c.accent,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        locationTitle(location, sender),
                        style: TextStyle(color: c.text, fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(status, style: TextStyle(color: c.textMuted, fontSize: 12.5)),
                      if (updated != null) Text(updated, style: TextStyle(color: c.textFaint, fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
            if (lat != null && lon != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(
                  spacing: 4,
                  children: [
                    TextButton.icon(
                      key: const ValueKey('location-open'),
                      onPressed: () => _open(context, lat, lon),
                      icon: const Icon(Icons.map_outlined, size: 18),
                      label: Text(_phone(context) ? context.l.openInMaps : context.l.openMap),
                    ),
                    TextButton.icon(
                      key: const ValueKey('location-copy'),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: coordinates(lat, lon)));
                        ScaffoldMessenger.maybeOf(context)
                            ?.showSnackBar(SnackBar(content: Text(context.l.coordinatesCopied)));
                      },
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: Text(context.l.copy),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
