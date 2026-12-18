import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../l10n.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart' show ServerBot;
import '../rust/api/workflows.dart';
import '../theme.dart';

/// A weekday's name, 0 for Monday, in the app's language.
String weekdayName(BuildContext context, int weekday) =>
    DateFormat.EEEE(Localizations.localeOf(context).toString()).format(DateTime(2024, 1, 1 + weekday % 7));

/// This device's time zone, for a new schedule; UTC where it can't say.
String _deviceZone() {
  try {
    return deviceTimeZone();
  } catch (_) {
    return 'Etc/UTC';
  }
}

/// What a workflow does, in a line.
String workflowSummary(BuildContext context, Workflow w, String Function(String roomId) channel) {
  final when = switch (w.when) {
    WorkflowWhen_Join() => context.l.workflowWhenJoin,
    WorkflowWhen_Schedule(:final weekly, :final weekday, :final time) =>
      weekly ? context.l.workflowEveryWeek(weekdayName(context, weekday), time) : context.l.workflowEveryDay(time),
    WorkflowWhen_Form(:final room) => context.l.workflowFormIn(channel(room)),
    WorkflowWhen_Follow(:final source) => context.l.workflowFollowing(source),
    WorkflowWhen_GameServer(:final name, :final address) => context.l.workflowGameServer(name.isEmpty ? address : name),
    WorkflowWhen_Live(:final platform, :final channel, :final name) => context.l.workflowLive(
      name.isEmpty ? channel : name,
      _platformName(platform),
    ),
  };
  return '$when · ${context.l.workflowPostsIn(channel(w.postRoom))}';
}

String _platformName(String platform) => platform == 'youtube' ? 'YouTube' : 'Twitch';

/// A server's workflows, for its admins, as Discord's: a welcome when
/// someone joins, posts on a schedule, a form whose answers go to a
/// channel; run by the Workflows bot of Miscord's server in a box.
class WorkflowsDialog extends StatefulWidget {
  const WorkflowsDialog({
    super.key,
    required this.client,
    required this.serverId,
    required this.channels,
    this.load,
    this.save,
    this.bots,
    this.addBot,
    this.keys,
  });

  final MiscordClient client;
  final String serverId;

  /// The server's text channels, ID and name: where workflows post.
  final List<(String, String)> channels;

  /// Stand-ins for the client's, for tests.
  final Future<List<Workflow>> Function()? load;
  final Future<void> Function(List<Workflow>)? save;
  final Future<List<ServerBot>> Function()? bots;
  final Future<void> Function(String userId)? addBot;

  /// Gives the bot live-alert keys (or forgets them) and says which are
  /// set: the client's [MiscordClient.workflowKeys] but for tests.
  final WorkflowKeysAsk? keys;

  @override
  State<WorkflowsDialog> createState() => _WorkflowsDialogState();
}

