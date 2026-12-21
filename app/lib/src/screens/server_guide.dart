import 'package:material_ui/material_ui.dart';

import '../media.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../timeline/room_view.dart' show RoomHeader;
import '../widgets/avatar.dart';
import '../widgets/server_counts.dart';
import '../errors.dart';
import '../l10n.dart';

/// Discord's Server Guide: what a server shows newcomers first, its splash
/// (or banner) behind its name and tagline, a welcome, its rules, and the
/// channels to start in.
class ServerGuideView extends StatefulWidget {
  const ServerGuideView({
    super.key,
    required this.client,
    required this.server,
    required this.onOpenChannel,
    this.onEdit,
    this.onBack,
  });

  final MiscordClient client;
  final Server server;
  final ValueChanged<Channel> onOpenChannel;

  /// Edits the guide, for those who may; returns once it's saved.
  final Future<void> Function()? onEdit;
  final VoidCallback? onBack;

  @override
  State<ServerGuideView> createState() => _ServerGuideViewState();
}

class _ServerGuideViewState extends State<ServerGuideView> {
  ServerLook? _look;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ServerGuideView old) {
    super.didUpdateWidget(old);
    final s = widget.server;
    if (old.server.spaceId != s.spaceId || old.server.hasGuide != s.hasGuide || old.server.tagline != s.tagline) {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final look = await widget.client.serverLook(serverId: widget.server.spaceId);
      if (mounted) setState(() => _look = look);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _edit() async {
    await widget.onEdit?.call();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final look = _look;
    return Container(
      color: c.chat,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RoomHeader(
            name: context.l.serverGuide2,
            icon: Icons.signpost_outlined,
            onBack: widget.onBack,
            actions: [
              if (widget.onEdit != null)
                IconButton(
                  tooltip: context.l.editGuide,
                  icon: Icon(Icons.edit_outlined, color: c.textMuted),
                  onPressed: _edit,
                ),
            ],
          ),
          Expanded(
            child: look == null
                ? Center(
                    child: _error == null
                        ? const CircularProgressIndicator()
                        : Text('Couldn\'t load the guide: $_error', style: TextStyle(color: c.textMuted)),
                  )
                : _GuideBody(
                    server: widget.server,
                    look: look,
                    onOpenChannel: widget.onOpenChannel,
                    onEdit: widget.onEdit == null ? null : _edit,
                    roles: PickRoles(client: widget.client, serverId: widget.server.spaceId),
                    counts: ServerCounts(
                      client: widget.client,
                      server: widget.server,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _GuideBody extends StatelessWidget {
  const _GuideBody({
    required this.server,
    required this.look,
    required this.onOpenChannel,
    this.onEdit,
    this.counts,
    this.roles,
  });

  final Widget? counts;

  /// The roles to pick, which shows nothing when there are none.
  final Widget? roles;

  final Server server;
  final ServerLook look;
  final ValueChanged<Channel> onOpenChannel;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final guide = look.guide;
    final channels = {
      for (final ch in server.channels.followedBy(server.categories.expand((c) => c.channels))) ch.roomId: ch,
    };
    final starters = [
      for (final g in guide?.channels ?? const <GuideChannel>[])
        if (channels[g.roomId] case final ch?) (ch, g.note),
    ];
    final name = server.name ?? server.spaceId;
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        GuideSplash(
          serverId: server.spaceId,
          name: name,
          avatarUrl: server.avatarUrl,
          splashUrl: look.splashUrl ?? look.bannerUrl,
          accent: parseHexColor(look.accentColor),
          tagline: look.tagline,
          counts: counts,
        ),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (guide?.welcome case final welcome?) ...[
                    const SizedBox(height: 24),
                    SelectableText(welcome, style: TextStyle(color: c.text, fontSize: 15, height: 1.5)),
                  ],
                  if (guide == null)
                    Padding(
                      padding: const EdgeInsets.only(top: 32),
                      child: Column(
                        children: [
                          Text(
                            context.l.noGuideYet,
                            style: TextStyle(color: c.text, fontSize: 18, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            context.l.aGuideWelcomesNewcomersWithThe,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: c.textMuted),
                          ),
                          if (onEdit case final onEdit?) ...[
                            const SizedBox(height: 16),
                            FilledButton(
                              style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
                              onPressed: onEdit,
                              child: Text(context.l.setUpTheGuide),
                            ),
                          ],
                        ],
                      ),
                    ),
                  if (starters.isNotEmpty) ...[
                    _heading(c, context.l.getStarted),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = constraints.maxWidth >= 520 ? 2 : 1;
                        final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
                        return Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            for (final (ch, note) in starters)
                              SizedBox(
                                width: width,
                                child: _StarterCard(channel: ch, note: note, onTap: () => onOpenChannel(ch)),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                  ?roles,
                  if (guide?.rules case final rules? when rules.isNotEmpty) ...[
                    _heading(c, 'Rules'),
                    for (final (i, rule) in rules.indexed)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(14),
                        decoration: ShapeDecoration(color: c.sidebar, shape: context.shapes.surface()),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 28,
                              child: Text(
                                '${i + 1}',
                                style: TextStyle(color: c.accent, fontSize: 15, fontWeight: FontWeight.w800),
                              ),
                            ),
                            Expanded(
                              child: SelectableText(rule, style: TextStyle(color: c.text, height: 1.4)),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _heading(MiscordColors c, String text) => Padding(
    padding: const EdgeInsets.only(top: 28, bottom: 10),
    child: Text(
      text,
      style: TextStyle(color: c.text, fontSize: 18, fontWeight: FontWeight.w700),
    ),
  );
}

/// A server's splash with its icon, name and tagline over it: the top of
/// its guide and invites.
class GuideSplash extends StatelessWidget {
  const GuideSplash({
    super.key,
    required this.serverId,
    required this.name,
    this.avatarUrl,
    this.splashUrl,
    this.accent,
    this.tagline,
    this.counts,
    this.height = 220,
  });

  final String serverId;
  final String name;
  final String? avatarUrl;
  final String? splashUrl;
  final Color? accent;
  final String? tagline;

  /// Under the tagline: who's online and how many are in it.
  final Widget? counts;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tint = accent ?? c.accent;
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          switch (splashUrl) {
            final url? => MxcImage(
              mxc: url,
              size: 960,
              placeholder: ColoredBox(color: tint.withValues(alpha: 0.4)),
            ),
            null => DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [tint, tint.withValues(alpha: 0.35)],
                ),
              ),
            ),
          },
          // Darkened towards the bottom, so the name reads over any picture.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x00000000), Color(0xB0000000)],
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 20,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Avatar(userId: serverId, name: name, mxc: avatarUrl, size: 64, shape: context.shapes.icon(64)),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800),
                      ),
                      if (tagline case final tagline?)
                        Text(
                          tagline,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 14),
                        ),
                      if (counts case final counts?) Padding(padding: const EdgeInsets.only(top: 6), child: counts),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StarterCard extends StatelessWidget {
  const _StarterCard({required this.channel, required this.note, required this.onTap});

  final Channel channel;
  final String? note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Material(
      color: c.sidebar,
      shape: context.shapes.surface(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(Icons.tag_rounded, color: c.textMuted, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      channel.name ?? 'channel',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w700),
                    ),
                    if (note case final note?)
                      Text(
                        note,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.textMuted, fontSize: 13),
                      ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: c.textFaint),
            ],
          ),
        ),
      ),
    );
  }
}

