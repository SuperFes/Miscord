import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'errors.dart';
import 'rust/api/client.dart';
import 'theme.dart';

/// The people the signed-in account has blocked: Matrix's ignore list, so
/// the homeserver stops sending their messages and invites, and nothing of
/// theirs notifies, in every client. For every screen that offers it.
class Blocking extends ValueNotifier<Set<String>> {
  Blocking() : super(const {});

  MiscordClient? _client;
  StreamSubscription<List<String>>? _feed;

  /// Follows `client`'s list, from now on.
  void attach(MiscordClient client) {
    _feed?.cancel();
    _client = client;
    value = const {};
    _feed = client.watchBlocked().listen(
      (list) => value = list.toSet(),
      onError: (Object e) => debugPrint('blocked: $e'),
    );
  }

  /// Stops following `client`, if it's the one followed.
  void detach(MiscordClient client) {
    if (!identical(_client, client)) return;
    _feed?.cancel();
    _feed = null;
    _client = null;
    value = const {};
  }

  bool has(String userId) => value.contains(userId);

  /// Whether `userId` can be blocked from here: someone else, while signed in.
  bool canBlock(String userId) => _client != null && userId != _client!.userId();

  Future<void> block(String userId) async {
    await _client!.blockUser(userId: userId);
    value = {...value, userId};
  }

  Future<void> unblock(String userId) async {
    await _client!.unblockUser(userId: userId);
    value = {...value}..remove(userId);
  }
}

final blocking = Blocking();

/// Blocks `userId` once confirmed, or unblocks them; says what went wrong.
Future<void> toggleBlock(BuildContext context, String userId, String name) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (blocking.has(userId)) {
    try {
      await blocking.unblock(userId);
      messenger?.showSnackBar(SnackBar(content: Text('Unblocked $name.')));
    } catch (e) {
      messenger?.showSnackBar(SnackBar(content: Text('Couldn\'t unblock $name: ${errorText(e)}')));
    }
    return;
  }
  final ok =
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          backgroundColor: dialog.colors.sidebar,
          title: Text('Block $name?'),
          content: const SizedBox(
            width: 400,
            child: Text(
              'Their messages and invites won\'t reach you, anywhere you sign in, and nothing of theirs will '
              'notify you. They aren\'t told. You can unblock them in Settings → Privacy.',
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Cancel')),
            FilledButton(
              key: const ValueKey('confirm-block'),
              style: FilledButton.styleFrom(backgroundColor: dialog.colors.mention),
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Block'),
            ),
          ],
        ),
      ) ??
      false;
  if (!ok) return;
  try {
    await blocking.block(userId);
    messenger?.showSnackBar(SnackBar(content: Text('Blocked $name.')));
  } catch (e) {
    messenger?.showSnackBar(SnackBar(content: Text('Couldn\'t block $name: ${errorText(e)}')));
  }
}
