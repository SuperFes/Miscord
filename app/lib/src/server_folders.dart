import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'appearance_sync.dart' show AccountSettings;
import 'rust/api/types.dart' show Server;

/// Discord's server folders: servers grouped on the rail, with a name and
/// a colour, kept in our account data (`com.miscord.server_folders`) so
/// every device of ours has them. A folder sits where the first of its
/// servers is in the server order (MSC3230's, which Element keeps too), so
/// Element's list and ours agree on everything but the grouping.
@immutable
class ServerFolder {
  const ServerFolder({required this.id, this.name, this.color, required this.servers});

  final String id;

  /// What it's called; unnamed shows its servers' names.
  final String? name;

  /// 0xRRGGBB, or null for the accent.
  final int? color;

  /// Space IDs, in the folder's own order.
  final List<String> servers;

  ServerFolder copyWith({
    String? name,
    int? color,
    List<String>? servers,
    bool clearName = false,
    bool clearColor = false,
  }) => ServerFolder(
    id: id,
    name: clearName ? null : name ?? this.name,
    color: clearColor ? null : color ?? this.color,
    servers: servers ?? this.servers,
  );

  Map<String, Object?> toJson() => {'id': id, 'name': ?name, 'color': ?color, 'servers': servers};

  static ServerFolder? fromJson(Object? json) {
    if (json case {'id': final String id, 'servers': final List<Object?> servers}) {
      final name = json['name'];
      final color = json['color'];
      return ServerFolder(
        id: id,
        name: name is String && name.trim().isNotEmpty ? name.trim() : null,
        color: color is int && color >= 0 && color <= 0xFFFFFF ? color : null,
        servers: [...servers.whereType<String>().toSet()],
      );
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is ServerFolder &&
      other.id == id &&
      other.name == name &&
      other.color == color &&
      listEquals(other.servers, servers);

  @override
  int get hashCode => Object.hash(id, name, color, Object.hashAll(servers));
}

/// The folders in the account data's JSON; a server is in one folder at
/// most, the first that lists it.
List<ServerFolder> parseFolders(String json) {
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
  final seen = <String>{};
  final ids = <String>{};
  return [
    for (final f in list.map(ServerFolder.fromJson))
      if (f != null && ids.add(f.id)) f.copyWith(servers: [...f.servers.where(seen.add)]),
  ];
}

String encodeFolders(List<ServerFolder> folders) => jsonEncode({
  'folders': [for (final f in folders) f.toJson()],
});

/// A new folder's ID.
String newFolderId() => '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${Random().nextInt(1 << 20)}';

/// Folders with `server` taken out of whichever it's in; a folder left
/// with fewer than two goes, as Discord's do.
List<ServerFolder> foldersWithout(List<ServerFolder> folders, String server) => [
  for (final f in folders)
    if (!f.servers.contains(server))
      f
    else if (f.servers.length > 2)
      f.copyWith(servers: [...f.servers]..remove(server)),
];

/// `dragged` dropped on `onto`: into `onto`'s folder just after it, or a
/// new folder of the two, `onto` first.
List<ServerFolder> foldersMerging(List<ServerFolder> folders, String dragged, String onto, {String? id}) {
  if (dragged == onto) return folders;
  final into = folderOf(folders, onto);
  if (into != null) {
    final at = into.servers.indexOf(onto);
    return foldersWithServerIn(folders, dragged, into.id, before: into.servers.elementAtOrNull(at + 1));
  }
  return [
    ...foldersWithout(folders, dragged),
    ServerFolder(id: id ?? newFolderId(), servers: [onto, dragged]),
  ];
}

/// `server` moved into folder `folderId`, just before `before` there, or
/// last.
List<ServerFolder> foldersWithServerIn(List<ServerFolder> folders, String server, String folderId, {String? before}) {
  // Taken out first, though not so its own folder goes, if that's where
  // it's going.
  final rest = [
    for (final f in folders)
      if (f.id == folderId) f.copyWith(servers: [...f.servers]..remove(server)) else ...foldersWithout([f], server),
  ];
  return [
    for (final f in rest)
      if (f.id != folderId)
        f
      else
        f.copyWith(
          servers: [...f.servers]
            ..insert(switch (before == null ? -1 : f.servers.indexOf(before)) {
              -1 => f.servers.length,
              final at => at,
            }, server),
        ),
  ];
}

/// The folder `server` is in.
ServerFolder? folderOf(List<ServerFolder> folders, String server) {
  for (final f in folders) {
    if (f.servers.contains(server)) return f;
  }
  return null;
}

/// One thing on the rail: a server, or a folder of them.
sealed class RailItem {
  const RailItem();

  /// The first of its servers in the server order, which it's placed by.
  String get anchor;

  /// Who it is on the rail: a server's ID, or `folder:` and the folder's.
  String get key;

  /// Its servers, in the server order.
  List<String> get inOrder;
}

class RailServer extends RailItem {
  const RailServer(this.server);

  final Server server;

  @override
  String get anchor => server.spaceId;

  @override
  String get key => server.spaceId;

  @override
  List<String> get inOrder => [server.spaceId];
}

class RailFolder extends RailItem {
  const RailFolder(this.folder, this.servers, this.inOrder);

  final ServerFolder folder;

  /// The ones we're in, in the folder's order.
  final List<Server> servers;

  @override
  final List<String> inOrder;

  @override
  String get anchor => inOrder.first;

  @override
  String get key => 'folder:${folder.id}';
}

/// The rail top to bottom: `servers` in their order, each folder where its
/// first server is. Servers we've left stay listed in their folder, but
/// aren't shown.
List<RailItem> railItems(List<Server> servers, List<ServerFolder> folders) {
  final byId = {for (final s in servers) s.spaceId: s};
  final folderOfServer = <String, ServerFolder>{
    for (final f in folders.reversed)
      for (final id in f.servers) id: f,
  };
  final placed = <String>{};
  final items = <RailItem>[];
  for (final s in servers) {
    final f = folderOfServer[s.spaceId];
    if (f == null) {
      items.add(RailServer(s));
    } else if (placed.add(f.id)) {
      items.add(
        RailFolder(
          f,
          [for (final id in f.servers) ?byId[id]],
          [
            for (final s in servers)
              if (folderOfServer[s.spaceId]?.id == f.id) s.spaceId,
          ],
        ),
      );
    }
  }
  return items;
}

/// The account's folders, followed as any of our devices changes them;
/// a change shows at once and goes back if it can't be kept.
class ServerFolders extends ValueNotifier<List<ServerFolder>> {
  ServerFolders(this.account) : super(const []) {
    _sub = account.watch().listen(
      (json) => value = parseFolders(json),
      onError: (Object e) => debugPrint('server folders: $e'),
    );
  }

  /// The account's settings type for them.
  static const kind = 'com.miscord.server_folders';

  final AccountSettings account;
  late final StreamSubscription<String> _sub;

  Future<void> change(List<ServerFolder> folders) async {
    final before = value;
    value = folders;
    try {
      await account.save(encodeFolders(folders));
    } catch (_) {
      if (identical(value, folders)) value = before;
      rethrow;
    }
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

/// Which folders are open on this device, which is this device's to say.
final openFolders = ValueNotifier<Set<String>>(const {});

const _openKey = 'open_server_folders';

Future<void> loadOpenFolders() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    openFolders.value = {...?prefs.getStringList(_openKey)};
  } catch (e) {
    debugPrint('server folders: $e');
  }
}

Future<void> setFolderOpen(String id, bool open) async {
  openFolders.value = open ? {...openFolders.value, id} : ({...openFolders.value}..remove(id));
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_openKey, openFolders.value.toList());
  } catch (e) {
    debugPrint('server folders: $e');
  }
}

