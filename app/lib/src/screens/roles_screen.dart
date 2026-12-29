import 'package:material_ui/material_ui.dart';

import '../connections.dart' show linkedAccountIcon, linkedAccountSite, linkedRoleKinds;
import '../media.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../widgets/roles.dart' show serverRoleColor;
import '../widgets/server_setup.dart' show FieldLabel;
import 'profile_editor.dart' show AccentPicker, UnsavedBar;
import '../errors.dart';
import '../l10n.dart';
import '../streamer_mode.dart';

/// What each permission is called, and what it lets a role do.
Map<Permission, (String, String)> get permissionInfo => <Permission, (String, String)>{
  Permission.sendMessages: (words.sendMessages, words.postInTextChannels),
  Permission.addReactions: (words.addReactions, words.reactToMessagesWithEmoji),
  Permission.connectVoice: (words.connect, words.joinVoiceChannels),
  Permission.prioritySpeaker: (words.prioritySpeaker, words.everyoneElseInACallIs),
  Permission.invite: (words.createInvite, words.inviteNewPeopleToTheServer),
  Permission.mentionEveryone: (words.mentionRoom, words.notifyEveryoneInAChannelAt),
  Permission.manageMessages: (words.manageMessages, words.deleteOtherPeoplesMessages),
  Permission.manageChannels: (words.manageChannels, words.createRenameAndDeleteChannelsAnd),
  Permission.manageEvents: (words.manageEvents, words.scheduleTheServersEventsAndChange),
  Permission.kick: (words.kickMembers, words.removePeopleFromChannelsAndThe),
  Permission.ban: (words.banMembers, words.removePeopleForGood),
  Permission.manageRoles: (words.manageRoles, words.createAndChangeRolesAndHand),
  Permission.administrator: (words.administrator, words.everyPermissionAndPowerOverEverything),
};

/// A server's roles, most senior first: create, reorder and open one.
class RolesScreen extends StatefulWidget {
  const RolesScreen({super.key, required this.client, required this.serverId});

  final MiscordClient client;
  final String serverId;

  @override
  State<RolesScreen> createState() => _RolesScreenState();
}

