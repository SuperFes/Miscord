import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../appearance_sync.dart' show AccountSettings;
import '../theme.dart';

/// The account data the choice is kept in, read by the core.
const reactionNotifyKind = 'com.miscord.reaction_notifications';

/// Where reactions to our messages notify.
enum ReactionNotify {
  off('off', 'Never'),
  direct('direct', 'In direct messages'),
  everywhere('everywhere', 'Everywhere');

  const ReactionNotify(this.key, this.label);

  final String key;
  final String label;

  static ReactionNotify of(String json) {
    try {
      final decoded = jsonDecode(json);
      if (decoded is Map) return values.where((v) => v.key == decoded['where']).firstOrNull ?? off;
    } on FormatException {
      // Unreadable: off, as it starts.
    }
    return off;
  }
}

/// Whether someone reacting to one of our messages notifies, and where;
/// kept in the account, so every device of ours does the same.
class ReactionNotifySetting extends StatefulWidget {
  const ReactionNotifySetting({super.key, required this.account});

  final AccountSettings account;

  @override
  State<ReactionNotifySetting> createState() => _ReactionNotifySettingState();
}

class _ReactionNotifySettingState extends State<ReactionNotifySetting> {
  ReactionNotify _value = ReactionNotify.off;
  late final StreamSubscription<String> _sub;

  @override
  void initState() {
    super.initState();
    _sub = widget.account.watch().listen((json) {
      final value = ReactionNotify.of(json);
      if (mounted && value != _value) setState(() => _value = value);
    }, onError: (Object e) => debugPrint('reaction notifications: $e'));
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }

  Future<void> _set(ReactionNotify value) async {
    final before = _value;
    setState(() => _value = value);
    try {
      await widget.account.save(jsonEncode({'where': value.key}));
    } catch (e) {
      debugPrint('reaction notifications: $e');
      if (mounted) setState(() => _value = before);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Reactions to your messages',
                style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
              ),
            ),
            const SizedBox(width: 12),
            DropdownButton<ReactionNotify>(
              value: _value,
              dropdownColor: c.panel,
              items: [
                for (final v in ReactionNotify.values)
                  DropdownMenuItem(
                    value: v,
                    child: Text(v.label, style: TextStyle(color: c.text)),
                  ),
              ],
              onChanged: (v) {
                if (v != null && v != _value) _set(v);
              },
            ),
          ],
        ),
        Text(
          'Never in muted conversations. Your homeserver can\'t push these, so they come while Miscord is '
          'open or checking in the background.',
          style: TextStyle(color: c.textMuted, fontSize: 12, height: 1.3),
        ),
      ],
    );
  }
}