/// Which channel categories are collapsed on this device, kept so they stay
/// that way when the list is left and after a restart.
final collapsedCategories = ValueNotifier<Set<String>>(const {});

const _collapsedKey = 'collapsed_categories';
var _collapsedLoaded = false;

/// Reads [collapsedCategories] once.
Future<void> loadCollapsedCategories() async {
  if (_collapsedLoaded) return;
  _collapsedLoaded = true;
  try {
    final prefs = await SharedPreferences.getInstance();
    collapsedCategories.value = {...?prefs.getStringList(_collapsedKey), ...collapsedCategories.value};
  } catch (e) {
    debugPrint('collapsed categories: $e');
  }
}

Future<void> toggleCategory(String id) async {
  final now = {...collapsedCategories.value};
  if (!now.remove(id)) now.add(id);
  collapsedCategories.value = now;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_collapsedKey, now.toList());
  } catch (e) {
    debugPrint('collapsed categories: $e');
  }
}

@visibleForTesting
void resetCollapsedCategories() {
  _collapsedLoaded = false;
  collapsedCategories.value = const {};
}

/// Forums whose followed posts are shown under them in the channel list.
/// They're folded away until opened, so a busy forum doesn't take over the
/// list; this device remembers which were opened.
final openedForums = ValueNotifier<Set<String>>(const {});

const _openedForumsKey = 'opened_forums';
var _openedForumsLoaded = false;

/// Reads [openedForums] once.
Future<void> loadOpenedForums() async {
  if (_openedForumsLoaded) return;
  _openedForumsLoaded = true;
  try {
    final prefs = await SharedPreferences.getInstance();
    openedForums.value = {...?prefs.getStringList(_openedForumsKey), ...openedForums.value};
  } catch (e) {
    debugPrint('opened forums: $e');
  }
}

Future<void> toggleForum(String id) async {
  final now = {...openedForums.value};
  if (!now.remove(id)) now.add(id);
  openedForums.value = now;
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_openedForumsKey, now.toList());
  } catch (e) {
    debugPrint('opened forums: $e');
  }
}

@visibleForTesting
void resetOpenedForums() {
  _openedForumsLoaded = false;
  openedForums.value = const {};
}
