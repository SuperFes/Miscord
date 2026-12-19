import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../errors.dart';
import '../l10n.dart';
import '../rust/api/timeline_types.dart';
import '../theme.dart';
import 'command_form.dart';

/// The bot messages answered on this device, by event, with what was
/// picked, as MSC4139 has a client stop a second answer. Kept for a while
/// across restarts; the bot judges anything older.
class PromptAnswers {
  PromptAnswers._();

  static final instance = PromptAnswers._();
  static const _key = 'bot_prompts.answered';
  static const _most = 500;

  final Map<String, String> _answered = {};
  bool _loaded = false;

  Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final json = prefs.getString(_key);
      if (json != null) _answered.addAll((jsonDecode(json) as Map<String, Object?>).cast<String, String>());
    } catch (e) {
      debugPrint('bot prompts: $e');
    }
  }

  Future<String?> of(String eventId) async {
    await _load();
    return _answered[eventId];
  }

  Future<void> remember(String eventId, String answer) async {
    await _load();
    _answered.remove(eventId);
    _answered[eventId] = answer;
    while (_answered.length > _most) {
      _answered.remove(_answered.keys.first);
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(_answered));
    } catch (_) {
      // Answered all the same; it's only forgotten sooner.
    }
  }

  @visibleForTesting
  void reset() {
    _answered.clear();
    _loaded = false;
  }
}

/// Whether [text] is what [validator] asks for: all of it, as an HTML
/// pattern checks. A pattern Dart can't read lets it through for the bot to judge.
bool promptAccepts(String? validator, String text) {
  if (validator == null) return true;
  try {
    return RegExp('^(?:$validator)\$').hasMatch(text);
  } catch (_) {
    return true;
  }
}

/// A bot's buttons, menus and forms under its message (MSC4139), as
/// Discord's components: pressing one answers in the message's thread.
/// Once answered here, the rest go quiet. MSC4604's buttons send their
/// command instead, asking for its arguments first, and stay live.
class BotPromptsView extends StatefulWidget {
  const BotPromptsView({
    super.key,
    required this.prompts,
    required this.eventId,
    required this.onAnswer,
    required this.onOpenLink,
    this.onError,
  });

  final BotPrompts prompts;
  final String eventId;
  final Future<void> Function(String promptId, PromptAnswer answer) onAnswer;

  /// A link button's address and label, to open asking first.
  final void Function(String url, String label) onOpenLink;
  final ValueChanged<String>? onError;

  @override
  State<BotPromptsView> createState() => _BotPromptsViewState();
}

class _BotPromptsViewState extends State<BotPromptsView> {
  String? _answered;
  bool _sending = false;
  final _inputs = <String, TextEditingController>{};
  final _inputErrors = <String, String>{};

  @override
  void initState() {
    super.initState();
    PromptAnswers.instance.of(widget.eventId).then((answer) {
      if (mounted && answer != null) setState(() => _answered = answer);
    });
  }

