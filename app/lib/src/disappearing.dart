/// Disappearing messages and view-once media, as the app shows them: a
/// channel's timer, messages hidden once they're due, and pictures and
/// videos that open once. The core sends and deletes them (see its
/// disappearing.rs); all of it is good faith, which the app says.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'clock.dart';
import 'l10n.dart';
import 'rust/api/client.dart';
import 'theme.dart';

/// A timer's name: "Off", "1 hour"…
String disappearingLabel(BuildContext context, int ms) {
  final l = context.l;
  const minute = 60 * 1000;
  return switch (ms) {
    0 => l.disappearingOff,
    < 60 * minute => l.disappearingMinutes(ms ~/ minute),
    < 24 * 60 * minute => l.disappearingHours(ms ~/ (60 * minute)),
    < 7 * 24 * 60 * minute => l.disappearingDays(ms ~/ (24 * 60 * minute)),
    _ => l.disappearingWeeks(ms ~/ (7 * 24 * 60 * minute)),
  };
}

/// Whether a message that goes at [expiresMs] is gone by now.
bool isGone(BigInt? expiresMs, {DateTime? now}) =>
    expiresMs != null && expiresMs.toInt() <= (now ?? clock()).millisecondsSinceEpoch;

/// How long until the soonest of [expiries] is due, if any is still to
/// come: when to look again.
Duration? nextGone(Iterable<BigInt?> expiries, {DateTime? now}) {
  final at = (now ?? clock()).millisecondsSinceEpoch;
  int? soonest;
  for (final e in expiries) {
    final ms = e?.toInt();
    if (ms != null && ms > at && (soonest == null || ms < soonest)) soonest = ms;
  }
  return soonest == null ? null : Duration(milliseconds: soonest - at);
}

/// Where opened view-once messages are kept and opening is said.
abstract interface class OpenedOnceSource {
  Future<List<String>> opened();
  Future<void> open(String roomId, String eventId);
}

class ClientOpenedOnce implements OpenedOnceSource {
  const ClientOpenedOnce(this.client);
  final MiscordClient client;

  @override
  Future<List<String>> opened() => client.openedOnce();

  @override
  Future<void> open(String roomId, String eventId) => client.openOnce(roomId: roomId, eventId: eventId);
}

/// The view-once messages we've opened, on any of our devices.
class OpenedOnce extends ChangeNotifier {
  OpenedOnce(this.source) {
    unawaited(_load());
  }

  final OpenedOnceSource source;
  final _opened = <String>{};

  Future<void> _load() async {
    try {
      _opened.addAll(await source.opened());
      notifyListeners();
    } catch (e) {
      debugPrint('opened once: $e');
    }
  }

  bool has(String eventId) => _opened.contains(eventId);

  /// Marks [eventId] opened, here at once and for our other devices.
  Future<void> open(String roomId, String eventId) async {
    _opened.add(eventId);
    notifyListeners();
    try {
      await source.open(roomId, eventId);
    } catch (e) {
      debugPrint('open once: $e');
    }
  }
}

class OpenedOnceScope extends InheritedNotifier<OpenedOnce> {
  const OpenedOnceScope({super.key, required OpenedOnce opened, required super.child}) : super(notifier: opened);

  static OpenedOnce? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<OpenedOnceScope>()?.notifier;
}

/// Beside a message that disappears: a small timer, saying when.
class DisappearsMark extends StatelessWidget {
  const DisappearsMark({super.key, required this.expiresMs});

  final BigInt expiresMs;

  @override
  Widget build(BuildContext context) {
    final at = DateTime.fromMillisecondsSinceEpoch(expiresMs.toInt());
    final local = MaterialLocalizations.of(context);
    final when = '${local.formatShortDate(at)} ${local.formatTimeOfDay(TimeOfDay.fromDateTime(at))}';
    return Tooltip(
      message: context.l.disappearsAt(when),
      child: Icon(Icons.timer_outlined, key: const ValueKey('disappears'), size: 13, color: context.colors.textFaint),
    );
  }
}

/// A view-once picture or video in place of the picture itself: to open,
/// opened, or ours.
class ViewOnceCard extends StatelessWidget {
  const ViewOnceCard({super.key, required this.video, required this.own, required this.opened, this.onOpen});

  final bool video;
  final bool own;
  final bool opened;

  /// Opens it; none once it's been opened, or for our own.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l = context.l;
    final label = own
        ? (video ? l.viewOnceVideoSent : l.viewOncePhotoSent)
        : opened
        ? l.viewOnceOpened
        : (video ? l.viewOnceVideo : l.viewOncePhoto);
    final active = !own && !opened && onOpen != null;
    return Material(
      color: c.panel,
      shape: context.shapes.control(10),
      child: InkWell(
        key: const ValueKey('view-once'),
        customBorder: context.shapes.control(10),
        onTap: active ? onOpen : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                opened || own ? Icons.looks_one_outlined : Icons.looks_one_rounded,
                color: active ? c.accent : c.textMuted,
                size: 20,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(color: active ? c.text : c.textMuted, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