/// Edits a server's guide: its welcome, rules and starter channels, from
/// the server's text channels. Saves itself; pops true once saved.
class ServerGuideEditor extends StatefulWidget {
  const ServerGuideEditor({super.key, required this.client, required this.server});

  final MiscordClient client;
  final Server server;

  @override
  State<ServerGuideEditor> createState() => _ServerGuideEditorState();
}

class _ServerGuideEditorState extends State<ServerGuideEditor> {
  static const _rulesMax = 20;
  static const _channelsMax = 8;

  final _welcome = TextEditingController();
  final _rules = <TextEditingController>[];

  /// Starter channels picked, in order, each with its note.
  final _notes = <String, TextEditingController>{};
  bool _loaded = false;
  bool _saving = false;
  Object? _error;

  List<Channel> get _textChannels => [
    for (final ch in widget.server.channels.followedBy(widget.server.categories.expand((c) => c.channels)))
      if (ch.kind != ChannelKind.voice) ch,
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _welcome.dispose();
    for (final r in _rules) {
      r.dispose();
    }
    for (final n in _notes.values) {
      n.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final look = await widget.client.serverLook(serverId: widget.server.spaceId);
      if (!mounted) return;
      final guide = look.guide;
      setState(() {
        _welcome.text = guide?.welcome ?? '';
        _rules.addAll([for (final r in guide?.rules ?? const <String>[]) TextEditingController(text: r)]);
        if (_rules.isEmpty) _rules.add(TextEditingController());
        for (final g in guide?.channels ?? const <GuideChannel>[]) {
          _notes[g.roomId] = TextEditingController(text: g.note ?? '');
        }
        _loaded = true;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final guide = ServerGuide(
      welcome: _welcome.text.trim().isEmpty ? null : _welcome.text.trim(),
      rules: [
        for (final r in _rules)
          if (r.text.trim().isNotEmpty) r.text.trim(),
      ],
      channels: [
        for (final MapEntry(key: id, value: note) in _notes.entries)
          GuideChannel(roomId: id, note: note.text.trim().isEmpty ? null : note.text.trim()),
      ],
    );
    try {
      await widget.client.setServerGuide(serverId: widget.server.spaceId, guide: guide);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.l.couldntSaveTheGuide(errorText(e)))));
    }
  }