class _WorkflowsDialogState extends State<WorkflowsDialog> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  List<Workflow> _workflows = [];
  ServerBot? _bot;
  bool _offered = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<List<Workflow>> _fetch() => widget.load?.call() ?? widget.client.serverWorkflows(serverId: widget.serverId);

  Future<void> _load() async {
    try {
      final workflows = await _fetch();
      List<ServerBot> bots = const [];
      try {
        bots = await (widget.bots?.call() ?? widget.client.serverBots(serverId: widget.serverId));
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _workflows = List.of(workflows);
        _bot = bots.where((b) => b.userId.startsWith('@workflows:')).firstOrNull;
        _offered = _bot != null;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = context.l.couldntLoadWorkflows(errorText(e));
        });
      }
    }
  }

  Future<void> _addBot() async {
    final bot = _bot;
    if (bot == null) return;
    setState(() => _saving = true);
    try {
      await (widget.addBot?.call(bot.userId) ??
          widget.client.addBotEverywhere(serverId: widget.serverId, userId: bot.userId));
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = context.l.couldntAddWorkflowsBot(errorText(e)));
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await (widget.save?.call(_workflows) ??
          widget.client.setServerWorkflows(serverId: widget.serverId, workflows: _workflows));
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = context.l.couldntSaveWorkflows(errorText(e)));
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _keys() => showDialog<void>(
    context: context,
    builder: (_) => WorkflowKeysDialog(
      ask:
          widget.keys ??
          (twitchId, twitchSecret, youtube, forgetTwitch, forgetYoutube) => widget.client.workflowKeys(
            serverId: widget.serverId,
            twitchClientId: twitchId,
            twitchClientSecret: twitchSecret,
            youtubeKey: youtube,
            forgetTwitch: forgetTwitch,
            forgetYoutube: forgetYoutube,
          ),
    ),
  );

  String _channel(String roomId) =>
      widget.channels.where((c) => c.$1 == roomId).map((c) => '#${c.$2}').firstOrNull ?? roomId;

  Future<void> _edit(int? index, WorkflowWhen? kind) async {
    final first = widget.channels.firstOrNull?.$1 ?? '';
    final workflow = index == null
        ? Workflow(
            id: '',
            name: '',
            enabled: true,
            when: switch (kind!) {
              WorkflowWhen_Schedule() => WorkflowWhen.schedule(
                weekly: true,
                weekday: 0,
                time: '09:00',
                tz: _deviceZone(),
              ),
              WorkflowWhen_Form() => WorkflowWhen.form(
                room: first,
                text: '',
                button: '',
                title: '',
                fields: const [WorkflowField(id: '', label: '', paragraph: false, required_: true)],
              ),
              WorkflowWhen_GameServer() => const WorkflowWhen.gameServer(game: 'minecraft', address: '', name: ''),
              WorkflowWhen_Live() => const WorkflowWhen.live(platform: 'twitch', channel: '', name: ''),
              _ => const WorkflowWhen.join(),
            },
            postRoom: first,
            postText: '',
          )
        : _workflows[index];
    final edited = await showDialog<Workflow>(
      context: context,
      builder: (_) => WorkflowEditor(workflow: workflow, channels: widget.channels),
    );
    if (edited == null || !mounted) return;
    setState(() => index == null ? _workflows.add(edited) : _workflows[index] = edited);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bot = _bot;
    return Dialog(
      backgroundColor: c.sidebar,
      insetPadding: const EdgeInsets.all(16),
      shape: context.shapes.surface(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: _loading
              ? const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()))
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      context.l.workflows,
                      style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(context.l.workflowsAbout, style: TextStyle(color: c.textMuted, fontSize: 13)),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: ShapeDecoration(color: c.panel, shape: context.shapes.control()),
                      child: Row(
                        children: [
                          Icon(Icons.smart_toy_outlined, color: bot == null ? c.warning : c.accent),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              !_offered
                                  ? context.l.workflowsNoBot
                                  : bot!.channels.isEmpty
                                  ? context.l.workflowsBotNotIn
                                  : context.l.workflowsBotIn(bot.channels.length),
                              style: TextStyle(color: c.text, fontSize: 13),
                            ),
                          ),
                          if (bot != null)
                            TextButton(
                              onPressed: _saving ? null : _addBot,
                              child: Text(
                                bot.channels.isEmpty ? context.l.addWorkflowsBot : context.l.addToEveryChannel,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_workflows.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                child: Text(context.l.workflowsNone, style: TextStyle(color: c.textFaint)),
                              ),
                            for (final (i, w) in _workflows.indexed)
                              Card(
                                color: c.panel,
                                margin: const EdgeInsets.only(bottom: 6),
                                child: ListTile(
                                  leading: Icon(_icon(w.when), color: w.enabled ? c.text : c.textFaint),
                                  title: Text(w.name, style: TextStyle(color: w.enabled ? c.text : c.textFaint)),
                                  subtitle: Text(
                                    workflowSummary(context, w, _channel),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: c.textMuted, fontSize: 12),
                                  ),
                                  onTap: () => _edit(i, null),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Semantics(
                                        label: w.name,
                                        child: Switch(
                                          value: w.enabled,
                                          onChanged: (v) => setState(() => _workflows[i] = _with(w, enabled: v)),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: context.l.removeWorkflow,
                                        onPressed: () => setState(() => _workflows.removeAt(i)),
                                        icon: Icon(Icons.delete_outline_rounded, color: c.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: PopupMenuButton<WorkflowWhen>(
                                tooltip: context.l.addWorkflow,
                                color: c.elevated,
                                onSelected: (kind) => _edit(null, kind),
                                itemBuilder: (_) => [
                                  for (final (kind, label) in [
                                    (const WorkflowWhen.join(), context.l.workflowWhenJoin),
                                    (
                                      const WorkflowWhen.schedule(weekly: true, weekday: 0, time: '', tz: ''),
                                      context.l.workflowWhenSchedule,
                                    ),
                                    (
                                      const WorkflowWhen.form(room: '', text: '', button: '', title: '', fields: []),
                                      context.l.workflowWhenForm,
                                    ),
                                    (
                                      const WorkflowWhen.gameServer(game: '', address: '', name: ''),
                                      context.l.workflowWhenGameServer,
                                    ),
                                    (
                                      const WorkflowWhen.live(platform: '', channel: '', name: ''),
                                      context.l.workflowWhenLive,
                                    ),
                                  ])
                                    PopupMenuItem(
                                      value: kind,
                                      child: ListTile(leading: Icon(_icon(kind)), title: Text(label)),
                                    ),
                                ],
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.add_rounded, color: c.accent, size: 20),
                                      const SizedBox(width: 6),
                                      Text(
                                        context.l.addWorkflow,
                                        style: TextStyle(color: c.accent, fontWeight: FontWeight.w600),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            if (_workflows.any((w) => w.when is WorkflowWhen_Live))
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: OutlinedButton.icon(
                                  key: const ValueKey('live-keys'),
                                  onPressed: _keys,
                                  icon: const Icon(Icons.key_rounded, size: 18),
                                  label: Text(context.l.liveAlertKeys),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (_error case final error?)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(error, style: TextStyle(color: c.mention, fontSize: 13)),
                      ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l.cancel)),
                        const SizedBox(width: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
                          onPressed: _saving ? null : _save,
                          child: Text(context.l.save),
                        ),
                      ],
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

IconData _icon(WorkflowWhen when) => switch (when) {
  WorkflowWhen_Join() => Icons.waving_hand_outlined,
  WorkflowWhen_Schedule() => Icons.schedule_rounded,
  WorkflowWhen_Form() => Icons.assignment_outlined,
  WorkflowWhen_Follow() => Icons.campaign_outlined,
  WorkflowWhen_GameServer() => Icons.sports_esports_outlined,
  WorkflowWhen_Live() => Icons.sensors_rounded,
};

Workflow _with(Workflow w, {bool? enabled}) => Workflow(
  id: w.id,
  name: w.name,
  enabled: enabled ?? w.enabled,
  when: w.when,
  postRoom: w.postRoom,
  postText: w.postText,
);

/// One workflow, made or changed: its name, what sets it off, and what it
/// posts where.
class WorkflowEditor extends StatefulWidget {
  const WorkflowEditor({super.key, required this.workflow, required this.channels});

  final Workflow workflow;
  final List<(String, String)> channels;

  @override
  State<WorkflowEditor> createState() => _WorkflowEditorState();
}

class _FieldEdit {
  _FieldEdit(WorkflowField f)
    : id = f.id,
      label = TextEditingController(text: f.label),
      paragraph = f.paragraph,
      required = f.required_;

  final String id;
  final TextEditingController label;
  bool paragraph;
  bool required;
}

class _WorkflowEditorState extends State<WorkflowEditor> {
  late final _name = TextEditingController(text: widget.workflow.name);
  late final _text = TextEditingController(text: widget.workflow.postText);
  late String _postRoom = widget.workflow.postRoom;
  late final WorkflowWhen _when = widget.workflow.when;

  // A schedule's.
  late bool _weekly = switch (_when) {
    WorkflowWhen_Schedule(:final weekly) => weekly,
    _ => true,
  };
  late int _weekday = switch (_when) {
    WorkflowWhen_Schedule(:final weekday) => weekday,
    _ => 0,
  };
  late String _time = switch (_when) {
    WorkflowWhen_Schedule(:final time) => time,
    _ => '09:00',
  };

  // A form's.
  late String _formRoom = switch (_when) {
    WorkflowWhen_Form(:final room) => room,
    _ => '',
  };
  late final _formText = TextEditingController(
    text: switch (_when) {
      WorkflowWhen_Form(:final text) => text,
      _ => '',
    },
  );
  late final _button = TextEditingController(
    text: switch (_when) {
      WorkflowWhen_Form(:final button) => button,
      _ => '',
    },
  );
  late final _title = TextEditingController(
    text: switch (_when) {
      WorkflowWhen_Form(:final title) => title,
      _ => '',
    },
  );
  late final List<_FieldEdit> _fields = switch (_when) {
    WorkflowWhen_Form(:final fields) => [for (final f in fields) _FieldEdit(f)],
    _ => [],
  };

  // A game server's.
  late String _game = switch (_when) {
    WorkflowWhen_GameServer(:final game) when game.isNotEmpty => game,
    _ => 'minecraft',
  };
  late final _address = TextEditingController(
    text: switch (_when) {
      WorkflowWhen_GameServer(:final address) => address,
      _ => '',
    },
  );
  late final _serverName = TextEditingController(
    text: switch (_when) {
      WorkflowWhen_GameServer(:final name) => name,
      _ => '',
    },
  );

  // A live alert's.
  late String _platform = switch (_when) {
    WorkflowWhen_Live(:final platform) when platform.isNotEmpty => platform,
    _ => 'twitch',
  };
  late final _liveChannel = TextEditingController(
    text: switch (_when) {
      WorkflowWhen_Live(:final channel) => channel,
      _ => '',
    },
  );
  late final _liveName = TextEditingController(
    text: switch (_when) {
      WorkflowWhen_Live(:final name) => name,
      _ => '',
    },
  );

  @override
  void dispose() {
    for (final c in [
      _name,
      _text,
      _formText,
      _button,
      _title,
      _address,
      _serverName,
      _liveChannel,
      _liveName,
      ..._fields.map((f) => f.label),
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _done() {
    final when = switch (_when) {
      WorkflowWhen_Join() => const WorkflowWhen.join(),
      final WorkflowWhen_Follow follow => follow,
      WorkflowWhen_GameServer() => WorkflowWhen.gameServer(
        game: _game,
        address: _address.text.trim(),
        name: _serverName.text.trim(),
      ),
      WorkflowWhen_Live() => WorkflowWhen.live(
        platform: _platform,
        channel: _liveChannel.text.trim(),
        name: _liveName.text.trim(),
      ),
      WorkflowWhen_Schedule(:final tz) => WorkflowWhen.schedule(
        weekly: _weekly,
        weekday: _weekday,
        time: _time,
        tz: tz.isEmpty ? _deviceZone() : tz,
      ),
      WorkflowWhen_Form() => WorkflowWhen.form(
        room: _formRoom,
        text: _formText.text.trim(),
        button: _button.text.trim(),
        title: _title.text.trim(),
        fields: [
          for (final f in _fields)
            WorkflowField(id: f.id, label: f.label.text.trim(), paragraph: f.paragraph, required_: f.required),
        ],
      ),
    };
    Navigator.of(context).pop(
      Workflow(
        id: widget.workflow.id,
        name: _name.text.trim(),
        enabled: widget.workflow.enabled,
        when: when,
        postRoom: _postRoom,
        postText: _text.text,
      ),
    );
  }

  Widget _channelPicker(String label, String value, ValueChanged<String> onChanged) {
    final c = context.colors;
    return DropdownButtonFormField<String>(
      initialValue: widget.channels.any((ch) => ch.$1 == value) ? value : null,
      isExpanded: true,
      dropdownColor: c.elevated,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: c.panel,
        isDense: true,
        border: const OutlineInputBorder(),
      ),
      items: [
        for (final (id, name) in widget.channels)
          DropdownMenuItem(
            value: id,
            child: Text('#$name', overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => setState(() => onChanged(v ?? value)),
    );
  }

  InputDecoration _box(String label, {String? helper}) => InputDecoration(
    labelText: label,
    helperText: helper,
    helperMaxLines: 2,
    filled: true,
    fillColor: context.colors.panel,
    isDense: true,
    border: const OutlineInputBorder(),
  );

  Future<void> _pickTime() async {
    final [h, m] = _time.split(':').map(int.parse).toList();
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: h, minute: m),
    );
    if (picked == null) return;
    setState(() => _time = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const gap = SizedBox(height: 12);
    final title = switch (_when) {
      WorkflowWhen_Join() => context.l.workflowWhenJoin,
      WorkflowWhen_Schedule() => context.l.workflowWhenSchedule,
      WorkflowWhen_Form() => context.l.workflowWhenForm,
      WorkflowWhen_Follow(:final source) => context.l.workflowFollowing(source),
      WorkflowWhen_GameServer() => context.l.workflowWhenGameServer,
      WorkflowWhen_Live() => context.l.workflowWhenLive,
    };
    return AlertDialog(
      backgroundColor: c.sidebar,
      title: Row(
        children: [
          Icon(_icon(_when), color: c.textMuted),
          const SizedBox(width: 10),
          Expanded(child: Text(title)),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(controller: _name, decoration: _box(context.l.workflowName)),
              gap,
              ...switch (_when) {
                WorkflowWhen_Join() => const <Widget>[],
                WorkflowWhen_Follow(:final source) => [
                  Text(context.l.workflowFollowExplained(source), style: TextStyle(color: c.textMuted)),
                ],
                WorkflowWhen_GameServer() => [
                  Text(context.l.workflowGameServerExplained, style: TextStyle(color: c.textMuted)),
                  gap,
                  SegmentedButton<String>(
                    key: const ValueKey('game-kind'),
                    segments: [
                      ButtonSegment(value: 'minecraft', label: Text(context.l.gameMinecraft)),
                      ButtonSegment(value: 'source', label: Text(context.l.gameSteam)),
                    ],
                    selected: {_game},
                    onSelectionChanged: (s) => setState(() => _game = s.first),
                  ),
                  gap,
                  TextField(
                    key: const ValueKey('game-address'),
                    controller: _address,
                    keyboardType: TextInputType.url,
                    decoration: _box(
                      context.l.gameServerAddress,
                      helper: _game == 'minecraft'
                          ? context.l.gameServerAddressHintMinecraft
                          : context.l.gameServerAddressHintSteam,
                    ),
                  ),
                  gap,
                  TextField(
                    key: const ValueKey('game-name'),
                    controller: _serverName,
                    decoration: _box(context.l.gameServerName),
                  ),
                  gap,
                ],
                WorkflowWhen_Live() => [
                  Text(context.l.workflowLiveExplained, style: TextStyle(color: c.textMuted)),
                  gap,
                  SegmentedButton<String>(
                    key: const ValueKey('live-platform'),
                    segments: const [
                      ButtonSegment(value: 'twitch', label: Text('Twitch')),
                      ButtonSegment(value: 'youtube', label: Text('YouTube')),
                    ],
                    selected: {_platform},
                    onSelectionChanged: (s) => setState(() => _platform = s.first),
                  ),
                  gap,
                  TextField(
                    key: const ValueKey('live-channel'),
                    controller: _liveChannel,
                    keyboardType: TextInputType.url,
                    decoration: _box(
                      context.l.liveChannel,
                      helper: _platform == 'youtube'
                          ? context.l.liveChannelHintYoutube
                          : context.l.liveChannelHintTwitch,
                    ),
                  ),
                  gap,
                  TextField(
                    key: const ValueKey('live-name'),
                    controller: _liveName,
                    decoration: _box(context.l.liveName),
                  ),
                  gap,
                ],
                WorkflowWhen_Schedule(:final tz) => [
                  Row(
                    children: [
                      Text(context.l.workflowEvery, style: TextStyle(color: c.textMuted)),
                      const SizedBox(width: 12),
                      SegmentedButton<bool>(
                        segments: [
                          ButtonSegment(value: false, label: Text(context.l.workflowDay)),
                          ButtonSegment(value: true, label: Text(context.l.workflowWeek)),
                        ],
                        selected: {_weekly},
                        onSelectionChanged: (s) => setState(() => _weekly = s.first),
                      ),
                    ],
                  ),
                  gap,
                  if (_weekly) ...[
                    DropdownButtonFormField<int>(
                      initialValue: _weekday,
                      dropdownColor: c.elevated,
                      decoration: _box(context.l.workflowOn),
                      items: [
                        for (var d = 0; d < 7; d++) DropdownMenuItem(value: d, child: Text(weekdayName(context, d))),
                      ],
                      onChanged: (d) => setState(() => _weekday = d ?? 0),
                    ),
                    gap,
                  ],
                  OutlinedButton.icon(
                    onPressed: _pickTime,
                    icon: const Icon(Icons.schedule_rounded, size: 18),
                    label: Text('${context.l.workflowAt} $_time'),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      context.l.workflowTimeZone(tz.isEmpty ? _deviceZone() : tz),
                      style: TextStyle(color: c.textFaint, fontSize: 12),
                    ),
                  ),
                  gap,
                ],
                WorkflowWhen_Form() => [
                  _channelPicker(context.l.workflowFormChannel, _formRoom, (v) => _formRoom = v),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(context.l.workflowFormEncrypted, style: TextStyle(color: c.textFaint, fontSize: 12)),
                  ),
                  gap,
                  TextField(
                    controller: _formText,
                    maxLines: 3,
                    minLines: 1,
                    decoration: _box(context.l.workflowFormText),
                  ),
                  gap,
                  Row(
                    children: [
                      Expanded(
                        child: TextField(controller: _button, decoration: _box(context.l.workflowFormButton)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(controller: _title, decoration: _box(context.l.workflowFormTitle)),
                      ),
                    ],
                  ),
                  gap,
                  Text(
                    context.l.workflowFormFields,
                    style: TextStyle(color: c.textMuted, fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                  for (final (i, f) in _fields.indexed)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(controller: f.label, decoration: _box(context.l.workflowFieldLabel)),
                          ),
                          Tooltip(
                            message: context.l.workflowFieldLong,
                            child: Checkbox(
                              value: f.paragraph,
                              onChanged: (v) => setState(() => f.paragraph = v ?? false),
                            ),
                          ),
                          Tooltip(
                            message: context.l.workflowFieldRequired,
                            child: Switch(value: f.required, onChanged: (v) => setState(() => f.required = v)),
                          ),
                          IconButton(
                            tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                            onPressed: _fields.length == 1
                                ? null
                                : () => setState(() => _fields.removeAt(i).label.dispose()),
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                        ],
                      ),
                    ),
                  if (_fields.length < 5)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => setState(
                          () => _fields.add(
                            _FieldEdit(const WorkflowField(id: '', label: '', paragraph: false, required_: true)),
                          ),
                        ),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(context.l.workflowAddField),
                      ),
                    ),
                  gap,
                ],
              },
              _channelPicker(context.l.workflowPostIn, _postRoom, (v) => _postRoom = v),
              if (_when is! WorkflowWhen_Follow) gap,
              if (_when is! WorkflowWhen_Follow && _when is! WorkflowWhen_GameServer)
                TextField(
                  controller: _text,
                  minLines: 2,
                  maxLines: 5,
                  decoration: _box(
                    context.l.workflowPostText,
                    helper: switch (_when) {
                      WorkflowWhen_Join() => context.l.workflowPostHintJoin('{user}'),
                      WorkflowWhen_Form() => context.l.workflowPostHintForm('{user}', '{answers}'),
                      WorkflowWhen_Live() => context.l.workflowPostHintLive('{name}', '{title}', '{game}', '{url}'),
                      WorkflowWhen_Schedule() || WorkflowWhen_Follow() || WorkflowWhen_GameServer() => null,
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l.cancel)),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
          onPressed: _done,
          child: Text(context.l.done),
        ),
      ],
    );
  }
}

/// Gives the bot keys (each only if given), forgets them, or with nothing
/// only asks; says which are set.
typedef WorkflowKeysAsk = Future<WorkflowKeys> Function(
  String? twitchClientId,
  String? twitchClientSecret,
  String? youtubeKey,
  bool forgetTwitch,
  bool forgetYoutube,
);

/// The keys a server's admin gives its Workflows bot for live alerts:
/// their own, sent to the bot alone and kept there, never shown again.
class WorkflowKeysDialog extends StatefulWidget {
  const WorkflowKeysDialog({super.key, required this.ask});

  final WorkflowKeysAsk ask;

  @override
  State<WorkflowKeysDialog> createState() => _WorkflowKeysDialogState();
}

class _WorkflowKeysDialogState extends State<WorkflowKeysDialog> {
  final _twitchId = TextEditingController();
  final _twitchSecret = TextEditingController();
  final _youtube = TextEditingController();
  WorkflowKeys? _set;
  bool _busy = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _send();
  }

  @override
  void dispose() {
    _twitchId.dispose();
    _twitchSecret.dispose();
    _youtube.dispose();
    super.dispose();
  }

  String? _given(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _send({bool forgetTwitch = false, bool forgetYoutube = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final set = await widget.ask(
        _given(_twitchId),
        _given(_twitchSecret),
        _given(_youtube),
        forgetTwitch,
        forgetYoutube,
      );
      if (!mounted) return;
      setState(() {
        _set = set;
        _busy = false;
      });
      // Sent: not kept here.
      for (final c in [_twitchId, _twitchSecret, _youtube]) {
        c.clear();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const gap = SizedBox(height: 10);
    InputDecoration box(String label) => InputDecoration(
      labelText: label,
      filled: true,
      fillColor: c.panel,
      isDense: true,
      border: const OutlineInputBorder(),
    );
    Widget state(bool? set, VoidCallback forget) => Row(
      children: [
        Icon(
          set == true ? Icons.check_circle_outline_rounded : Icons.radio_button_unchecked_rounded,
          size: 16,
          color: set == true ? c.online : c.textFaint,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            set == true ? context.l.keysSet : context.l.keysNotSet,
            style: TextStyle(color: c.textMuted, fontSize: 12.5),
          ),
        ),
        if (set == true) TextButton(onPressed: _busy ? null : forget, child: Text(context.l.forgetKeys)),
      ],
    );
    return AlertDialog(
      backgroundColor: c.sidebar,
      title: Text(context.l.liveAlertKeys),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.l.liveAlertKeysExplained, style: TextStyle(color: c.textMuted)),
              const SizedBox(height: 14),
              Text(
                'Twitch',
                style: TextStyle(color: c.text, fontWeight: FontWeight.w700),
              ),
              state(_set?.twitch, () => _send(forgetTwitch: true)),
              TextField(
                key: const ValueKey('twitch-id'),
                controller: _twitchId,
                decoration: box(context.l.twitchClientId),
              ),
              gap,
              TextField(
                key: const ValueKey('twitch-secret'),
                controller: _twitchSecret,
                obscureText: true,
                decoration: box(context.l.twitchClientSecret),
              ),
              const SizedBox(height: 16),
              Text(
                'YouTube',
                style: TextStyle(color: c.text, fontWeight: FontWeight.w700),
              ),
              state(_set?.youtube, () => _send(forgetYoutube: true)),
              TextField(
                key: const ValueKey('youtube-key'),
                controller: _youtube,
                obscureText: true,
                decoration: box(context.l.youtubeApiKey),
              ),
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(error, style: TextStyle(color: c.mention, fontSize: 13)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l.close)),
        FilledButton(
          key: const ValueKey('keys-save'),
          onPressed: _busy ? null : () => _send(),
          child: Text(context.l.save),
        ),
      ],
    );
  }
}
