/// Folders for direct messages and rooms, as Telegram's: filters of your
/// own on Home (Work, Family, Bots), each the conversations put in it by
/// hand plus, if asked, every one-to-one DM, group DM or room, less those
/// muted or read. Kept in our account data (`com.miscord.chat_folders`) so
/// every device of ours has them; which one is open is this device's.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'appearance_sync.dart' show AccountSettings;
import 'rust/api/types.dart';
import 'server_folders.dart' show newFolderId;
import 'widgets/channel_list.dart' show isUnread;

/// The kinds of conversation a folder can take in whole.
enum ChatKind {
  /// One-to-one DMs.
  people,

  /// Group DMs.
  groups,

  /// Rooms in no server.
  rooms,
}

/// What a folder leaves out, even of those put in by hand.
enum ChatExclusion { muted, read }

@immutable
class ChatFolder {
  const ChatFolder({
    required this.id,
    required this.name,
    this.emoji,
    this.rooms = const [],
    this.kinds = const {},
    this.exclude = const {},
  });

  /// The most folders, as Telegram's.
  static const most = 20;

  final String id;
  final String name;

  /// Shown before its name.
  final String? emoji;

  /// Conversations put in by hand.
  final List<String> rooms;

  /// Whole kinds of conversation it takes.
  final Set<ChatKind> kinds;
  final Set<ChatExclusion> exclude;

  /// Whether [room] is in it; [kind] is what sort of conversation it is.
  bool has(RoomSummary room, ChatKind kind) {
    if (!rooms.contains(room.roomId) && !kinds.contains(kind)) return false;
    if (exclude.contains(ChatExclusion.muted) && room.notify == NotifyLevel.mute) return false;
    if (exclude.contains(ChatExclusion.read) && !unread(room)) return false;
    return true;
  }

  ChatFolder copyWith({
    String? name,
    String? emoji,
    bool clearEmoji = false,
    List<String>? rooms,
    Set<ChatKind>? kinds,
    Set<ChatExclusion>? exclude,
  }) => ChatFolder(
    id: id,
    name: name ?? this.name,
    emoji: clearEmoji ? null : emoji ?? this.emoji,
    rooms: rooms ?? this.rooms,
    kinds: kinds ?? this.kinds,
    exclude: exclude ?? this.exclude,
  );

  /// With [room] put in by hand, or taken out.
  ChatFolder withRoom(String room, bool inIt) =>
      copyWith(rooms: inIt ? [...rooms.where((r) => r != room), room] : [...rooms.where((r) => r != room)]);

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'emoji': ?emoji,
    'rooms': rooms,
    if (kinds.isNotEmpty)
      'kinds': [
        for (final k in ChatKind.values)
          if (kinds.contains(k)) k.name,
      ],
    if (exclude.isNotEmpty)
      'exclude': [
        for (final e in ChatExclusion.values)
          if (exclude.contains(e)) e.name,
      ],
  };

  static ChatFolder? fromJson(Object? json) {
    if (json case {'id': final String id, 'name': final String name} when name.trim().isNotEmpty) {
      final emoji = json['emoji'];
      Set<T> named<T extends Enum>(Object? list, List<T> values) => {
        if (list is List)
          for (final n in list) ?values.where((v) => v.name == n).firstOrNull,
      };
      return ChatFolder(
        id: id,
        name: name.trim(),
        emoji: emoji is String && emoji.trim().isNotEmpty ? emoji.trim() : null,
        rooms: [
          ...{...?(json['rooms'] as List?)?.whereType<String>()},
        ],
        kinds: named(json['kinds'], ChatKind.values),
        exclude: named(json['exclude'], ChatExclusion.values),
      );
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is ChatFolder &&
      other.id == id &&
      other.name == name &&
      other.emoji == emoji &&
      listEquals(other.rooms, rooms) &&
      setEquals(other.kinds, kinds) &&
      setEquals(other.exclude, exclude);

  @override
  int get hashCode => Object.hash(
    id,
    name,
    emoji,
    Object.hashAll(rooms),
    Object.hashAllUnordered(kinds),
    Object.hashAllUnordered(exclude),
  );
}

/// Whether [room] shows as unread, or has a mention waiting.
bool unread(RoomSummary room) => isUnread(true, room.unread, room.notify) || room.unread.highlights > BigInt.zero;

/// A new folder, with a fresh ID.
ChatFolder newChatFolder(String name) => ChatFolder(id: newFolderId(), name: name);

List<ChatFolder> parseChatFolders(String json) {
  final Object? decoded;
  try {
    decoded = jsonDecode(json);
  } on FormatException {
    return const [];
  }
  final list = switch (decoded) {
    {'folders': final List<Object?> folders} => folders,
    _ => const <Object?>[],
  };
  final ids = <String>{};
  return [
    for (final f in list.map(ChatFolder.fromJson))
      if (f != null && ids.add(f.id)) f,
  ].take(ChatFolder.most).toList();
}

String encodeChatFolders(List<ChatFolder> folders) => jsonEncode({
  'folders': [for (final f in folders) f.toJson()],
});

/// The account's folders, followed as any of our devices changes them; a
/// change shows at once and goes back if it can't be kept.
class ChatFolders extends ValueNotifier<List<ChatFolder>> {
  ChatFolders(this.account) : super(const []) {
    _sub = account.watch().listen(
      (json) => value = parseChatFolders(json),
      onError: (Object e) => debugPrint('chat folders: $e'),
    );
  }

  static const kind = 'com.miscord.chat_folders';

  final AccountSettings account;
  late final StreamSubscription<String> _sub;

  Future<void> change(List<ChatFolder> folders) async {
    final before = value;
    value = folders;
    try {
      await account.save(encodeChatFolders(folders));
    } catch (_) {
      if (identical(value, folders)) value = before;
      rethrow;
    }
  }

  /// [folder] kept: in its place, or added last.
  Future<void> put(ChatFolder folder) =>
      change([for (final f in value) f.id == folder.id ? folder : f, if (!value.any((f) => f.id == folder.id)) folder]);

  Future<void> remove(String id) => change([...value.where((f) => f.id != id)]);

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

/// The folder open on Home on this device; none for every conversation.
final openChatFolder = ValueNotifier<String?>(null);

const _openKey = 'open_chat_folder';

Future<void> loadOpenChatFolder() async {
  try {
    openChatFolder.value = (await SharedPreferences.getInstance()).getString(_openKey);
  } catch (e) {
    debugPrint('chat folders: $e');
  }
}

Future<void> setOpenChatFolder(String? id) async {
  openChatFolder.value = id;
  try {
    final prefs = await SharedPreferences.getInstance();
    if (id == null) {
      await prefs.remove(_openKey);
    } else {
      await prefs.setString(_openKey, id);
    }
  } catch (e) {
    debugPrint('chat folders: $e');
  }
}
