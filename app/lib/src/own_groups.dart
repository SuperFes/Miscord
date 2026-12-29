/// Groups of our own for a server's channels, where we can't arrange its
/// categories: a bridged Slack workspace, say, whose own sections don't
/// come across. Only we see them, on every device, kept in our account
/// data (`com.miscord.channel_groups`) by server.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' hide Category;

import 'appearance_sync.dart' show AccountSettings;
import 'rust/api/types.dart';
import 'server_folders.dart' show newFolderId;

@immutable
class OwnGroup {
  const OwnGroup({required this.id, required this.name, this.rooms = const []});

  final String id;
  final String name;

  /// Its channels, by room ID.
  final List<String> rooms;

  OwnGroup copyWith({String? name, List<String>? rooms}) =>
      OwnGroup(id: id, name: name ?? this.name, rooms: rooms ?? this.rooms);

  Map<String, Object?> toJson() => {'id': id, 'name': name, 'rooms': rooms};

  static OwnGroup? fromJson(Object? json) => switch (json) {
    {'id': final String id, 'name': final String name} when id.isNotEmpty => OwnGroup(
      id: id,
      name: name,
      rooms: [
        for (final r in switch (json['rooms']) {
          final List<Object?> list => list,
          _ => const <Object?>[],
        })
          if (r is String) r,
      ],
    ),
    _ => null,
  };

  @override
  bool operator ==(Object other) =>
      other is OwnGroup && other.id == id && other.name == name && listEquals(other.rooms, rooms);

  @override
  int get hashCode => Object.hash(id, name, Object.hashAll(rooms));
}

/// A group's category ID in the channel list, which no space has.
const ownGroupPrefix = 'own-group:';

bool isOwnGroup(String categoryId) => categoryId.startsWith(ownGroupPrefix);

String? ownGroupId(String categoryId) => isOwnGroup(categoryId) ? categoryId.substring(ownGroupPrefix.length) : null;

Map<String, List<OwnGroup>> parseOwnGroups(String json) {
  final Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException {
    return const {};
  }
  final servers = switch (decoded) {
    {'servers': final Map<String, Object?> servers} => servers,
    _ => const <String, Object?>{},
  };
  return {
    for (final MapEntry(:key, :value) in servers.entries)
      if (value is List<Object?>) key: [for (final g in value.map(OwnGroup.fromJson)) ?g],
  };
}

String encodeOwnGroups(Map<String, List<OwnGroup>> groups) => jsonEncode({
  'servers': {
    for (final MapEntry(:key, :value) in groups.entries)
      if (value.isNotEmpty) key: [for (final g in value) g.toJson()],
  },
});

/// [server] with [groups] laid over it: each group a category after the
/// loose channels and before the server's own, its channels taken from
/// wherever they were, in the server's order. Channels that have gone
/// are left out of their group.
Server withOwnGroups(Server server, List<OwnGroup> groups) {
  if (groups.isEmpty) return server;
  final grouped = {for (final g in groups) ...g.rooms};
  final all = [...server.channels, ...server.categories.expand((c) => c.channels)];
  return Server(
    spaceId: server.spaceId,
    name: server.name,
    avatarUrl: server.avatarUrl,
    channels: [...server.channels.where((c) => !grouped.contains(c.roomId))],
    categories: [
      for (final g in groups)
        () {
          final mine = g.rooms.toSet();
          final channels = [...all.where((c) => mine.contains(c.roomId))];
          return Category(
            spaceId: '$ownGroupPrefix${g.id}',
            name: g.name,
            channels: channels,
            unread: Unread(
              notifications: channels.fold(BigInt.zero, (n, c) => n + c.unread.notifications),
              highlights: channels.fold(BigInt.zero, (n, c) => n + c.unread.highlights),
              hasUnread: channels.any((c) => c.unread.hasUnread),
            ),
            canManage: false,
            private: false,
          );
        }(),
      for (final cat in server.categories)
        Category(
          spaceId: cat.spaceId,
          name: cat.name,
          channels: [...cat.channels.where((c) => !grouped.contains(c.roomId))],
          unread: cat.unread,
          canManage: cat.canManage,
          private: cat.private,
        ),
    ],
    unread: server.unread,
    muted: server.muted,
    canManage: server.canManage,
    canInvite: server.canInvite,
    shareable: server.shareable,
    joinRequests: server.joinRequests,
    bannerUrl: server.bannerUrl,
    accentColor: server.accentColor,
    welcomeChannel: server.welcomeChannel,
    tagline: server.tagline,
    hasGuide: server.hasGuide,
    memberCount: server.memberCount,
    movedTo: server.movedTo,
  );
}

/// The account's groups, by server, followed as any of our devices
/// changes them; a change shows at once and goes back if it can't be kept.
class OwnGroups extends ValueNotifier<Map<String, List<OwnGroup>>> {
  OwnGroups(this.account) : super(const {}) {
    _sub = account.watch().listen(
      (json) => value = parseOwnGroups(json),
      onError: (Object e) => debugPrint('channel groups: $e'),
    );
  }

  static const kind = 'com.miscord.channel_groups';

  final AccountSettings account;
  late final StreamSubscription<String> _sub;

  List<OwnGroup> of(String server) => value[server] ?? const [];

  Future<void> _change(String server, List<OwnGroup> groups) async {
    final before = value;
    final after = {...value, server: groups};
    value = after;
    try {
      await account.save(encodeOwnGroups(after));
    } catch (_) {
      if (identical(value, after)) value = before;
      rethrow;
    }
  }

  /// Puts [room] in the group [group], out of any other; in none when null.
  Future<void> place(String server, String room, String? group) => _change(server, [
    for (final g in of(server)) g.copyWith(rooms: [...g.rooms.where((r) => r != room), if (g.id == group) room]),
  ]);

  /// A new group called [name], with [room] in it, out of any other.
  Future<void> create(String server, String name, {String? room}) {
    final id = newFolderId();
    return _change(server, [
      for (final g in of(server)) room == null ? g : g.copyWith(rooms: [...g.rooms.where((r) => r != room)]),
      OwnGroup(id: id, name: name, rooms: [?room]),
    ]);
  }

  Future<void> rename(String server, String group, String name) =>
      _change(server, [for (final g in of(server)) g.id == group ? g.copyWith(name: name) : g]);

  /// The group goes; its channels go back where the server has them.
  Future<void> ungroup(String server, String group) => _change(server, [...of(server).where((g) => g.id != group)]);

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
