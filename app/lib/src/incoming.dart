import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'links.dart';
import 'timeline/uploads.dart';

/// What other apps hand Miscord: a Matrix link opened from a browser or
/// another app, or something shared to it from a phone's share sheet.
sealed class Incoming {
  const Incoming();
}

class IncomingLink extends Incoming {
  const IncomingLink(this.link);

  final MatrixLink link;
}

/// Text, files or both, shared from another app. [roomId] is set when it
/// was shared straight to a conversation (a Direct Share target), and
/// [account] when that conversation is another account's than the open one.
class IncomingShare extends Incoming {
  const IncomingShare({this.text, this.files = const [], this.roomId, this.account});

  final String? text;
  final List<PendingUpload> files;
  final String? roomId;

  /// Which of [Accounts] it's for, when said.
  final String? account;

  bool get isEmpty => (text?.trim().isEmpty ?? true) && files.isEmpty;

  IncomingShare to(String roomId, {String? account}) =>
      IncomingShare(text: text, files: files, roomId: roomId, account: account);

  /// From the platform's `{text, subject, files: [{path, name}], room}`.
  /// The subject is a page's title beside its link, so it's only used when
  /// there's nothing else.
  static IncomingShare fromMap(Map<Object?, Object?> map) {
    final text = map['text'] as String?;
    final subject = map['subject'] as String?;
    final files = [
      for (final f in (map['files'] as List<Object?>?) ?? const [])
        if (f is Map && f['path'] is String) PendingUpload.file(f['path'] as String, name: f['name'] as String?),
    ];
    final hasText = text != null && text.trim().isNotEmpty;
    final (account, room) = ShareTarget.parseId(map['room'] as String?);
    return IncomingShare(
      text: hasText ? text : (files.isEmpty ? subject : null),
      files: files,
      roomId: room,
      account: account,
    );
  }
}

/// Reads [Incoming]s from the platform (`miscord/incoming`), holding them
/// until someone signed in is there to take them.
class IncomingHub {
  IncomingHub._();

  static final instance = IncomingHub._();

  static const _channel = MethodChannel('miscord/incoming');

  final _waiting = <Incoming>[];
  ValueChanged<Incoming>? _listener;
  bool _started = false;

  /// Starts listening, and takes what arrived before (such as the link
  /// that launched the app).
  Future<void> start() async {
    if (_started) return;
    _started = true;
    _channel.setMethodCallHandler((call) async => _receive(call.method, call.arguments));
    try {
      final early = await _channel.invokeListMethod<Object?>('take') ?? const [];
      for (final item in early) {
        if (item case {'kind': final String kind, 'value': final Object? value}) _receive(kind, value);
      }
    } on MissingPluginException {
      // Platforms that hand us nothing.
    } catch (e) {
      debugPrint('incoming: $e');
    }
  }

  void _receive(String kind, Object? value) {
    final Incoming? item = switch ((kind, value)) {
      ('link', final String href) => switch (MatrixLink.parse(href)) {
        final link? => IncomingLink(link),
        null => null,
      },
      ('share', final Map<Object?, Object?> map) => IncomingShare.fromMap(map),
      _ => null,
    };
    if (item == null || (item is IncomingShare && item.isEmpty)) return;
    deliver(item);
  }

  /// Hands [item] to the listener, or keeps it for the next one: from the
  /// platform, or from within the app (the log, sent from settings).
  void deliver(Incoming item) {
    final listener = _listener;
    if (listener == null) {
      _waiting.add(item);
    } else {
      listener(item);
    }
  }

  /// Sends everything incoming to [listener], starting with what waited.
  /// Returns a function that stops it.
  VoidCallback listen(ValueChanged<Incoming> listener) {
    _listener = listener;
    final waiting = [..._waiting];
    _waiting.clear();
    waiting.forEach(listener);
    return () {
      if (_listener == listener) _listener = null;
    };
  }

  /// The conversations offered in the share sheet (Android's Direct Share):
  /// the latest first.
  Future<void> setShareTargets(List<ShareTarget> targets) async {
    try {
      await _channel.invokeMethod<void>('setShareTargets', [for (final t in targets) t.toMap()]);
    } on MissingPluginException {
      // Nowhere to show them.
    } catch (e) {
      debugPrint('share targets: $e');
    }
  }
}

/// A conversation offered in the share sheet.
class ShareTarget {
  const ShareTarget({
    required this.roomId,
    required this.name,
    this.server,
    required this.color,
    this.icon,
    this.account,
    this.accountLabel,
  });

  final String roomId;

  /// Which of [Accounts] it's in, with more than one signed in.
  final String? account;

  /// Whose it is, said beside it: the account's user ID.
  final String? accountLabel;

  /// Its shortcut's ID: the room's, after its account's and a space when
  /// there's one (room IDs have no spaces).
  String get id => account == null ? roomId : '$account $roomId';

  /// The account and room of a shortcut's [id].
  static (String?, String?) parseId(String? id) {
    if (id == null) return (null, null);
    final space = id.indexOf(' ');
    return space < 0 ? (null, id) : (id.substring(0, space), id.substring(space + 1));
  }

  /// "Mira", "#general".
  final String name;

  /// The server a channel is in.
  final String? server;

  /// For the letter drawn when there's no [icon].
  final Color color;

  /// A PNG of the room's picture.
  final Uint8List? icon;

  Map<String, Object?> toMap() => {
    'id': id,
    'room': roomId,
    'name': name,
    'long': [name, ?server, ?accountLabel].join(' · '),
    'letter': _letter,
    'color': color.toARGB32(),
    'icon': icon,
  };

  String get _letter {
    final bare = name.startsWith('#') ? (server ?? name.substring(1)) : name;
    return bare.isEmpty ? '#' : String.fromCharCodes(bare.runes.take(1)).toUpperCase();
  }

  @override
  bool operator ==(Object other) =>
      other is ShareTarget &&
      other.roomId == roomId &&
      other.account == account &&
      other.accountLabel == accountLabel &&
      other.name == name &&
      other.server == server &&
      other.color == color &&
      other.icon == icon;

  @override
  int get hashCode => Object.hash(roomId, account, accountLabel, name, server, color, icon);
}

/// Shares picked for a room, waiting for its message box to take them.
final stagedShares = ValueNotifier<Map<String, IncomingShare>>(const {});

void stageShare(IncomingShare share) {
  final room = share.roomId;
  if (room == null) return;
  stagedShares.value = {...stagedShares.value, room: share};
}

/// The share waiting for [roomId], if any, which is then no longer waiting.
IncomingShare? takeStagedShare(String roomId) {
  final share = stagedShares.value[roomId];
  if (share != null) stagedShares.value = {...stagedShares.value}..remove(roomId);
  return share;
}
