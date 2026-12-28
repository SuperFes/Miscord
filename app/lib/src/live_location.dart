/// Sharing where you are: once, or live for a while (MSC3489, as Element
/// does), on phones, whose location service gives the positions: Android's
/// own (android/…/Positions.kt, no Google services) and Sailfish's Qt
/// Positioning (sailfish/runner/positions.h).
library;

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'clock.dart';
import 'rust/api/client.dart';
import 'sailfish.dart';

/// Where this device is: degrees, and how far off in metres.
typedef Position = ({double latitude, double longitude, double? accuracy});

/// Couldn't tell where we are, and why, in words.
class PositionUnavailable implements Exception {
  const PositionUnavailable(this.reason);
  final String reason;

  @override
  String toString() => reason;
}

/// The device's location service.
abstract class PositionSource {
  /// Where we are now; throws [PositionUnavailable].
  Future<Position> current();

  /// Calls [on] with each new position until [unwatch]; [text] says so in
  /// Android's notification, which keeps it going out of sight.
  Future<void> watch(String text, void Function(Position) on);

  Future<void> unwatch();

  /// Called when sharing is stopped from outside the app (the notification).
  set onStop(VoidCallback? stop);

  /// This device's, where it has one.
  static final PositionSource? here = kIsWeb
      ? null
      : Platform.isAndroid
      ? _ChannelPositions(const MethodChannel('miscord/location'))
      : isSailfish
      ? _ChannelPositions(const MethodChannel('miscord/location', JSONMethodCodec()))
      : null;
}

class _ChannelPositions implements PositionSource {
  _ChannelPositions(this._channel) {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'position':
          if (_of(call.arguments) case final at?) _on?.call(at);
        case 'stop':
          _stop?.call();
      }
    });
  }

  final MethodChannel _channel;
  void Function(Position)? _on;
  VoidCallback? _stop;

  static Position? _of(Object? map) {
    if (map is! Map) return null;
    final lat = map['latitude'], lon = map['longitude'], acc = map['accuracy'];
    if (lat is! num || lon is! num) return null;
    return (latitude: lat.toDouble(), longitude: lon.toDouble(), accuracy: acc is num ? acc.toDouble() : null);
  }

  @override
  Future<Position> current() async {
    try {
      final at = _of(await _channel.invokeMethod<Object?>('current'));
      if (at == null) throw const PositionUnavailable("The phone couldn't tell where it is.");
      return at;
    } on PlatformException catch (e) {
      throw PositionUnavailable(e.message ?? e.code);
    } on MissingPluginException {
      throw const PositionUnavailable("This device can't tell where it is.");
    }
  }

  @override
  Future<void> watch(String text, void Function(Position) on) async {
    _on = on;
    try {
      await _channel.invokeMethod<void>('watch', text);
    } on PlatformException catch (e) {
      _on = null;
      throw PositionUnavailable(e.message ?? e.code);
    }
  }

  @override
  Future<void> unwatch() async {
    _on = null;
    await _channel.invokeMethod<void>('unwatch').catchError((Object e) => debugPrint('location: $e'));
  }

  @override
  set onStop(VoidCallback? stop) => _stop = stop;
}

/// Metres between two positions, near enough (haversine).
double metresBetween(Position a, Position b) {
  const r = 6371000.0;
  double rad(double d) => d * math.pi / 180;
  final dLat = rad(b.latitude - a.latitude), dLon = rad(b.longitude - a.longitude);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(rad(a.latitude)) * math.cos(rad(b.latitude)) * math.pow(math.sin(dLon / 2), 2);
  return 2 * r * math.asin(math.sqrt(h.toDouble()));
}

/// The lengths a live share can be.
const liveLengths = [Duration(minutes: 15), Duration(hours: 1), Duration(hours: 8)];

class _Share {
  _Share(this.client, this.until);
  final MiscordClient client;
  final DateTime until;
  Position? sent;
  DateTime? sentAt;
  Timer? ends;
}

/// The live shares going from this device, by room: each sent where we are
/// as the location service says, at most every [every] unless we've moved
/// [far], until it runs out or is stopped (here, from the notification, or
/// from another device, which the next update finds).
class LiveLocations extends ChangeNotifier {
  LiveLocations(this.source) {
    source?.onStop = () => unawaited(stopAll());
  }

  final PositionSource? source;

  static const every = Duration(seconds: 15);
  static const far = 25.0;

  final _shares = <String, _Share>{};

  /// Rooms shared with, and until when.
  Map<String, DateTime> get sharing => {for (final e in _shares.entries) e.key: e.value.until};

  /// Starts sharing where we are with [roomId] for [length]; [text] goes in
  /// Android's notification. Throws [PositionUnavailable], or the
  /// server's refusal.
  Future<void> start(
    MiscordClient client,
    String roomId,
    Duration length, {
    required String text,
    String? description,
  }) async {
    final source = this.source;
    if (source == null) throw const PositionUnavailable("This device can't tell where it is.");
    // Where we are first: without a position, nothing's started.
    final here = await source.current();
    await client.startLiveLocation(roomId: roomId, forMs: BigInt.from(length.inMilliseconds), description: description);
    _shares[roomId]?.ends?.cancel();
    final share = _shares[roomId] = _Share(client, clock().add(length));
    share.ends = Timer(length, () => unawaited(stop(roomId)));
    if (_shares.length == 1) await source.watch(text, _moved);
    notifyListeners();
    await _send(roomId, share, here);
  }

  Future<void> stop(String roomId) async {
    final share = _shares.remove(roomId);
    if (share == null) return;
    share.ends?.cancel();
    if (_shares.isEmpty) await source?.unwatch();
    notifyListeners();
    try {
      await share.client.stopLiveLocation(roomId: roomId);
    } catch (e) {
      debugPrint('stopping live location in $roomId: $e');
    }
  }

  Future<void> stopAll() async {
    for (final room in [..._shares.keys]) {
      await stop(room);
    }
  }

  void _moved(Position at) {
    final now = clock();
    for (final MapEntry(key: room, value: share) in [..._shares.entries]) {
      final sent = share.sent, sentAt = share.sentAt;
      final due = sent == null || sentAt == null || now.difference(sentAt) >= every || metresBetween(sent, at) >= far;
      if (due) unawaited(_send(room, share, at));
    }
  }

  Future<void> _send(String roomId, _Share share, Position at) async {
    share
      ..sent = at
      ..sentAt = clock();
    try {
      final live = await share.client.sendLivePosition(
        roomId: roomId,
        latitude: at.latitude,
        longitude: at.longitude,
        accuracy: at.accuracy,
      );
      // Stopped elsewhere, or run out.
      if (!live && _shares[roomId] == share) await stop(roomId);
    } catch (e) {
      debugPrint('live location in $roomId: $e');
    }
  }
}

/// This device's live shares, one for the app.
final liveLocations = LiveLocations(PositionSource.here);
