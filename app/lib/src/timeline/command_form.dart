import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../rust/api/bot_commands.dart';
import '../theme.dart';

/// A bot command's arguments, each in a box of its own labelled with its
/// name and what the bot says it is, as Discord's: a number box for a
/// number, yes or no for a switch, a menu for choices. The values come back
/// by name, as typed; the core checks and types them as it sends.
class CommandArgumentsForm extends StatefulWidget {
  const CommandArgumentsForm({
    super.key,
    required this.arguments,
    required this.onChanged,
    this.onSubmit,
    this.errors,
    this.inline = false,
  });

  /// Side by side, as chips in the message box, rather than one above
  /// another.
  final bool inline;

  final List<BotArgument> arguments;

  /// Every box's text, by argument name, on each change.
  final ValueChanged<Map<String, String>> onChanged;

  /// Enter in the last box.
  final VoidCallback? onSubmit;

  /// What's wrong with a box, by argument name.
  final Map<String, String>? errors;

  @override
  State<CommandArgumentsForm> createState() => _CommandArgumentsFormState();
}

/// Whether [values] fills every argument that isn't optional, and numbers
/// are numbers; what's wrong with each that doesn't, by name.
Map<String, String> commandArgumentErrors(L l, List<BotArgument> arguments, Map<String, String> values) {
  final errors = <String, String>{};
  for (final a in arguments) {
    final value = (values[a.name] ?? '').trim();
    if (value.isEmpty) {
      if (!a.optional) errors[a.name] = l.commandArgumentNeeded;
      continue;
    }
    if (a.kind == 'integer') {
      final words = a.variadic ? value.split(RegExp(r'\s+')) : [value];
      if (words.any((w) => int.tryParse(w) == null)) errors[a.name] = l.commandArgumentNumber;
    }
  }
  return errors;
}

class _CommandArgumentsFormState extends State<CommandArgumentsForm> {
  late final Map<String, TextEditingController> _text = {
    for (final a in widget.arguments)
      if (a.kind != 'boolean' && !(a.kind == 'enum' && a.choices.isNotEmpty && !a.variadic))
        a.name: TextEditingController(text: a.default_ ?? ''),
  };
  late final Map<String, String> _picked = {
    for (final a in widget.arguments)
      if (!_text.containsKey(a.name)) a.name: a.default_ ?? (a.kind == 'boolean' && !a.optional ? 'no' : ''),
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onChanged(_values);
    });
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, String> get _values => {for (final e in _text.entries) e.key: e.value.text, ..._picked};

  String? _hint(BuildContext context, BotArgument a) {
    final l = context.l;
    final one = switch (a.kind) {
      'user_id' => '@name:server',
      'room_id' => l.commandArgumentRoomHint,
      'room_alias' => '#name:server',
      'event_id' || 'permalink' => l.commandArgumentMessageHint,
      'server_name' => 'example.org',
      'enum' => a.choices.join(', '),
      _ => null,
    };
    if (!a.variadic) return one;
    return one == null ? l.commandArgumentSeveral : '$one · ${l.commandArgumentSeveral}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l = context.l;
    final last = widget.arguments.isEmpty ? null : widget.arguments.last.name;
    Widget box(Widget child) => widget.inline
        ? SizedBox(width: 200, child: child)
        : Padding(padding: const EdgeInsets.only(bottom: 10), child: child);
    final boxes = [
      for (final a in widget.arguments)
        box(
          Builder(
            builder: (context) {
              final label = a.optional ? a.name : '${a.name} *';
              final error = widget.errors?[a.name];
              final helper = a.description.isEmpty ? null : a.description;
              if (a.kind == 'boolean') {
                return InputDecorator(
                  key: ValueKey('command-argument-${a.name}'),
                  decoration: InputDecoration(
                    labelText: label,
                    helperText: helper,
                    errorText: error,
                    filled: true,
                    fillColor: c.panel,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    emptySelectionAllowed: a.optional,
                    segments: [
                      ButtonSegment(value: 'yes', label: Text(l.yes)),
                      ButtonSegment(value: 'no', label: Text(l.no)),
                    ],
                    selected: {if (_picked[a.name]!.isNotEmpty) _picked[a.name]!},
                    onSelectionChanged: (s) {
                      setState(() => _picked[a.name] = s.isEmpty ? '' : s.first);
                      widget.onChanged(_values);
                    },
                  ),
                );
              }
              if (!_text.containsKey(a.name)) {
                return DropdownButtonFormField<String>(
                  key: ValueKey('command-argument-${a.name}'),
                  initialValue: a.choices.contains(_picked[a.name]) ? _picked[a.name] : null,
                  decoration: InputDecoration(
                    labelText: label,
                    helperText: helper,
                    errorText: error,
                    filled: true,
                    fillColor: c.panel,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    if (a.optional) DropdownMenuItem(value: '', child: Text(l.commandArgumentNone)),
                    for (final choice in a.choices) DropdownMenuItem(value: choice, child: Text(choice)),
                  ],
                  onChanged: (v) {
                    setState(() => _picked[a.name] = v ?? '');
                    widget.onChanged(_values);
                  },
                );
              }
              final number = a.kind == 'integer' && !a.variadic;
              return TextField(
                key: ValueKey('command-argument-${a.name}'),
                controller: _text[a.name],
                autofocus: a == widget.arguments.first,
                keyboardType: number ? const TextInputType.numberWithOptions(signed: true) : null,
                inputFormatters: number ? [FilteringTextInputFormatter.allow(RegExp(r'^-?\d*'))] : null,
                textInputAction: a.name == last ? TextInputAction.done : TextInputAction.next,
                onChanged: (_) => widget.onChanged(_values),
                onSubmitted: a.name == last ? (_) => widget.onSubmit?.call() : null,
                style: TextStyle(color: c.text, fontSize: 14),
                decoration: InputDecoration(
                  labelText: label,
                  hintText: _hint(context, a),
                  helperText: helper,
                  errorText: error,
                  filled: true,
                  fillColor: c.panel,
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
              );
            },
          ),
        ),
    ];
    if (widget.inline) return Wrap(spacing: 8, runSpacing: 8, children: boxes);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: boxes);
  }
}

/// Asks for [arguments] in a dialog titled [title]; what was written in
/// each box by name, or null when it's closed.
Future<Map<String, String>?> askCommandArguments(
  BuildContext context, {
  required String title,
  required List<BotArgument> arguments,
}) => showDialog<Map<String, String>>(
  context: context,
  builder: (_) => _CommandDialog(title: title, arguments: arguments),
);

class _CommandDialog extends StatefulWidget {
  const _CommandDialog({required this.title, required this.arguments});

  final String title;
  final List<BotArgument> arguments;

  @override
  State<_CommandDialog> createState() => _CommandDialogState();
}

class _CommandDialogState extends State<_CommandDialog> {
  var _values = <String, String>{};
  Map<String, String>? _errors;

  void _send() {
    final errors = commandArgumentErrors(context.l, widget.arguments, _values);
    if (errors.isNotEmpty) return setState(() => _errors = errors);
    Navigator.of(context).pop(_values);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: context.colors.sidebar,
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: CommandArgumentsForm(
            arguments: widget.arguments,
            errors: _errors,
            onChanged: (v) => _values = v,
            onSubmit: _send,
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(context.l.cancel)),
        FilledButton(key: const ValueKey('command-send'), onPressed: _send, child: Text(context.l.promptSend)),
      ],
    );
  }
}
