import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'appearance.dart';
import 'rust/api/client.dart';

/// Where the account keeps settings for all our devices.
abstract interface class AccountSettings {
  /// What's kept now, if anything, then every change from any device.
  Stream<String> watch();

  Future<void> save(String json);
}

/// Miscord's settings of one kind in the account's data.
class ClientAccountSettings implements AccountSettings {
  const ClientAccountSettings(this.client, this.kind);

  final MiscordClient client;
  final String kind;

  @override
  Stream<String> watch() => client.watchAccountSettings(kind: kind);

  @override
  Future<void> save(String json) => client.setAccountSettings(kind: kind, json: json);
}

/// The look follows the account, as Discord's does: a theme, accent or
/// shape picked on one device shows on the others (see
/// [Appearance.synced] for what's shared and what stays with a device).
class AppearanceSync {
  AppearanceSync(this.appearance, this.account, {this.wait = const Duration(seconds: 1)}) {
    _last = jsonEncode(appearance.synced);
    _sub = account.watch().listen(_arrived, onError: (Object e) => debugPrint('appearance sync: $e'));
    appearance.addListener(_changed);
  }

  /// The account's settings type for it.
  static const kind = 'com.miscord.appearance';

  final Appearance appearance;
  final AccountSettings account;

  /// How long changes settle before they're sent, so a slider dragged
  /// across sends one.
  final Duration wait;

  late final StreamSubscription<String> _sub;
  Timer? _sending;

  /// The synced settings as last sent or taken on, to send only changes.
  late String _last;
  bool _applying = false;

  Future<void> _arrived(String json) async {
    final Object? decoded;
    try {
      decoded = jsonDecode(json);
    } on FormatException {
      return;
    }
    if (decoded is! Map<String, Object?>) return;
    _sending?.cancel();
    _applying = true;
    try {
      await appearance.applySynced(decoded);
    } finally {
      _applying = false;
    }
    _last = jsonEncode(appearance.synced);
  }

  void _changed() {
    if (_applying) return;
    final now = jsonEncode(appearance.synced);
    if (now == _last) return;
    _sending?.cancel();
    _sending = Timer(wait, () async {
      final json = jsonEncode(appearance.synced);
      if (json == _last) return;
      _last = json;
      try {
        await account.save(json);
      } catch (e) {
        debugPrint('appearance sync: $e');
      }
    });
  }

  void dispose() {
    _sending?.cancel();
    _sub.cancel();
    appearance.removeListener(_changed);
  }
}
