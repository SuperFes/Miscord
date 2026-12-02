import 'package:flutter/foundation.dart';

import '../clock.dart';
import '../rust/api/timeline_types.dart' show ThreadEvent;
import '../rust/api/types.dart' show Mention;

/// What a thread has that we haven't read.
typedef ThreadNews = ({bool unread, int mentions});

const ThreadNews _nothing = (unread: false, mentions: 0);

/// Which of a channel's threads have replies we haven't read, as
/// Discord's bold threads and mention badges.
///
/// A thread is read up to the newer of its own read receipt and the
/// channel's as it was when the channel opened: reading a channel reads
/// its threads too (its receipt covers the whole room, so the server's
/// counts agree), but only from the next time it's opened, so replies that
/// come in while it's on screen still show until their thread is opened.
/// With no receipt at all, nothing shows: better quiet than every old
/// thread lit up. Mentions come from the inbox, the channel's only.
class ThreadReads extends ChangeNotifier {
  ThreadReads({required this.readAt, required this.me, this.mentions}) {
    reload();
  }

  /// Reads the channel's receipt and the mentions again, as when the
  /// channel's opened, and each thread's receipt as it's next asked about.
  void reload() {
    Future.sync(() => readAt(null)).then((at) {
      if (_disposed) return;
      _channel = at?.toInt();
      notifyListeners();
    }, onError: (Object e) => debugPrint('thread reads: $e'));
    if (mentions case final mentions?) {
      Future.sync(mentions).then((all) {
        if (_disposed) return;
        _mentions = all;
        notifyListeners();
      }, onError: (Object e) => debugPrint('thread mentions: $e'));
    }
    _asked.clear();
  }

  /// The mentions in the channel, from the inbox.
  final Future<List<Mention>> Function()? mentions;

  /// When we last read the channel (no root) or one thread, in milliseconds.
  final Future<BigInt?> Function(String? thread) readAt;

  /// Our user ID: our own replies are read.
  final String? me;

  int? _channel;
  final _threads = <String, int?>{};

  /// Threads whose receipt has been asked for since the last [reload].
  final _asked = <String>{};
  List<Mention> _mentions = const [];
  bool _disposed = false;

  /// What `root`'s thread has unread, its newest reply being `latest`.
  ThreadNews of(String root, ThreadEvent? latest) {
    if (_asked.add(root)) {
      _threads.putIfAbsent(root, () => null);
      Future.sync(() => readAt(root)).then((at) {
        if (_disposed || at == null) return;
        final ms = at.toInt();
        if (ms > (_threads[root] ?? 0)) {
          _threads[root] = ms;
          notifyListeners();
        }
      }, onError: (Object e) => debugPrint('thread read: $e'));
    }
    final thread = _threads[root];
    final channel = _channel;
    final read = thread == null || channel == null ? thread ?? channel : (thread > channel ? thread : channel);
    if (read == null) return _nothing;
    final unread = latest != null && latest.sender != me && latest.timestampMs.toInt() > read;
    final mentions = _mentions
        .where((m) => m.message.threadRoot == root && m.message.senderId != me && m.message.timestamp.toInt() > read)
        .length;
    return (unread: unread || mentions > 0, mentions: mentions);
  }

  /// We've just read `root`'s thread, before its receipt comes back.
  void read(String root) {
    final now = clock().millisecondsSinceEpoch;
    if ((_threads[root] ?? 0) >= now) return;
    _threads[root] = now;
    notifyListeners();
  }

  /// The channel's closed: what's still loading is dropped. Pages it was
  /// handed to may outlive it, so its listeners are kept, not disposed.
  void close() => _disposed = true;
}
