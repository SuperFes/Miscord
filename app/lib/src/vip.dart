import 'package:material_ui/material_ui.dart';

import 'errors.dart';
import 'rust/api/client.dart';

/// The signed-in account's VIPs: people and conversations that always get
/// through, even muted, in quiet hours, paused or busy. Each is a push rule
/// at the top of the account's, so the homeserver pushes them to every
/// device, and the list is kept in the account. For every screen that
/// offers it.
class Vips extends ValueNotifier<Set<String>> {
  Vips() : super(const {});

  MiscordClient? _client;

  /// Follows `client`'s list, from now on.
  void attach(MiscordClient client) {
    _client = client;
    value = const {};
    refresh();
  }

  /// Reads the list again, as another device may have changed it.
  Future<void> refresh() async {
    final client = _client;
    if (client == null) return;
    try {
      final s = await client.vipSettings();
      if (identical(client, _client)) value = {...s.people, ...s.rooms};
    } catch (e) {
      debugPrint('vips: $e');
    }
  }

  /// Stops following `client`, if it's the one followed.
  void detach(MiscordClient client) {
    if (!identical(_client, client)) return;
    _client = null;
    value = const {};
  }

  bool has(String id) => value.contains(id);

  /// Whether `id` can be made a VIP from here: anyone but us, while signed in.
  bool canSet(String id) => _client != null && id != _client!.userId();

  Future<void> set(String id, bool on) async {
    final before = value;
    // Shown at once; put back if the homeserver says no.
    value = on ? {...value, id} : ({...value}..remove(id));
    try {
      await _client!.setVip(id: id, on_: on);
    } catch (_) {
      value = before;
      rethrow;
    }
  }
}

final vips = Vips();

/// Makes `id` (a person, or a conversation) a VIP or not, saying so.
Future<void> toggleVip(BuildContext context, String id, String name) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final on = !vips.has(id);
  try {
    await vips.set(id, on);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(on ? '$name always gets through now, even muted or paused.' : '$name is no longer a VIP.'),
      ),
    );
  } catch (e) {
    messenger?.showSnackBar(SnackBar(content: Text('Couldn\'t change $name: ${errorText(e)}')));
  }
}