  @override
  void dispose() {
    for (final c in _inputs.values) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _live => widget.prompts.canAnswer && (_answered == null || widget.prompts.buttons) && !_sending;

  Future<void> _answer(BotPrompt prompt, PromptAnswer answer, String shown) async {
    setState(() => _sending = true);
    try {
      await widget.onAnswer(prompt.id, answer);
      // MSC4604's can be pressed again.
      if (!widget.prompts.buttons) {
        await PromptAnswers.instance.remember(widget.eventId, shown);
        if (mounted) setState(() => _answered = shown);
      }
    } catch (e) {
      widget.onError?.call(errorText(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _copy(String text) async {
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.colors.sidebar,
        title: Text(context.l.promptCopyTitle),
        content: SelectableText(text, key: const ValueKey('prompt-copy-text')),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l.cancel)),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(context.l.copy)),
        ],
      ),
    );
    if (go != true) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(context.l.copied)));
  }

  Future<void> _command(BotPrompt prompt, ButtonCommand command) async {
    if (command.arguments.isEmpty) {
      return _answer(prompt, const PromptAnswer.pressed(), prompt.label);
    }
    final written = await askCommandArguments(
      context,
      title: prompt.label.isEmpty ? command.command : prompt.label,
      arguments: command.arguments,
    );
    if (written == null || !mounted) return;
    await _answer(
      prompt,
      PromptAnswer.filled(
        fields: [for (final e in written.entries) PromptFieldValue(id: e.key, value: e.value)],
      ),
      prompt.label,
    );
  }

  Widget _button(
    BuildContext context,
    BotPrompt prompt,
    PromptStyle style,
    String? url, {
    String? emoji,
    String? copy,
    ButtonCommand? command,
    bool disabled = false,
  }) {
    final c = context.colors;
    final (background, foreground) = switch (style) {
      PromptStyle.primary => (c.accent, c.onAccent),
      PromptStyle.success => (c.online, Colors.white),
      PromptStyle.warning => (c.warning, Colors.black),
      PromptStyle.danger => (c.mention, Colors.white),
      PromptStyle.secondary => (c.elevated, c.text),
    };
    final buttonStyle = FilledButton.styleFrom(
      backgroundColor: background,
      foregroundColor: foreground,
      minimumSize: const Size(0, 34),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    );
    final label = Text.rich(
      TextSpan(
        children: [
          if (emoji != null) TextSpan(text: emoji, style: const TextStyle(fontSize: 16)),
          if (emoji != null && prompt.label.isNotEmpty) const TextSpan(text: ' '),
          TextSpan(text: prompt.label),
        ],
      ),
    );
    if (url != null) {
      // A link opens wherever it's shown, answered or not.
      return FilledButton.icon(
        style: buttonStyle,
        onPressed: () => widget.onOpenLink(url, prompt.label),
        icon: const Icon(Icons.open_in_new_rounded, size: 16),
        label: label,
      );
    }
    if (copy != null) {
      return FilledButton.icon(
        style: buttonStyle,
        onPressed: () => _copy(copy),
        icon: const Icon(Icons.copy_rounded, size: 16),
        label: label,
      );
    }
    final VoidCallback? press = switch (command) {
      _ when disabled || !_live => null,
      final command? => () => _command(prompt, command),
      null => () => _answer(prompt, const PromptAnswer.pressed(), prompt.label),
    };
    return FilledButton(style: buttonStyle, onPressed: press, child: label);
  }

  Widget _prompt(BuildContext context, BotPrompt prompt) {
    final c = context.colors;
    return switch (prompt.kind) {
      BotPromptKind_Button(:final style, :final url, :final emoji, :final copy, :final command, :final disabled) =>
        _button(context, prompt, style, url, emoji: emoji, copy: copy, command: command, disabled: disabled),
      BotPromptKind_Input(:final validator, :final placeholder) => _input(context, prompt, validator, placeholder),
      BotPromptKind_Select(:final options, :final min, :final max, :final placeholder) => OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 34)),
        onPressed: _live ? () => _select(prompt, options, min, max) : null,
        icon: const Icon(Icons.expand_more_rounded, size: 18),
        label: Text(placeholder ?? prompt.label),
      ),
      BotPromptKind_Form(:final title, :final fields) => FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: c.accent,
          foregroundColor: c.onAccent,
          minimumSize: const Size(0, 34),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
        onPressed: _live ? () => _form(prompt, title, fields) : null,
        icon: const Icon(Icons.edit_note_rounded, size: 18),
        label: Text(prompt.label),
      ),
    };
  }

  /// The prompts in the rows their bot asks for (MSC4604's `row`), or all
  /// in one wrapping row.
  List<List<BotPrompt>> _rows() {
    final all = widget.prompts.prompts;
    int? rowOf(BotPrompt p) => switch (p.kind) {
      BotPromptKind_Button(:final row) => row,
      _ => null,
    };
    if (all.any((p) => rowOf(p) == null)) return [all];
    final rows = <int, List<BotPrompt>>{};
    for (final p in all) {
      rows.putIfAbsent(rowOf(p)!, () => []).add(p);
    }
    return [for (final key in rows.keys.toList()..sort()) rows[key]!];
  }

  Widget _input(BuildContext context, BotPrompt prompt, String? validator, String? placeholder) {
    final c = context.colors;
    final controller = _inputs.putIfAbsent(prompt.id, TextEditingController.new);
    void send() {
      final text = controller.text.trim();
      if (text.isEmpty) return;
      if (!promptAccepts(validator, text)) {
        setState(() => _inputErrors[prompt.id] = context.l.promptNotWhatsAsked);
        return;
      }
      setState(() => _inputErrors.remove(prompt.id));
      _answer(prompt, PromptAnswer.typed(text: text), text);
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: TextField(
        controller: controller,
        enabled: _live,
        onSubmitted: (_) => send(),
        style: TextStyle(color: c.text, fontSize: 14),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: c.panel,
          labelText: prompt.label,
          hintText: placeholder,
          errorText: _inputErrors[prompt.id],
          border: const OutlineInputBorder(),
          suffixIcon: IconButton(
            tooltip: context.l.promptSend,
            onPressed: _live ? send : null,
            icon: const Icon(Icons.send_rounded, size: 18),
          ),
        ),
      ),
    );
  }

  Future<void> _select(BotPrompt prompt, List<PromptOption> options, int min, int max) async {
    final picked = await showDialog<List<String>>(
      context: context,
      builder: (_) => _SelectDialog(title: prompt.label, options: options, min: min, max: max),
    );
    if (picked == null || !mounted) return;
    final labels = [
      for (final o in options)
        if (picked.contains(o.id)) o.label,
    ];
    await _answer(prompt, PromptAnswer.picked(ids: picked), '${prompt.label}: ${labels.join(', ')}');
  }

  Future<void> _form(BotPrompt prompt, String title, List<PromptField> fields) async {
    final filled = await showDialog<List<PromptFieldValue>>(
      context: context,
      builder: (_) => _FormDialog(title: title, fields: fields),
    );
    if (filled == null || !mounted) return;
    await _answer(prompt, PromptAnswer.filled(fields: filled), prompt.label);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final prompts = widget.prompts;
    final answered = _answered;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, row) in _rows().indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final prompt in row) _prompt(context, prompt),
                  if (_sending && i == 0)
                    const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                ],
              ),
            ),
          if ((answered != null && !prompts.buttons) || !prompts.canAnswer)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                answered != null ? context.l.promptAnswered(answered) : context.l.promptForSomeoneElse,
                style: TextStyle(color: c.textFaint, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

class _SelectDialog extends StatefulWidget {
  const _SelectDialog({required this.title, required this.options, required this.min, required this.max});

  final String title;
  final List<PromptOption> options;
  final int min;
  final int max;

  @override
  State<_SelectDialog> createState() => _SelectDialogState();
}

class _SelectDialogState extends State<_SelectDialog> {
  final _picked = <String>[];

  bool get _one => widget.max == 1;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ok = _picked.length >= widget.min && _picked.length <= widget.max;
    return AlertDialog(
      backgroundColor: c.sidebar,
      title: Text(widget.title),
      content: SizedBox(
        width: 380,
        child: ListView(
          shrinkWrap: true,
          children: [
            if (!_one)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  context.l.promptPickBetween(widget.min, widget.max),
                  style: TextStyle(color: c.textMuted, fontSize: 12.5),
                ),
              ),
            for (final o in widget.options)
              _one
                  ? ListTile(
                      title: Text(o.label),
                      subtitle: o.description == null ? null : Text(o.description!),
                      onTap: () => Navigator.of(context).pop([o.id]),
                    )
                  : CheckboxListTile(
                      value: _picked.contains(o.id),
                      title: Text(o.label),
                      subtitle: o.description == null ? null : Text(o.description!),
                      onChanged: (on) => setState(() {
                        if (on ?? false) {
                          if (_picked.length < widget.max) _picked.add(o.id);
                        } else {
                          _picked.remove(o.id);
                        }
                      }),
                    ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l.cancel)),
        if (!_one)
          FilledButton(
            onPressed: ok ? () => Navigator.of(context).pop([..._picked]) : null,
            child: Text(context.l.promptSend),
          ),
      ],
    );
  }
}