  void _toggle(Channel ch, bool on) => setState(() {
    if (on) {
      _notes[ch.roomId] = TextEditingController();
    } else {
      _notes.remove(ch.roomId)?.dispose();
    }
  });

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget label(String text, [String? hint]) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text.toUpperCase(),
            style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
          ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(hint, style: TextStyle(color: c.textFaint, fontSize: 13)),
            ),
        ],
      ),
    );
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(
        backgroundColor: c.chat,
        title: Text(context.l.serverGuide, style: TextStyle(color: c.text)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(80, 36)),
              onPressed: _loaded && !_saving ? _save : null,
              child: Text(context.l.save),
            ),
          ),
        ],
      ),
      body: !_loaded
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Text('Couldn\'t load the guide: $_error', style: TextStyle(color: c.textMuted)),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
                  children: [
                    label('Welcome', context.l.whatNewcomersReadFirstLeaveEverything),
                    TextField(
                      controller: _welcome,
                      enabled: !_saving,
                      minLines: 3,
                      maxLines: 8,
                      maxLength: 1000,
                      decoration: InputDecoration(hintText: context.l.welcomeHeresHowThingsWorkAround),
                    ),
                    label('Rules'),
                    for (final (i, rule) in _rules.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 28,
                              child: Padding(
                                padding: const EdgeInsets.only(top: 14),
                                child: Text(
                                  '${i + 1}',
                                  style: TextStyle(color: c.accent, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ),
                            Expanded(
                              child: TextField(
                                controller: rule,
                                enabled: !_saving,
                                maxLength: 300,
                                maxLines: null,
                                decoration: InputDecoration(counterText: '', hintText: context.l.aRule),
                              ),
                            ),
                            IconButton(
                              tooltip: context.l.removeRule,
                              icon: Icon(Icons.close_rounded, color: c.textMuted),
                              onPressed: _saving ? null : () => setState(() => _rules.removeAt(i).dispose()),
                            ),
                          ],
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        icon: const Icon(Icons.add_rounded),
                        label: Text(context.l.addRule),
                        onPressed: _saving || _rules.length >= _rulesMax
                            ? null
                            : () => setState(() => _rules.add(TextEditingController())),
                      ),
                    ),
                    label(context.l.getStarted, context.l.upToChannelsForNewcomersTo(_channelsMax)),
                    for (final ch in _textChannels)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Column(
                          children: [
                            CheckboxListTile(
                              value: _notes.containsKey(ch.roomId),
                              onChanged: _saving || (!_notes.containsKey(ch.roomId) && _notes.length >= _channelsMax)
                                  ? null
                                  : (v) => _toggle(ch, v ?? false),
                              controlAffinity: ListTileControlAffinity.leading,
                              title: Text('# ${ch.name ?? 'channel'}', style: TextStyle(color: c.text)),
                            ),
                            if (_notes[ch.roomId] case final note?)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(56, 0, 8, 8),
                                child: TextField(
                                  controller: note,
                                  enabled: !_saving,
                                  maxLength: 100,
                                  decoration: InputDecoration(
                                    counterText: '',
                                    hintText: 'What #${ch.name ?? 'channel'} is for',
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}

/// The roles a server's members may pick for themselves, each taken or
/// dropped with a tap; nothing when there are none.
class PickRoles extends StatefulWidget {
  const PickRoles({super.key, required this.client, required this.serverId});

  final MiscordClient client;
  final String serverId;

  @override
  State<PickRoles> createState() => _PickRolesState();
}

class _PickRolesState extends State<PickRoles> {
  List<PickableRole> _roles = const [];
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PickRoles old) {
    super.didUpdateWidget(old);
    if (old.serverId != widget.serverId) _load();
  }

  Future<void> _load() async {
    try {
      final roles = await widget.client.pickableRoles(serverId: widget.serverId);
      if (mounted) setState(() => _roles = roles);
    } catch (e) {
      debugPrint('roles to pick: $e');
    }
  }

  Future<void> _toggle(PickableRole role) async {
    setState(() => _busy.add(role.id));
    try {
      await widget.client.pickRole(serverId: widget.serverId, roleId: role.id, pick: !role.picked);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)
            ?.showSnackBar(SnackBar(content: Text(context.l.couldntChangeYourRole(errorText(e)))));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(role.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_roles.isEmpty) return const SizedBox.shrink();
    final c = context.colors;
    return Column(
      key: const ValueKey('pick roles'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 28, bottom: 4),
          child: Text(
            context.l.pickYourRoles,
            style: TextStyle(color: c.text, fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
        Text(context.l.pickYourRolesAbout, style: TextStyle(color: c.textMuted)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final role in _roles)
              FilterChip(
                key: ValueKey('pick ${role.id}'),
                avatar: CircleAvatar(radius: 6, backgroundColor: parseHexColor(role.color) ?? c.textMuted),
                label: Text(role.name),
                selected: role.picked,
                onSelected: _busy.contains(role.id) ? null : (_) => _toggle(role),
              ),
          ],
        ),
      ],
    );
  }
}
