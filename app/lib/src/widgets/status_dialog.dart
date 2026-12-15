/// Setting a custom status in a small box, from the user panel, rather
/// than down in Edit profile: its emoji, its text and when it clears, and
/// whether our messages carry it.
library;

import 'dart:async';
import 'dart:convert';

import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';

import '../appearance_sync.dart' show AccountSettings;
import '../clock.dart';
import '../errors.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'emoji_picker.dart';
import 'server_setup.dart' show SetupDialog;
import '../l10n.dart';

/// How long a status can last, as Discord offers; [Duration.zero] keeps it
/// until it's cleared, and a day or a week run to the end of today or of
/// the week.
List<(Duration, String)> get statusLasts => [
  (Duration.zero, words.dontClear),
  (Duration(minutes: 30), '30 minutes'),
  (Duration(hours: 1), '1 hour'),
  (Duration(hours: 4), '4 hours'),
  (Duration(days: 1), words.today),
  (Duration(days: 7), words.thisWeek),
];

/// When a status set now for [lasts] clears.
DateTime statusClears(Duration lasts) {
  final now = clock();
  final midnight = DateTime(now.year, now.month, now.day + 1);
  return switch (lasts.inDays) {
    1 => midnight,
    7 => midnight.add(Duration(days: DateTime.sunday - now.weekday)),
    _ => now.add(lasts),
  };
}

/// "Until 17:30", or "Until Tue 17:30" past today.
String statusExpiry(DateTime at, BuildContext context) {
  final now = clock();
  final time = MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(at));
  final today = at.year == now.year && at.month == now.month && at.day == now.day;
  if (today) return words.until(time);
  return words.until2(_weekday(at), time);
}

/// [at]'s day, short, in the app's language: in English where the dates of
/// it haven't been loaded (a test without the app's localizations).
String _weekday(DateTime at) {
  try {
    return intl.DateFormat.E(words.localeName).format(at);
  } catch (_) {
    return const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][at.weekday - 1];
  }
}

/// The longest status text, as the core keeps it on messages.
const statusMax = 128;

/// The account's settings type for putting our status on our messages:
/// `{"enabled": true}`, read by the core as it sends.
const messageStatusKind = 'com.miscord.message_status';

/// The status box. [save] sets the status (null clears it); [onMessages]
/// is where "Put my status on my messages" is kept.
Future<void> showStatusDialog(
  BuildContext context, {
  required UserStatus? current,
  required Future<void> Function(UserStatus? status) save,
  required AccountSettings onMessages,
}) => showDialog<void>(
  context: context,
  builder: (_) => StatusDialog(current: current, save: save, onMessages: onMessages),
);

class StatusDialog extends StatefulWidget {
  const StatusDialog({super.key, required this.current, required this.save, required this.onMessages});

  final UserStatus? current;
  final Future<void> Function(UserStatus? status) save;
  final AccountSettings onMessages;

  @override
  State<StatusDialog> createState() => _StatusDialogState();
}

class _StatusDialogState extends State<StatusDialog> {
  late final _text = TextEditingController(text: widget.current?.text ?? '');
  late String _emoji = widget.current?.emoji ?? '';
  late BigInt? _expires = widget.current?.expiresTs;
  bool _saving = false;
  String? _error;

  UserStatus? get _status {
    final text = _text.text.trim();
    return text.isEmpty && _emoji.isEmpty ? null : UserStatus(emoji: _emoji, text: text, expiresTs: _expires);
  }

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.save(_status);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = context.l.couldntSetYourStatus(errorText(e));
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SetupDialog(
      title: context.l.setACustomStatus,
      error: _error,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              EmojiPickerAnchor(
                onPick: (emoji) => setState(() => _emoji = emoji),
                builder: (context, toggle, _) => IconButton(
                  tooltip: context.l.statusEmoji,
                  onPressed: toggle,
                  icon: _emoji.isEmpty
                      ? Icon(Icons.add_reaction_outlined, color: c.textMuted)
                      : Text(_emoji, style: const TextStyle(fontSize: 22)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _text,
                  autofocus: true,
                  maxLength: statusMax,
                  style: TextStyle(color: c.text),
                  decoration: InputDecoration(
                    hintText: context.l.whatsUp,
                    hintStyle: TextStyle(color: c.textFaint),
                    counterText: '',
                  ),
                  onSubmitted: (_) => _saving ? null : _save(),
                ),
              ),
              if (_status != null)
                IconButton(
                  tooltip: context.l.clearStatus,
                  onPressed: () => setState(() {
                    _emoji = '';
                    _text.clear();
                    _expires = null;
                  }),
                  icon: Icon(Icons.close_rounded, color: c.textMuted),
                ),
            ],
          ),
          Row(
            children: [
              Text(context.l.clearAfter, style: TextStyle(color: c.textMuted)),
              const SizedBox(width: 12),
              Flexible(
                child: DropdownButton<Duration?>(
                  isExpanded: true,
                  value: _expires == null ? Duration.zero : null,
                  hint: Text(
                    statusExpiry(DateTime.fromMillisecondsSinceEpoch(_expires?.toInt() ?? 0), context),
                    style: TextStyle(color: c.text),
                  ),
                  dropdownColor: c.panel,
                  items: [
                    for (final (lasts, label) in statusLasts)
                      DropdownMenuItem(
                        value: lasts,
                        child: Text(label, style: TextStyle(color: c.text)),
                      ),
                  ],
                  onChanged: (lasts) => setState(() {
                    _expires = switch (lasts) {
                      null || Duration.zero => null,
                      final d => BigInt.from(statusClears(d).millisecondsSinceEpoch),
                    };
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          StatusOnMessagesSwitch(account: widget.onMessages),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(80, 36)),
          onPressed: _saving ? null : _save,
          child: Text(context.l.save),
        ),
      ],
    );
  }
}

/// "Put my status on my messages", kept in the account so every device
/// follows it, and saved as it's flipped.
class StatusOnMessagesSwitch extends StatefulWidget {
  const StatusOnMessagesSwitch({super.key, required this.account});

  final AccountSettings account;

  @override
  State<StatusOnMessagesSwitch> createState() => _StatusOnMessagesSwitchState();
}

class _StatusOnMessagesSwitchState extends State<StatusOnMessagesSwitch> {
  bool _on = false;
  late final StreamSubscription<String> _sub;

  @override
  void initState() {
    super.initState();
    _sub = widget.account.watch().listen((json) {
      final on = messageStatusOn(json);
      if (mounted && on != _on) setState(() => _on = on);
    }, onError: (Object e) => debugPrint('status on messages: $e'));
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }

  Future<void> _set(bool on) async {
    setState(() => _on = on);
    try {
      await widget.account.save(jsonEncode({'enabled': on}));
    } catch (e) {
      debugPrint('status on messages: $e');
      if (mounted) setState(() => _on = !on);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      value: _on,
      onChanged: _set,
      title: Text(context.l.putMyStatusOnMyMessages, style: TextStyle(color: c.text)),
      subtitle: Text(context.l.eachMessageKeepsTheStatusYou, style: TextStyle(color: c.textMuted, fontSize: 12)),
    );
  }
}

/// Whether [json] (the account's setting) turns it on.
@visibleForTesting
bool messageStatusOn(String json) {
  try {
    final decoded = jsonDecode(json);
    return decoded is Map && decoded['enabled'] == true;
  } on FormatException {
    return false;
  }
}
