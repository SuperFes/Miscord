import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'appearance_sync.dart' show AccountSettings;
import 'clock.dart';
import 'rust/api/client.dart';
import 'rust/api/timeline.dart' show ThreadList;
import 'rust/api/timeline_types.dart' show ThreadItem;
import 'timeline/thread_reads.dart';
import 'timeline/threads.dart' show threadTitleOf;

/// Threads followed longer ago than this without a reply drop out of the
/// channel list, as Discord's archive.
const followedActivity = Duration(days: 7);

/// Room ID to the roots of the threads we follow there, from the account's
/// list (`com.miscord.thread_follows`, kept by the Rust core).
Map<String, Set<String>> parseFollows(String json) {
  try {
    final rooms = (jsonDecode(json) as Map<String, dynamic>)['rooms'];
    if (rooms is! Map<String, dynamic>) return const {};
    return {
      for (final MapEntry(:key, :value) in rooms.entries)
        if (value is List) key: {...value.whereType<String>()},
    };
  } catch (e) {
    debugPrint('followed threads: $e');
    return const {};
  }
}

/// A thread we follow, as the channel list shows it under its channel.
typedef FollowedThread = ({String rootId, String title, ThreadNews news});

/// The threads we follow, with what's new in them, for the channel list.
/// A channel's threads load the first time it's asked about, and keep
/// current from sync after.
class FollowedThreads extends ChangeNotifier {
  FollowedThreads(this.client, AccountSettings account) {
    _sub = account.watch().listen((json) {
      _follows = parseFollows(json);
      notifyListeners();
    }, onError: (Object e) => debugPrint('followed threads: $e'));
  }

  /// The account's settings type for the list.
  static const kind = 'com.miscord.thread_follows';

  final MiscordClient client;
  late final StreamSubscription<String> _sub;
  Map<String, Set<String>> _follows = const {};
  final _rooms = <String, _Room>{};
  bool _disposed = false;

  /// What's new in a channel's threads, shared with the channel when it's
  /// open so both agree.
  ThreadReads readsFor(String roomId) => _rooms.putIfAbsent(roomId, () => _Room(this, roomId)).reads;

  /// `roomId` was read, here or on another device: its threads' reads
  /// are looked at again, if they've been loaded.
  void roomRead(String roomId) => _rooms[roomId]?.reads.reload();

  /// The followed threads in `roomId` with a reply lately, newest first.
  List<FollowedThread> of(String roomId) {
    final roots = _follows[roomId];
    if (roots == null || roots.isEmpty) return const [];
    final room = _rooms.putIfAbsent(roomId, () => _Room(this, roomId))..load();
    final since = clock().subtract(followedActivity).millisecondsSinceEpoch;
    return [
      for (final item in room.items)
        if (roots.contains(item.root.eventId) && (item.latest ?? item.root).timestampMs.toInt() >= since)
          (
            rootId: item.root.eventId,
            title: threadTitleOf(item.root.body),
            news: room.reads.of(item.root.eventId, item.latest),
          ),
    ];
  }

  /// Follows or unfollows a thread, showing it at once.
  Future<void> setFollowing(String roomId, String rootId, bool follow) async {
    _mark(roomId, rootId, follow);
    try {
      await client.setThreadFollowing(roomId: roomId, root: rootId, follow: follow);
    } catch (_) {
      _mark(roomId, rootId, !follow);
      rethrow;
    }
  }

  /// We replied in a thread, which follows it.
  void replied(String roomId, String rootId) => _mark(roomId, rootId, true);

  void _mark(String roomId, String rootId, bool follow) {
    final roots = {...?_follows[roomId]};
    if (!(follow ? roots.add(rootId) : roots.remove(rootId))) return;
    _follows = {..._follows, roomId: roots};
    notifyListeners();
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub.cancel();
    for (final room in _rooms.values) {
      room.close();
    }
    super.dispose();
  }
}

/// One channel's threads and reads.
class _Room {
  _Room(this.owner, this.roomId)
    : reads = ThreadReads(
        readAt: (thread) => owner.client.readAt(roomId: roomId, thread: thread),
        me: owner.client.userId(),
        mentions: () async => [
          for (final m in await owner.client.mentions())
            if (m.message.roomId == roomId) m,
        ],
      ) {
    reads.addListener(owner._changed);
  }

  final FollowedThreads owner;
  final String roomId;
  final ThreadReads reads;
  List<ThreadItem> items = const [];
  ThreadList? _list;
  StreamSubscription<List<ThreadItem>>? _sub;
  bool _loading = false;
  bool _closed = false;

  /// Loads the newest threads, once; followed ones further back are quiet.
  void load() {
    if (_loading) return;
    _loading = true;
    Future.sync(() => owner.client.openThreads(roomId: roomId))
        .then((list) async {
          if (_closed) return list.dispose();
          _list = list;
          _sub = list.watch().listen((all) {
            items = all;
            owner._changed();
          });
          await list.paginate();
        })
        .catchError((Object e) => debugPrint('followed threads in $roomId: $e'));
  }

  void close() {
    _closed = true;
    _sub?.cancel();
    _list?.dispose();
    reads.close();
  }
}

/// A thread to open, as from the channel list; whichever view of its room
/// is showing opens it, once.
/// The thread open beside its channel, for the channel list to highlight.
typedef ShownThread = ({String roomId, String rootId});

class ThreadRequest {
  ThreadRequest(this.roomId, this.rootId, this.title);

  final String roomId;
  final String rootId;
  final String title;

  /// Opened already.
  bool handled = false;
}
