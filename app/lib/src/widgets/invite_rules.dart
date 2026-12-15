/// Settings → Privacy → Who can invite you: anyone, only the people and
/// servers chosen, or nobody. Kept where the homeserver looks, so it can
/// turn the rest away; whatever it still lets through waits with the
/// message requests, quietly.
library;

import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';

class InviteRulesSection extends StatefulWidget {
  const InviteRulesSection({super.key, required this.client});

  final MiscordClient client;

  @override
  State<InviteRulesSection> createState() => _InviteRulesSectionState();
}

class _InviteRulesSectionState extends State<InviteRulesSection> {
  InviteRules? _rules;
  Object? _loadError;
  bool _saving = false;
  final _add = TextEditingController();
  String? _addError;

  @override
  void initState() {
    super.initState();
    widget.client.inviteRules().then(
      (r) {
        if (mounted) setState(() => _rules = r);
      },
      onError: (Object e) {
        if (mounted) setState(() => _loadError = e);
      },
    );
  }

  @override
  void dispose() {
    _add.dispose();
    super.dispose();
  }

  Future<void> _save(InviteRules rules) async {
    final before = _rules;
    setState(() {
      _rules = rules;
      _saving = true;
    });
    try {
      await widget.client.setInviteRules(mode: rules.mode, users: rules.users, servers: rules.servers);
    } catch (e) {
      if (!mounted) return;
      setState(() => _rules = before);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Couldn\'t change it: ${errorText(e)}')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// A person (`@name:server`) or a server, from what was typed.
  void _addTyped(InviteRules rules) {
    final text = _add.text.trim();
    if (text.isEmpty) return;
    final person = text.startsWith('@');
    if (person && !text.contains(':')) {
      setState(() => _addError = 'A person is @name:server.');
      return;
    }
    if (!person && (text.contains(' ') || text.contains('/'))) {
      setState(() => _addError = 'A server is its name, like example.org.');
      return;
    }
    setState(() => _addError = null);
    _add.clear();
    _save(
      InviteRules(
        mode: rules.mode,
        users: person ? {...rules.users, text}.toList() : rules.users,
        servers: person ? rules.servers : {...rules.servers, text.toLowerCase()}.toList(),
      ),
    );
  }

  Future<void> _addFriends(InviteRules rules) async {
    try {
      final list = await widget.client.watchServers().first;
      final friends = [
        for (final f in list.friends)
          if (f.standing == FriendStanding.friends) f.userId,
      ];
      if (!mounted) return;
      if (friends.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No friends to add yet.')));
        return;
      }
      await _save(InviteRules(mode: rules.mode, users: {...rules.users, ...friends}.toList(), servers: rules.servers));
    } catch (e) {
      debugPrint('invite rules: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Text detail(String text) => Text(text, style: TextStyle(color: c.textMuted, fontSize: 13));
    final rules = _rules;
    if (_loadError != null) return detail('Couldn\'t load it: ${errorText(_loadError!)}');
    if (rules == null) return const LinearProgressIndicator();
    final me = widget.client.userId() ?? '';
    final myServer = me.contains(':') ? me.substring(me.indexOf(':') + 1) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        detail(
          'Kept with your account, where your homeserver can turn other invites away before they reach you. '
          'Any it still lets through wait with your message requests, without a notification.',
        ),
        if (rules.mode == InviteMode.custom)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Another app set rules of its own. They stay as they are until you pick one of these.',
              key: const ValueKey('invite-custom'),
              style: TextStyle(color: c.warning, fontSize: 13),
            ),
          ),
        RadioGroup<InviteMode>(
          groupValue: rules.mode,
          onChanged: (m) {
            if (m == null || _saving) return;
            _save(
              InviteRules(
                mode: m,
                users: m == InviteMode.chosen ? rules.users : const [],
                servers: m == InviteMode.chosen ? rules.servers : const [],
              ),
            );
          },
          child: Column(
            children: [
              for (final (value, label, text) in [
                (InviteMode.anyone, 'Anyone', 'Strangers\' invites still wait apart, as message requests.'),
                (
                  InviteMode.chosen,
                  'Only people and servers I choose',
                  'Turned away by homeservers that have it (MSC4155); on others Miscord holds the rest back.',
                ),
                (
                  InviteMode.nobody,
                  'Nobody',
                  'No new DMs, servers or friend requests by invite. Your homeserver\'s admins still can.',
                ),
              ])
                RadioListTile<InviteMode>(
                  key: ValueKey('invite-${value.name}'),
                  value: value,
                  contentPadding: EdgeInsets.zero,
                  title: Text(label, style: TextStyle(color: c.text)),
                  subtitle: detail(text),
                ),
            ],
          ),
        ),
        if (rules.mode == InviteMode.chosen) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final u in rules.users)
                InputChip(
                  key: ValueKey('invite-allowed-$u'),
                  avatar: const Icon(Icons.person_rounded, size: 16),
                  label: Text(u),
                  onDeleted: () =>
                      _save(InviteRules(mode: rules.mode, users: [...rules.users]..remove(u), servers: rules.servers)),
                ),
              for (final s in rules.servers)
                InputChip(
                  key: ValueKey('invite-allowed-$s'),
                  avatar: const Icon(Icons.dns_rounded, size: 16),
                  label: Text(s == '*' ? 'Every server' : 'Everyone on $s'),
                  onDeleted: () =>
                      _save(InviteRules(mode: rules.mode, users: rules.users, servers: [...rules.servers]..remove(s))),
                ),
              if (rules.users.isEmpty && rules.servers.isEmpty) detail('Nobody yet: add someone below.'),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('invite-add'),
            controller: _add,
            decoration: InputDecoration(
              isDense: true,
              hintText: '@name:example.org or example.org',
              errorText: _addError,
              suffixIcon: IconButton(
                tooltip: 'Add',
                icon: const Icon(Icons.add_rounded),
                onPressed: () => _addTyped(rules),
              ),
            ),
            onSubmitted: (_) => _addTyped(rules),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              TextButton.icon(
                key: const ValueKey('invite-add-friends'),
                onPressed: _saving ? null : () => _addFriends(rules),
                icon: const Icon(Icons.group_rounded, size: 18),
                label: const Text('Add my friends'),
              ),
              if (myServer != null && !rules.servers.contains(myServer))
                TextButton.icon(
                  key: const ValueKey('invite-add-my-server'),
                  onPressed: _saving
                      ? null
                      : () => _save(
                          InviteRules(mode: rules.mode, users: rules.users, servers: [...rules.servers, myServer]),
                        ),
                  icon: const Icon(Icons.dns_rounded, size: 18),
                  label: Text('Everyone on $myServer'),
                ),
            ],
          ),
        ],
      ],
    );
  }
}
