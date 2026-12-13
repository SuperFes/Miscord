/// A channel's permissions for each role, over what the roles allow across
/// the server, as Discord's channel permission overrides. Matrix gives each
/// person one power level per channel, so what's allowed for one role is
/// allowed for the roles above it too; the page says when that happens.
library;

import 'package:material_ui/material_ui.dart';

import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../widgets/avatar.dart' show parseHexColor;
import 'profile_editor.dart' show UnsavedBar;
import 'roles_screen.dart' show permissionInfo;
import '../errors.dart';

/// What a channel says about one permission for one role.
enum OverrideState { deny, inherit, allow }

/// The permissions a channel can change: a text channel's or a voice one's.
List<Permission> channelPermissions({required bool voice}) => [
  if (voice) Permission.connectVoice,
  Permission.sendMessages,
  Permission.addReactions,
  Permission.mentionEveryone,
  Permission.manageMessages,
  Permission.manageChannels,
];

class ChannelPermissionsScreen extends StatefulWidget {
  const ChannelPermissionsScreen({
    super.key,
    required this.client,
    required this.serverId,
    required this.channelId,
    required this.channelName,
    this.voice = false,
  });

  final MiscordClient client;
  final String serverId;
  final String channelId;
  final String channelName;
  final bool voice;

  @override
  State<ChannelPermissionsScreen> createState() => _ChannelPermissionsScreenState();
}

class _ChannelPermissionsScreenState extends State<ChannelPermissionsScreen> {
  List<ServerRole>? _roles;
  Object? _error;
  bool _canEdit = false;
  bool _saving = false;

  /// Role ID → permission → state, as saved and as edited.
  Map<String, Map<Permission, OverrideState>> _saved = {};
  Map<String, Map<Permission, OverrideState>> _edited = {};

  /// The role being looked at; `@everyone` to begin with, as on Discord.
  String? _role;

  List<OverrideWarning> _warnings = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final (roles, overrides) = await (
        widget.client.serverRoles(serverId: widget.serverId),
        widget.client.channelOverrides(channelId: widget.channelId),
      ).wait;
      if (!mounted) return;
      final saved = {
        for (final o in overrides.overrides)
          o.roleId: {for (final p in o.allow) p: OverrideState.allow, for (final p in o.deny) p: OverrideState.deny},
      };
      setState(() {
        // @everyone first, then most senior first.
        _roles = [...roles.roles.where((r) => r.everyone), ...roles.roles.where((r) => !r.everyone)];
        _canEdit = overrides.canEdit && roles.canManage;
        _saved = saved;
        _edited = _copy(saved);
        _role = _roles!.first.id;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  static Map<String, Map<Permission, OverrideState>> _copy(Map<String, Map<Permission, OverrideState>> m) => {
    for (final e in m.entries) e.key: {...e.value},
  };

  OverrideState _state(Map<String, Map<Permission, OverrideState>> m, String role, Permission p) =>
      m[role]?[p] ?? OverrideState.inherit;

  bool get _dirty {
    final roles = {..._saved.keys, ..._edited.keys};
    return roles.any((r) => Permission.values.any((p) => _state(_saved, r, p) != _state(_edited, r, p)));
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final overrides = [
      for (final MapEntry(key: role, value: states) in _edited.entries)
        ChannelOverride(
          roleId: role,
          allow: [
            for (final p in Permission.values)
              if (states[p] == OverrideState.allow) p,
          ],
          deny: [
            for (final p in Permission.values)
              if (states[p] == OverrideState.deny) p,
          ],
        ),
    ];
    try {
      final warnings = await widget.client.setChannelOverrides(
        serverId: widget.serverId,
        channelId: widget.channelId,
        overrides: overrides,
      );
      if (!mounted) return;
      setState(() {
        _saved = _copy(_edited);
        _warnings = warnings;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Couldn\'t save the permissions: ${errorText(e)}')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _roleName(String id) => _roles?.where((r) => r.id == id).firstOrNull?.name ?? 'A role';

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final roles = _roles;
    final Widget body;
    if (_error != null) {
      body = Center(
        child: Text('Couldn\'t load the permissions: $_error', style: TextStyle(color: c.textMuted)),
      );
    } else if (roles == null) {
      body = const Center(child: CircularProgressIndicator());
    } else {
      final role = _role!;
      final edit = _canEdit && !_saving;
      body = Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 96),
            children: [
              Text(
                'Change what a role can do in this channel, over what it can do across the server. Matrix gives each '
                'person one power level here, so allowing something for a role allows it for the roles above it, and '
                'denying it denies the roles below.',
                style: TextStyle(color: c.textMuted, fontSize: 13),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final r in roles)
                    ChoiceChip(
                      avatar: Icon(Icons.shield_rounded, size: 16, color: parseHexColor(r.color) ?? c.textMuted),
                      label: Text(
                        _edited[r.id]?.values.any((s) => s != OverrideState.inherit) ?? false ? '${r.name} •' : r.name,
                      ),
                      selected: r.id == role,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _role = r.id),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              for (final p in channelPermissions(voice: widget.voice))
                _OverrideRow(
                  title: permissionInfo[p]!.$1,
                  subtitle: permissionInfo[p]!.$2,
                  value: _state(_edited, role, p),
                  onChanged: edit ? (s) => setState(() => (_edited[role] ??= {})[p] = s) : null,
                ),
              if (!_canEdit)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'You don\'t have permission to change this.',
                    style: TextStyle(color: c.textFaint, fontSize: 12),
                  ),
                ),
              for (final w in _warnings)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline_rounded, size: 18, color: c.warning),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${_roleName(w.roleId)} can still ${permissionInfo[w.permission]!.$1.toLowerCase()} here, '
                          'because a role below it can.',
                          style: TextStyle(color: c.warning, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(
        backgroundColor: c.sidebar,
        foregroundColor: c.text,
        title: Text('Permissions — ${widget.channelName}'),
      ),
      body: Stack(
        children: [
          Positioned.fill(child: body),
          AnimatedPositioned(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            left: 16,
            right: 16,
            bottom: _dirty ? 16 : -80,
            child: UnsavedBar(
              dirty: _dirty,
              saving: _saving,
              onReset: () => setState(() => _edited = _copy(_saved)),
              onSave: _save,
            ),
          ),
        ],
      ),
    );
  }
}

/// One permission: deny it, leave it to the role, or allow it.
class _OverrideRow extends StatelessWidget {
  const _OverrideRow({required this.title, required this.subtitle, required this.value, this.onChanged});

  final String title;
  final String subtitle;
  final OverrideState value;
  final ValueChanged<OverrideState>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget choice(OverrideState state, IconData icon, Color color, String tooltip) {
      final selected = value == state;
      return Tooltip(
        message: tooltip,
        child: InkWell(
          customBorder: context.shapes.control(),
          onTap: onChanged == null ? null : () => onChanged!(state),
          child: Container(
            width: 36,
            height: 32,
            decoration: ShapeDecoration(
              color: selected ? color.withValues(alpha: 0.85) : Colors.transparent,
              shape: context.shapes.control(),
            ),
            child: Icon(icon, size: 18, color: selected ? c.onAccent : c.textMuted),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                ),
                Text(subtitle, style: TextStyle(color: c.textMuted, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.all(2),
            decoration: ShapeDecoration(color: c.sidebar, shape: context.shapes.control()),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                choice(OverrideState.deny, Icons.close_rounded, c.mention, 'Deny'),
                choice(OverrideState.inherit, Icons.horizontal_rule_rounded, c.textFaint, 'As the role has it'),
                choice(OverrideState.allow, Icons.check_rounded, c.online, 'Allow'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
