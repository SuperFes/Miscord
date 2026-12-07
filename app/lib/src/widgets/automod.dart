import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../errors.dart';

/// Shows a server's rules, with "I agree"; agreeing lets us post.
Future<void> showRulesToAgree(
  BuildContext context, {
  required String rules,
  required Future<void> Function() onAgree,
}) => showDialog<void>(
  context: context,
  builder: (_) => _RulesDialog(rules: rules, onAgree: onAgree),
);

class _RulesDialog extends StatefulWidget {
  const _RulesDialog({required this.rules, required this.onAgree});

  final String rules;
  final Future<void> Function() onAgree;

  @override
  State<_RulesDialog> createState() => _RulesDialogState();
}

class _RulesDialogState extends State<_RulesDialog> {
  bool _busy = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Dialog(
      backgroundColor: c.sidebar,
      insetPadding: const EdgeInsets.all(16),
      shape: context.shapes.surface(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480, maxHeight: 600),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Server rules',
                style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text('Read them, then agree to post here.', style: TextStyle(color: c.textMuted, fontSize: 13)),
              const SizedBox(height: 12),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: ShapeDecoration(color: c.panel, shape: context.shapes.control()),
                  child: SingleChildScrollView(
                    child: MarkdownBody(
                      data: widget.rules,
                      styleSheet: MarkdownStyleSheet(
                        p: TextStyle(color: c.text, height: 1.4),
                        listBullet: TextStyle(color: c.text),
                        strong: TextStyle(color: c.text, fontWeight: FontWeight.w700),
                        a: TextStyle(color: c.link),
                        h1: TextStyle(color: c.text, fontSize: 18, fontWeight: FontWeight.w700),
                        h2: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w700),
                        blockSpacing: 8,
                      ),
                    ),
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
                  TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Not now')),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() => _busy = true);
                            try {
                              await widget.onAgree();
                              if (context.mounted) Navigator.of(context).pop();
                            } catch (e) {
                              if (mounted) {
                                setState(() {
                                  _busy = false;
                                  _error = 'Couldn\'t agree: ${errorText(e)}';
                                });
                              }
                            }
                          },
                    child: const Text('I agree'),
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

/// The kinds of rule, as the settings name them.
const autoModKinds = <AutoModKind, ({String label, String hint, IconData icon})>{
  AutoModKind.words: (
    label: 'Blocked words',
    hint: 'Whole words, or with * for any letters (scam*), or phrases',
    icon: Icons.spellcheck_rounded,
  ),
  AutoModKind.patterns: (
    label: 'Blocked phrases (patterns)',
    hint: 'Regular expressions, one a line',
    icon: Icons.code_rounded,
  ),
  AutoModKind.links: (label: 'Links', hint: 'Links to anywhere but the domains allowed', icon: Icons.link_rounded),
  AutoModKind.invites: (
    label: 'Invites',
    hint: 'Invites to other servers, Matrix rooms, Discord, Telegram, WhatsApp',
    icon: Icons.mail_outline_rounded,
  ),
  AutoModKind.mentions: (
    label: 'Mass mentions',
    hint: 'More than so many people mentioned in a message',
    icon: Icons.alternate_email_rounded,
  ),
};

const autoModActions = <AutoModAction, String>{
  AutoModAction.block: 'Delete it',
  AutoModAction.warn: 'Warn them',
  AutoModAction.alert: 'Only tell moderators',
};

/// What a rule finds, in a few words.
String ruleSummary(AutoModRule r) => switch (r.kind) {
  AutoModKind.words => r.words.isEmpty ? 'No words yet' : r.words.take(6).join(', '),
  AutoModKind.patterns => r.patterns.isEmpty ? 'No patterns yet' : '${r.patterns.length} pattern(s)',
  AutoModKind.links => r.allow.isEmpty ? 'Every link' : 'Links except to ${r.allow.join(', ')}',
  AutoModKind.invites => 'Invites to elsewhere',
  AutoModKind.mentions => 'More than ${r.max ?? 5} mentions',
};

AutoModRule _copy(
  AutoModRule r, {
  List<String>? words,
  List<String>? patterns,
  List<String>? allow,
  int? max,
  AutoModAction? action,
  bool? enabled,
}) => AutoModRule(
  name: r.name,
  kind: r.kind,
  words: words ?? r.words,
  patterns: patterns ?? r.patterns,
  allow: allow ?? r.allow,
  max: max ?? r.max,
  action: action ?? r.action,
  enabled: enabled ?? r.enabled,
);

List<String> _lines(String text) => [
  for (final l in text.split(RegExp(r'[\n,]')))
    if (l.trim().isNotEmpty) l.trim(),
];

/// A server's AutoMod and join gate, for its admins.
class AutoModDialog extends StatefulWidget {
  const AutoModDialog({super.key, required this.client, required this.serverId, required this.channels});