class _FormDialog extends StatefulWidget {
  const _FormDialog({required this.title, required this.fields});

  final String title;
  final List<PromptField> fields;

  @override
  State<_FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<_FormDialog> {
  late final _controllers = {for (final f in widget.fields) f.id: TextEditingController()};
  final _errors = <String, String>{};

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _send() {
    _errors.clear();
    for (final f in widget.fields) {
      final value = _controllers[f.id]!.text.trim();
      if (f.required_ && value.isEmpty) {
        _errors[f.id] = context.l.promptFieldNeeded(f.label);
      } else if (value.isNotEmpty && !promptAccepts(f.validator, value)) {
        _errors[f.id] = context.l.promptNotWhatsAsked;
      }
    }
    if (_errors.isNotEmpty) return setState(() {});
    Navigator.of(context).pop([
      for (final f in widget.fields)
        if (_controllers[f.id]!.text.trim() case final value when value.isNotEmpty)
          PromptFieldValue(id: f.id, value: value),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AlertDialog(
      backgroundColor: c.sidebar,
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final f in widget.fields)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextField(
                    controller: _controllers[f.id],
                    minLines: f.paragraph ? 3 : 1,
                    maxLines: f.paragraph ? 6 : 1,
                    decoration: InputDecoration(
                      labelText: f.required_ ? '${f.label} *' : f.label,
                      hintText: f.placeholder,
                      errorText: _errors[f.id],
                      filled: true,
                      fillColor: c.panel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l.cancel)),
        FilledButton(onPressed: _send, child: Text(context.l.promptSend)),
      ],
    );
  }
}
