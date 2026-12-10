import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../rust/api/client.dart';
import '../rust/api/identity.dart' as identity;
import '../session_store.dart';
import '../theme.dart';

/// Where the identity key is kept, and how a new one is made: the device's
/// keychain and the core's, or a test's stand-ins.
class IdentityKeys {
  const IdentityKeys({required this.read, required this.write, required this.make, required this.publicOf});

  final Future<String?> Function() read;
  final Future<void> Function(String key) write;
  final String Function() make;
  final String? Function(String key) publicOf;

  static final device = IdentityKeys(
    read: Accounts.identityKey,
    write: Accounts.setIdentityKey,
    make: identity.newIdentityKey,
    publicOf: (key) => identity.identityPublicOf(key: key),
  );
}

/// Choosing which of this device's accounts show they're the same person:
/// each chosen one publishes a claim signed by one identity key, kept on
/// this device. One left out shows nothing that ties it to the others.
class LinkedAccountsSection extends StatefulWidget {
  const LinkedAccountsSection({super.key, required this.accounts, required this.clientOf, this.keys});

  final List<AccountInfo> accounts;
  final MiscordClient? Function(String account) clientOf;
  final IdentityKeys? keys;

  @override
  State<LinkedAccountsSection> createState() => _LinkedAccountsSectionState();
}

class _LinkedAccountsSectionState extends State<LinkedAccountsSection> {
  IdentityKeys get _keys => widget.keys ?? IdentityKeys.device;

  /// Each account's published key, by account; null while unknown.
  final Map<String, String?> _published = {};
  String? _ours;
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final key = await _keys.read();
    _ours = key == null ? null : _keys.publicOf(key);
    await Future.wait([
      for (final a in widget.accounts)
        if (widget.clientOf(a.id) case final client?)
          client.ownIdentity().then((k) => _published[a.id] = k).catchError((Object _) => null),
    ]);
    if (mounted) setState(() => _loading = false);
  }

  bool _linked(AccountInfo a) => _ours != null && _published[a.id] == _ours;

  Future<void> _set(AccountInfo account, bool on) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      var key = await _keys.read();
      if (key == null) {
        key = _keys.make();
        await _keys.write(key);
        _ours = _keys.publicOf(key);
      }
      final linked = {
        for (final a in widget.accounts)
          if (a.id == account.id ? on : (_linked(a) || _pending == a.id)) a,
      };
      // With fewer than two, there's nothing to link: take every claim down.
      final publish = linked.length >= 2 ? linked : <AccountInfo>{};
      for (final a in widget.accounts) {
        final client = widget.clientOf(a.id);
        if (client == null) continue;
        if (publish.contains(a)) {
          await client.linkIdentity(key: key, others: [for (final o in publish) if (o.id != a.id) o.userId]);
          _published[a.id] = _ours;
        } else if (_published[a.id] != null) {
          await client.unlinkIdentity();
          _published[a.id] = null;
        }
      }
      // Chosen, but waiting for a second account.
      if (linked.length == 1) _pending = linked.single.id;
      if (linked.length != 1) _pending = null;
    } catch (e) {
      _error = errorText(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The one account chosen so far, before there's another to link it to.
  String? _pending;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'LINKED ACCOUNTS',
          style: TextStyle(color: c.textFaint, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
        ),
        const SizedBox(height: 8),
        Text(
          'Show that accounts are the same person. Each one you pick shows the others on its profile, signed with '
          'a key kept on this device, and a new account can ask back into the old one\'s direct messages. An '
          'account you leave off shows nothing that ties it to the others.',
          style: TextStyle(color: c.textMuted, height: 1.4),
        ),
        const SizedBox(height: 4),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Center(child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))),
          )
        else
          for (final a in widget.accounts)
            Builder(
              builder: (context) {
                final running = widget.clientOf(a.id) != null;
                final other = _published[a.id] != null && !_linked(a);
                final subtitle = !running
                    ? 'Open it once to link it'
                    : other
                    ? 'Linked with a key that isn\'t on this device; turning it on links it with this one\'s'
                    : _pending == a.id
                    ? 'Pick another to link it to'
                    : null;
                return SwitchListTile(
                  key: ValueKey('link-${a.id}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    a.name == null ? a.userId : '${a.name} (${a.userId})',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.text),
                  ),
                  subtitle: subtitle == null ? null : Text(subtitle, style: TextStyle(color: c.textMuted)),
                  value: _linked(a) || _pending == a.id,
                  onChanged: _busy || !running ? null : (on) => _set(a, on),
                );
              },
            ),
        if (_error case final error?) Text(error, style: TextStyle(color: c.mention)),
      ],
    );
  }
}