class _RolesScreenState extends State<RolesScreen> {
  ServerRoles? _roles;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final roles = await widget.client.serverRoles(serverId: widget.serverId);
      if (mounted) setState(() => _roles = roles);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _toast(String message) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _create() async {
    final name = await showDialog<String>(context: context, builder: (_) => const _NewRoleDialog());
    if (name == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final id = await widget.client.saveRole(
        serverId: widget.serverId,
        name: name,
        permissions: const [
          Permission.sendMessages,
          Permission.addReactions,
          Permission.connectVoice,
          Permission.invite,
        ],
      );
      await _load();
      final role = _roles?.roles.where((r) => r.id == id).firstOrNull;
      if (role != null && mounted) await _open(role);
    } catch (e) {
      _toast(words.couldntCreateTheRole(errorText(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(ServerRole role) async {
    await Navigator.of(context).push(
      mediaRoute<void>(
        context,
        (_) => RoleEditor(
          client: widget.client,
          serverId: widget.serverId,
          role: role,
          canManage: _roles?.canManage ?? false,
        ),
      ),
    );
    await _load();
  }

  Future<void> _reorder(int from, int to) async {
    final roles = _roles;
    if (roles == null) return;
    final ranked = roles.roles.where((r) => !r.everyone).toList();
    ranked.insert(to, ranked.removeAt(from));
    setState(() => _roles = ServerRoles(roles: [...ranked, ...roles.roles.where((r) => r.everyone)], canManage: true));
    try {
      await widget.client.reorderRoles(serverId: widget.serverId, seniorFirst: [for (final r in ranked) r.id]);
    } catch (e) {
      _toast(words.couldntReorderTheRoles(errorText(e)));
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final roles = _roles;
    final Widget body;
    if (_error != null) {
      body = Center(
        child: Text('Couldn\'t load the roles: $_error', style: TextStyle(color: c.textMuted)),
      );
    } else if (roles == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final ranked = roles.roles.where((r) => !r.everyone).toList();
      final everyone = roles.roles.where((r) => r.everyone).firstOrNull;
      body = Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                sliver: SliverList.list(
                  children: [
                    Text(context.l.useRolesToGroupTheServers, style: TextStyle(color: c.textMuted, fontSize: 14)),
                    const SizedBox(height: 16),
                    if (everyone != null)
                      _RoleTile(
                        role: everyone,
                        subtitle: context.l.defaultPermissionsForEveryMember,
                        onTap: () => _open(everyone),
                      ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(child: FieldLabel('Roles — ${ranked.length}')),
                        if (roles.canManage)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
                              onPressed: _busy ? null : _create,
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: Text(context.l.createRole),
                            ),
                          ),
                      ],
                    ),
                    if (ranked.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text(context.l.noRolesYet, style: TextStyle(color: c.textFaint)),
                        ),
                      )
                    else if (roles.canManage)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          context.l.dragToOrderThemHigherRoles,
                          style: TextStyle(color: c.textFaint, fontSize: 12),
                        ),
                      ),
                  ],
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                sliver: SliverReorderableList(
                  itemCount: ranked.length,
                  onReorderItem: _reorder,
                  itemBuilder: (context, i) {
                    final role = ranked[i];
                    final count = role.members.length;
                    return Padding(
                      key: ValueKey(role.id),
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _RoleTile(
                        role: role,
                        subtitle: context.l.nMembers(count),
                        onTap: () => _open(role),
                        handle: roles.canManage && ranked.length > 1
                            ? ReorderableDragStartListener(
                                index: i,
                                child: MouseRegion(
                                  cursor: SystemMouseCursors.grab,
                                  child: Icon(Icons.drag_indicator_rounded, color: c.textFaint),
                                ),
                              )
                            : null,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(backgroundColor: c.sidebar, foregroundColor: c.text, title: Text(context.l.roles)),
      body: body,
    );
  }
}

class _RoleTile extends StatelessWidget {
  const _RoleTile({required this.role, required this.subtitle, required this.onTap, this.handle});

  final ServerRole role;
  final String subtitle;
  final VoidCallback onTap;
  final Widget? handle;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = serverRoleColor(context, role);
    return Material(
      color: c.sidebar,
      shape: context.shapes.surface(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Row(
            children: [
              if (handle case final handle?) ...[handle, const SizedBox(width: 8)],
              role.everyone
                  ? Icon(Icons.groups_rounded, size: 22, color: c.textMuted)
                  : Icon(Icons.shield_rounded, size: 22, color: color),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      role.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: role.everyone ? c.text : color,
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    Text(subtitle, style: TextStyle(color: c.textMuted, fontSize: 12)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: c.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _NewRoleDialog extends StatefulWidget {
  const _NewRoleDialog();

  @override
  State<_NewRoleDialog> createState() => _NewRoleDialogState();
}

class _NewRoleDialogState extends State<_NewRoleDialog> {
  final _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    if (_name.text.trim().isNotEmpty) Navigator.pop(context, _name.text.trim());
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.l.createRole),
    content: SizedBox(
      width: 360,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FieldLabel(context.l.roleName),
          TextField(
            controller: _name,
            autofocus: true,
            maxLength: 100,
            decoration: InputDecoration(counterText: '', hintText: context.l.moderator),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
      FilledButton(onPressed: _name.text.trim().isEmpty ? null : _submit, child: Text(context.l.create)),
    ],
  );
}

/// One role: its name, colour and permissions, and who has it.
class RoleEditor extends StatefulWidget {
  const RoleEditor({
    super.key,
    required this.client,
    required this.serverId,
    required this.role,
    required this.canManage,
  });

  final MiscordClient client;
  final String serverId;
  final ServerRole role;
  final bool canManage;

  @override
  State<RoleEditor> createState() => _RoleEditorState();
}

class _RoleEditorState extends State<RoleEditor> {
  late ServerRole _saved = widget.role;
  final _name = TextEditingController();
  final _colorText = TextEditingController();
  String? _color;
  bool _mentionable = false;
  bool _pickable = false;
  String? _linked;
  late Set<Permission> _permissions;
  bool _saving = false;

  /// The server's members by user ID, for names and avatars.
  Map<String, Member> _people = {};

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
    _reset();
    _loadPeople();
  }

  @override
  void dispose() {
    _name.dispose();
    _colorText.dispose();
    super.dispose();
  }

  Future<void> _loadPeople() async {
    try {
      final groups = await widget.client.members(roomId: widget.serverId, serverId: widget.serverId);
      if (!mounted) return;
      setState(
        () => _people = {
          for (final g in groups)
            for (final m in g.members) m.userId: m,
        },
      );
    } catch (e) {
      debugPrint('members: $e');
    }
  }

  void _reset() {
    _name.text = _saved.name;
    _color = _saved.color;
    _colorText.text = _color ?? '';
    _mentionable = _saved.mentionable;
    _pickable = _saved.pickable;
    _linked = _saved.linked;
    _permissions = _saved.permissions.toSet();
  }

  void _toast(String message) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));

  bool get _everyone => _saved.everyone;
  String get _nameValue => _name.text.trim();
  bool get _dirty =>
      (!_everyone && _nameValue.isNotEmpty && _nameValue != _saved.name) ||
      (!_everyone && _color != _saved.color) ||
      (!_everyone && _mentionable != _saved.mentionable) ||
      (!_everyone && _pickable != _saved.pickable) ||
      (!_everyone && _linked != _saved.linked) ||
      !_samePermissions;
  bool get _samePermissions =>
      _permissions.length == _saved.permissions.length && _permissions.containsAll(_saved.permissions);

  Future<void> _save() async {
    setState(() => _saving = true);
    final name = _nameValue.isEmpty ? _saved.name : _nameValue;
    final permissions = [
      for (final p in Permission.values)
        if (_permissions.contains(p)) p,
    ];
    try {
      await widget.client.saveRole(
        serverId: widget.serverId,
        roleId: _saved.id,
        name: name,
        color: _color,
        permissions: permissions,
      );
      if (!_everyone && _mentionable != _saved.mentionable) {
        await widget.client.setRoleMentionable(serverId: widget.serverId, roleId: _saved.id, mentionable: _mentionable);
      }
      if (!_everyone && _pickable != _saved.pickable) {
        await widget.client.setRolePickable(serverId: widget.serverId, roleId: _saved.id, pickable: _pickable);
      }
      if (!_everyone && _linked != _saved.linked) {
        await widget.client.setRoleLinked(serverId: widget.serverId, roleId: _saved.id, linked: _linked);
      }
      if (!mounted) return;
      setState(() {
        _saved = ServerRole(
          id: _saved.id,
          name: _everyone ? _saved.name : name,
          color: _everyone ? null : _color,
          permissions: permissions,
          members: _saved.members,
          everyone: _everyone,
          mentionable: _mentionable,
          linked: _everyone ? null : _linked,
          pickable: !_everyone && _pickable,
        );
        _reset();
      });
    } catch (e) {
      _toast(context.l.couldntSaveTheRole(errorText(e)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _setMembers(List<String> users, bool has) async {
    if (users.isEmpty) return;
    final before = _saved;
    final members = {...before.members};
    has ? members.addAll(users) : members.removeAll(users);
    setState(() => _saved = _withMembers(before, members.toList()..sort()));
    try {
      await widget.client.setRoleMembers(serverId: widget.serverId, roleId: before.id, userIds: users, has: has);
    } catch (e) {
      if (mounted) setState(() => _saved = _withMembers(_saved, before.members));
      _toast(words.couldntChangeWhoHasTheRole(errorText(e)));
    }
  }

  ServerRole _withMembers(ServerRole r, List<String> members) => ServerRole(
    id: r.id,
    name: r.name,
    color: r.color,
    permissions: r.permissions,
    members: members,
    everyone: r.everyone,
    mentionable: r.mentionable,
    linked: r.linked,
    pickable: r.pickable,
  );

  Future<void> _addMembers() async {
    final people = _people.values.where((m) => !_saved.members.contains(m.userId)).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final chosen = await showDialog<List<String>>(
      context: context,
      builder: (_) => PickMembersDialog(title: context.l.addMembersTo(_saved.name), people: people),
    );
    if (chosen != null) await _setMembers(chosen, true);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(context.l.delete(_saved.name)),
        content: Text(context.l.everyoneWithItLosesItAnd),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: Text(context.l.cancel)),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: context.colors.mention),
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(context.l.delete2),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await widget.client.deleteRole(serverId: widget.serverId, roleId: _saved.id);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      _toast(words.couldntDeleteTheRole(errorText(e)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final edit = widget.canManage && !_saving;
    final preview = parseHexColor(_color) ?? c.textMuted;
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(
        backgroundColor: c.sidebar,
        foregroundColor: c.text,
        title: Text(_everyone ? '@everyone' : context.l.editRole(_saved.name)),
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 96),
                  children: [
                    if (!_everyone) ...[
                      FieldLabel(context.l.roleName),
                      TextField(
                        controller: _name,
                        enabled: edit,
                        maxLength: 100,
                        decoration: InputDecoration(
                          counterText: '',
                          prefixIcon: Icon(Icons.shield_rounded, size: 18, color: preview),
                        ),
                      ),
                      const SizedBox(height: 20),
                      FieldLabel(context.l.roleColour),
                      Text(context.l.membersTakeTheColourOfTheir, style: TextStyle(color: c.textMuted, fontSize: 13)),
                      const SizedBox(height: 8),
                      AccentPicker(
                        enabled: edit,
                        value: _color,
                        text: _colorText,
                        noneLabel: context.l.noColour,
                        onChanged: (hex) => setState(() => _color = hex),
                      ),
                      const SizedBox(height: 20),
                      _PermissionSwitch(
                        title: context.l.allowAnyoneToMentionThisRole,
                        subtitle: context.l.mentioningItNotifiesEveryoneWhoHas,
                        value: _mentionable,
                        onChanged: edit ? (on) => setState(() => _mentionable = on) : null,
                      ),
                      const SizedBox(height: 20),
                      _PermissionSwitch(
                        key: const ValueKey('role-pickable'),
                        title: context.l.membersCanPickThisRole,
                        subtitle: context.l.membersCanPickThisRoleAbout,
                        value: _pickable,
                        onChanged: edit ? (on) => setState(() => _pickable = on) : null,
                      ),
                      const SizedBox(height: 20),
                      FieldLabel(context.l.linkedRole),
                      Text(context.l.linkedRoleAbout, style: TextStyle(color: c.textMuted, fontSize: 13)),
                      const SizedBox(height: 8),
                      DropdownButton<String?>(
                        key: const ValueKey('role-linked'),
                        value: _linked,
                        onChanged: edit ? (kind) => setState(() => _linked = kind) : null,
                        items: [
                          DropdownMenuItem(value: null, child: Text(context.l.linkedRoleNone)),
                          for (final kind in linkedRoleKinds)
                            DropdownMenuItem(
                              value: kind.name,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(linkedAccountIcon(kind), size: 18),
                                  const SizedBox(width: 8),
                                  Text(context.l.linkedRoleFor(linkedAccountSite(kind))),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 28),
                    ],
                    FieldLabel(words.permissions2),
                    Text(
                      _everyone ? context.l.whatEveryMemberOfTheServer : context.l.matrixGivesEachPersonOnePower,
                      style: TextStyle(color: c.textMuted, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    for (final entry in permissionInfo.entries)
                      if (!_everyone ||
                          (entry.key != Permission.administrator && entry.key != Permission.prioritySpeaker))
                        _PermissionSwitch(
                          title: entry.value.$1,
                          subtitle: entry.value.$2,
                          value: _permissions.contains(entry.key),
                          onChanged: edit
                              ? (on) =>
                                    setState(() => on ? _permissions.add(entry.key) : _permissions.remove(entry.key))
                              : null,
                        ),
                    if (!_everyone) ...[
                      const SizedBox(height: 28),
                      Row(
                        children: [
                          Expanded(child: FieldLabel('Members — ${_saved.members.length}')),
                          if (widget.canManage)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 36)),
                                onPressed: _addMembers,
                                icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                                label: Text(context.l.addMembers),
                              ),
                            ),
                        ],
                      ),
                      if (_saved.members.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Text(context.l.nobodyHasThisRoleYet, style: TextStyle(color: c.textFaint)),
                        ),
                      for (final id in _saved.members)
                        _RoleMember(
                          userId: id,
                          member: _people[id],
                          color: preview,
                          onRemove: widget.canManage ? () => _setMembers([id], false) : null,
                        ),
                      if (widget.canManage) ...[
                        const SizedBox(height: 32),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: c.mention,
                              side: BorderSide(color: c.mention),
                            ),
                            icon: const Icon(Icons.delete_outline_rounded, size: 18),
                            label: Text(context.l.deleteRole),
                            onPressed: _delete,
                          ),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
          ),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            left: 16,
            right: 16,
            bottom: _dirty ? 16 : -80,
            child: UnsavedBar(dirty: _dirty, saving: _saving, onReset: () => setState(_reset), onSave: _save),
          ),
        ],
      ),
    );
  }
}

class _PermissionSwitch extends StatelessWidget {
  const _PermissionSwitch({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: SwitchListTile(
        value: value,
        onChanged: onChanged,
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        title: Text(
          title,
          style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(subtitle, style: TextStyle(color: c.textMuted, fontSize: 12)),
      ),
    );
  }
}

class _RoleMember extends StatelessWidget {
  const _RoleMember({required this.userId, required this.member, required this.color, this.onRemove});

  final String userId;
  final Member? member;
  final Color color;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final name = member?.name ?? userId;
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          Avatar(userId: userId, name: name, mxc: member?.avatarUrl, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: name,
                    style: TextStyle(color: color, fontWeight: FontWeight.w600),
                  ),
                  if (member != null)
                    TextSpan(
                      text: '  $userId',
                      style: TextStyle(color: c.textFaint, fontSize: 12),
                    ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (onRemove case final remove?)
            IconButton(
              tooltip: context.l.removeFromRole,
              onPressed: remove,
              icon: Icon(Icons.close_rounded, size: 18, color: c.textMuted),
            ),
        ],
      ),
    );
  }
}

/// Picks some of `people`, with a search box; returns their user IDs.
class PickMembersDialog extends StatefulWidget {
  const PickMembersDialog({super.key, required this.title, required this.people});

  final String title;
  final List<Member> people;

  @override
  State<PickMembersDialog> createState() => _PickMembersDialogState();
}

class _PickMembersDialogState extends State<PickMembersDialog> {
  final _search = TextEditingController();
  final _chosen = <String>{};

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final term = _search.text.trim().toLowerCase();
    final shown = widget.people
        .where((m) => term.isEmpty || m.name.toLowerCase().contains(term) || m.userId.toLowerCase().contains(term))
        .toList();
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 400,
        height: 420,
        child: Column(
          children: [
            TextField(
              controller: _search,
              autofocus: true,
              decoration: InputDecoration(
                hintText: context.l.searchMembers,
                prefixIcon: Icon(Icons.search_rounded, size: 18, color: c.textMuted),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: shown.isEmpty
                  ? Center(
                      child: Text(
                        widget.people.isEmpty ? context.l.everyoneAlreadyHasIt : context.l.nobodyMatches,
                        style: TextStyle(color: c.textFaint),
                      ),
                    )
                  : ListView(
                      children: [
                        for (final m in shown)
                          CheckboxListTile(
                            value: _chosen.contains(m.userId),
                            onChanged: (on) =>
                                setState(() => on == true ? _chosen.add(m.userId) : _chosen.remove(m.userId)),
                            controlAffinity: ListTileControlAffinity.trailing,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                            secondary: Avatar(userId: m.userId, name: m.name, mxc: m.avatarUrl, size: 32),
                            title: Text(m.name, style: TextStyle(color: c.text)),
                            subtitle: Text(
                              streamerId(context, m.userId),
                              style: TextStyle(color: c.textFaint, fontSize: 12),
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
        FilledButton(
          onPressed: _chosen.isEmpty ? null : () => Navigator.pop(context, _chosen.toList()),
          child: Text(_chosen.length > 1 ? context.l.add4(_chosen.length) : context.l.add2),
        ),
      ],
    );
  }
}