  final MiscordClient client;
  final String serverId;

  /// The server's text channels, ID and name: where alerts may go.
  final List<(String, String)> channels;

  @override
  State<AutoModDialog> createState() => _AutoModDialogState();
}

class _AutoModDialogState extends State<AutoModDialog> {
  bool _loading = true;
  bool _saving = false;
  String? _error;
  bool _enabled = true;
  List<AutoModRule> _rules = [];
  String? _alertRoom;
  bool _gate = false;
  final _gateRules = TextEditingController();
  int _gateWait = 0;
  ServerBot? _bot;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _gateRules.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final config = await widget.client.serverAutomod(serverId: widget.serverId);
      List<ServerBot> bots = const [];
      try {
        bots = await widget.client.serverBots(serverId: widget.serverId);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _enabled = config.enabled;
        _rules = List.of(config.rules);
        _alertRoom = config.alertRoom;
        _gate = config.gateRules != null;
        _gateRules.text = config.gateRules ?? '';
        _gateWait = config.gateWaitMinutes;
        _bot = bots.where((b) => b.userId.startsWith('@automod:')).firstOrNull;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Couldn\'t load AutoMod: ${errorText(e)}';
        });
      }
    }
  }

  Future<void> _addBot() async {
    final bot = _bot;
    if (bot == null) return;
    setState(() => _saving = true);
    try {
      await widget.client.addBotEverywhere(serverId: widget.serverId, userId: bot.userId);
      await _load();
    } catch (e) {
      setState(() => _error = 'Couldn\'t add AutoMod: ${errorText(e)}');
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _save() async {
    if (_gate && _gateRules.text.trim().isEmpty) {
      setState(() => _error = 'Write the rules newcomers agree to, or turn the join gate off.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.client.setServerAutomod(
        serverId: widget.serverId,
        enabled: _enabled,
        rules: _rules,
        alertRoom: _alertRoom,
      );
      await widget.client.setJoinGate(
        serverId: widget.serverId,
        rules: _gate ? _gateRules.text : null,
        waitMinutes: _gateWait,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Couldn\'t save: ${errorText(e)}';
        });
      }
    }
  }

  Future<void> _editRule(int? index, AutoModKind kind) async {
    final rule = index == null
        ? AutoModRule(
            name: '',
            kind: kind,
            words: const [],
            patterns: const [],
            allow: const [],
            max: kind == AutoModKind.mentions ? 5 : null,
            action: AutoModAction.block,
            enabled: true,
          )
        : _rules[index];
    final edited = await showDialog<AutoModRule>(
      context: context,
      builder: (_) => _RuleDialog(rule: rule),
    );
    if (edited == null || !mounted) return;
    setState(() => index == null ? _rules.add(edited) : _rules[index] = edited);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    TextStyle label() => TextStyle(color: c.textMuted, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.4);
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
                      'AutoMod',
                      style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Rules for what messages may say, and for newcomers, enforced by your homeserver\'s '
                      'AutoMod bot. Moderators are left alone. In encrypted channels it can\'t read messages, '
                      'so only the join gate applies there.',
                      style: TextStyle(color: c.textMuted, fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: ShapeDecoration(color: c.panel, shape: context.shapes.control()),
                              child: Row(
                                children: [
                                  Icon(Icons.smart_toy_outlined, color: bot == null ? c.warning : c.accent),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      bot == null
                                          ? 'Your homeserver doesn\'t offer AutoMod\'s bot, so these rules are kept '
                                                'but nothing enforces them.'
                                          : bot.channels.isEmpty
                                          ? 'AutoMod isn\'t in this server yet.'
                                          : 'AutoMod is in ${bot.channels.length} of this server\'s rooms.',
                                      style: TextStyle(color: c.text, fontSize: 13),
                                    ),
                                  ),
                                  if (bot != null)
                                    TextButton(
                                      onPressed: _saving ? null : _addBot,
                                      child: Text(bot.channels.isEmpty ? 'Add AutoMod' : 'Add to every channel'),
                                    ),
                                ],
                              ),
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              value: _enabled,
                              onChanged: (v) => setState(() => _enabled = v),
                              title: Text('Check messages against the rules', style: TextStyle(color: c.text)),
                            ),
                            Text('RULES', style: label()),
                            const SizedBox(height: 6),
                            for (final (i, r) in _rules.indexed)
                              Card(
                                color: c.panel,
                                margin: const EdgeInsets.only(bottom: 6),
                                child: ListTile(
                                  leading: Icon(autoModKinds[r.kind]!.icon, color: r.enabled ? c.text : c.textFaint),
                                  title: Text(
                                    r.name.isEmpty ? autoModKinds[r.kind]!.label : r.name,
                                    style: TextStyle(color: r.enabled ? c.text : c.textFaint),
                                  ),
                                  subtitle: Text(
                                    '${ruleSummary(r)} · ${autoModActions[r.action]}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(color: c.textMuted, fontSize: 12),
                                  ),
                                  onTap: () => _editRule(i, r.kind),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Switch(
                                        value: r.enabled,
                                        onChanged: (v) => setState(() => _rules[i] = _copy(r, enabled: v)),
                                      ),
                                      IconButton(
                                        tooltip: 'Remove rule',
                                        onPressed: () => setState(() => _rules.removeAt(i)),
                                        icon: Icon(Icons.delete_outline_rounded, color: c.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: PopupMenuButton<AutoModKind>(
                                tooltip: 'Add a rule',
                                color: c.elevated,
                                onSelected: (kind) => _editRule(null, kind),
                                itemBuilder: (_) => [
                                  for (final MapEntry(key: kind, value: k) in autoModKinds.entries)
                                    PopupMenuItem(
                                      value: kind,
                                      child: ListTile(
                                        leading: Icon(k.icon),
                                        title: Text(k.label),
                                        subtitle: Text(k.hint, style: const TextStyle(fontSize: 12)),
                                      ),
                                    ),
                                ],
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.add_rounded, color: c.link),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Add a rule',
                                        style: TextStyle(color: c.link, fontWeight: FontWeight.w600),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text('ALERTS', style: label()),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<String?>(
                              initialValue: widget.channels.any((ch) => ch.$1 == _alertRoom) ? _alertRoom : null,
                              dropdownColor: c.elevated,
                              decoration: InputDecoration(
                                filled: true,
                                fillColor: c.panel,
                                isDense: true,
                                border: const OutlineInputBorder(),
                                helperText: 'Where AutoMod tells moderators what it deleted or flagged',
                              ),
                              items: [
                                const DropdownMenuItem(value: null, child: Text('Nowhere')),
                                for (final (id, name) in widget.channels)
                                  DropdownMenuItem(value: id, child: Text('#$name')),
                              ],
                              onChanged: (v) => setState(() => _alertRoom = v),
                            ),
                            const SizedBox(height: 16),
                            Text('JOIN GATE', style: label()),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              value: _gate,
                              onChanged: (v) => setState(() => _gate = v),
                              title: Text('Newcomers agree to the rules first', style: TextStyle(color: c.text)),
                              subtitle: Text(
                                'Until they do, they can read but not post. Changing the rules asks everyone again.',
                                style: TextStyle(color: c.textMuted, fontSize: 12),
                              ),
                            ),
                            if (_gate) ...[
                              TextField(
                                controller: _gateRules,
                                minLines: 4,
                                maxLines: 10,
                                style: TextStyle(color: c.text),
                                decoration: InputDecoration(
                                  hintText: '1. Be kind.\n2. No spam or self-promotion.\n3. Keep it on topic.',
                                  filled: true,
                                  fillColor: c.panel,
                                  border: const OutlineInputBorder(),
                                  helperText: 'Markdown works',
                                ),
                              ),
                              const SizedBox(height: 8),
                              DropdownButtonFormField<int>(
                                initialValue: const [0, 5, 10, 30, 60].contains(_gateWait) ? _gateWait : 0,
                                dropdownColor: c.elevated,
                                decoration: InputDecoration(
                                  filled: true,
                                  fillColor: c.panel,
                                  isDense: true,
                                  border: const OutlineInputBorder(),
                                  labelText: 'Newcomers wait before posting',
                                ),
                                items: [
                                  for (final m in const [0, 5, 10, 30, 60])
                                    DropdownMenuItem(value: m, child: Text(m == 0 ? 'No wait' : '$m minutes')),
                                ],
                                onChanged: (v) => setState(() => _gateWait = v ?? 0),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                    if (_error case final error?)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(error, style: TextStyle(color: c.mention, fontSize: 13)),
                      ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
                        const SizedBox(width: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
                          onPressed: _saving ? null : _save,
                          child: Text(_saving ? 'Saving…' : 'Save'),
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

/// Edits one rule: what it finds and what it does.
class _RuleDialog extends StatefulWidget {
  const _RuleDialog({required this.rule});

  final AutoModRule rule;

  @override
  State<_RuleDialog> createState() => _RuleDialogState();
}

class _RuleDialogState extends State<_RuleDialog> {
  late final _name = TextEditingController(text: widget.rule.name);
  late final _list = TextEditingController(
    text: switch (widget.rule.kind) {
      AutoModKind.words => widget.rule.words.join('\n'),
      AutoModKind.patterns => widget.rule.patterns.join('\n'),
      AutoModKind.links => widget.rule.allow.join('\n'),
      _ => '',
    },
  );
  late int _max = widget.rule.max ?? 5;
  late AutoModAction _action = widget.rule.action;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _list.dispose();
    super.dispose();
  }

  void _done() {
    final kind = widget.rule.kind;
    final items = _lines(_list.text);
    if (kind == AutoModKind.patterns) {
      for (final p in items) {
        try {
          RegExp(p);
        } on FormatException {
          setState(() => _error = 'Not a pattern: $p');
          return;
        }
      }
    }
    if ((kind == AutoModKind.words || kind == AutoModKind.patterns) && items.isEmpty) {
      setState(() => _error = 'Add at least one.');
      return;
    }
    Navigator.of(context).pop(
      AutoModRule(
        name: _name.text.trim(),
        kind: kind,
        words: kind == AutoModKind.words ? items : const [],
        patterns: kind == AutoModKind.patterns ? items : const [],
        allow: kind == AutoModKind.links ? items : const [],
        max: kind == AutoModKind.mentions ? _max : null,
        action: _action,
        enabled: widget.rule.enabled,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final k = autoModKinds[widget.rule.kind]!;
    InputDecoration field(String hint, {String? helper}) => InputDecoration(
      hintText: hint,
      helperText: helper,
      filled: true,
      fillColor: c.panel,
      isDense: true,
      border: const OutlineInputBorder(),
    );
    return Dialog(
      backgroundColor: c.sidebar,
      insetPadding: const EdgeInsets.all(16),
      shape: context.shapes.surface(12),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                k.label,
                style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(k.hint, style: TextStyle(color: c.textMuted, fontSize: 13)),
              const SizedBox(height: 12),
              TextField(
                controller: _name,
                style: TextStyle(color: c.text),
                decoration: field('Name (optional)'),
              ),
              const SizedBox(height: 8),
              if (widget.rule.kind case AutoModKind.words || AutoModKind.patterns || AutoModKind.links)
                TextField(
                  controller: _list,
                  minLines: 3,
                  maxLines: 8,
                  style: TextStyle(color: c.text),
                  decoration: field(switch (widget.rule.kind) {
                    AutoModKind.words => 'One a line: badword, scam*, free nitro',
                    AutoModKind.patterns => r'One a line: \bbuy\s+now\b',
                    _ => 'Allowed domains, one a line: example.org',
                  }, helper: widget.rule.kind == AutoModKind.links ? 'Their subdomains are allowed too' : null),
                ),
              if (widget.rule.kind == AutoModKind.mentions)
                DropdownButtonFormField<int>(
                  initialValue: _max,
                  dropdownColor: c.elevated,
                  decoration: field('', helper: 'Mentions allowed in one message (@room counts as one)'),
                  items: [
                    for (final n in const [2, 3, 5, 8, 10, 20]) DropdownMenuItem(value: n, child: Text('$n')),
                  ],
                  onChanged: (v) => setState(() => _max = v ?? 5),
                ),
              const SizedBox(height: 12),
              Text(
                'THEN',
                style: TextStyle(color: c.textMuted, fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
              RadioGroup<AutoModAction>(
                groupValue: _action,
                onChanged: (v) => setState(() => _action = v ?? _action),
                child: Column(
                  children: [
                    for (final MapEntry(key: action, value: label) in autoModActions.entries)
                      RadioListTile<AutoModAction>(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        value: action,
                        title: Text(label, style: TextStyle(color: c.text)),
                      ),
                  ],
                ),
              ),
              if (_error case final error?) Text(error, style: TextStyle(color: c.mention, fontSize: 13)),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
                    onPressed: _done,
                    child: const Text('Done'),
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
