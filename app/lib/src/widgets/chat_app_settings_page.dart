import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../l10n.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../screens/settings_screen.dart' show SettingsPage;
import '../theme.dart';

/// Settings → Other chat apps → an app's settings: where its chats show,
/// its notifications, and whether people on it see us read and type. Kept
/// in the account, so every device follows them.
class ChatAppSettingsView extends StatefulWidget {
  const ChatAppSettingsView({super.key, required this.client, required this.bridge});

  final MiscordClient client;
  final ChatBridge bridge;

  /// Opens it as its own page.
  static Future<void> open(BuildContext context, {required MiscordClient client, required ChatBridge bridge}) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => SettingsPage(
            title: bridge.name,
            children: [ChatAppSettingsView(client: client, bridge: bridge)],
          ),
        ),
      );

  @override
  State<ChatAppSettingsView> createState() => _ChatAppSettingsViewState();
}

class _ChatAppSettingsViewState extends State<ChatAppSettingsView> {
  ChatAppSettings? _settings;
  ServerList? _list;
  StreamSubscription<ServerList>? _servers;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
    _servers = widget.client.watchServers().listen((list) {
      if (mounted) setState(() => _list = list);
    });
  }

  @override
  void dispose() {
    _servers?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final settings = await widget.client.chatAppSettings(app: widget.bridge.id);
    if (mounted) setState(() => _settings = settings);
  }

  Future<void> _save(ChatAppSettings settings) async {
    final before = _settings;
    setState(() {
      _settings = settings;
      _error = null;
    });
    try {
      await widget.client.setChatAppSettings(app: widget.bridge.id, settings: settings);
    } catch (e) {
      if (mounted) {
        setState(() {
          _settings = before;
          _error = errorText(e);
        });
      }
    }
  }

  ChatAppSettings _with(
    ChatAppSettings s, {
    ChatAppDms? inDms,
    List<String>? picked,
    bool? rail,
    bool? readReceipts,
    bool? typing,
  }) => ChatAppSettings(
    spaces: s.spaces,
    inDms: inDms ?? s.inDms,
    picked: picked ?? s.picked,
    rail: rail ?? s.rail,
    readReceipts: readReceipts ?? s.readReceipts,
    typing: typing ?? s.typing,
  );

  /// The app's places on the rail.
  List<Server> get _servers2 => [
    for (final server in _list?.servers ?? const <Server>[])
      if (_settings?.spaces.contains(server.spaceId) ?? false) server,
  ];

  /// Its chats, by name, for picking which show in Direct Messages.
  List<Channel> get _chats {
    final dms = {
      for (final chat in _list?.appChats ?? const <AppChat>[])
        if (chat.app == widget.bridge.id) chat.roomId,
    };
    final seen = <String>{};
    return [
      for (final server in _servers2)
        for (final ch in [...server.channels, ...server.categories.expand((c) => c.channels)])
          if (ch.joined && dms.contains(ch.roomId) && seen.add(ch.roomId)) ch,
    ]..sort((a, b) => (a.name ?? a.roomId).toLowerCase().compareTo((b.name ?? b.roomId).toLowerCase()));
  }

  /// The level its chats share, or null when they differ.
  NotifyLevel? get _level {
    final servers = _servers2;
    if (servers.isEmpty) return null;
    if (servers.every((s) => s.muted)) return NotifyLevel.mute;
    final levels = {
      for (final server in servers)
        for (final ch in [...server.channels, ...server.categories.expand((c) => c.channels)])
          if (ch.joined) ch.notify,
    };
    return levels.length == 1 ? levels.single : null;
  }

  Future<void> _setLevel(NotifyLevel level) async {
    try {
      for (final space in _settings?.spaces ?? const <String>[]) {
        await widget.client.setServerNotifyLevel(spaceId: space, level: level);
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final s = _settings;
    if (s == null) {
      return const Center(
        child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()),
      );
    }
    final app = widget.bridge.name;
    Widget title(String text) => Text(
      text,
      style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
    );
    Widget detail(String text) => Text(text, style: TextStyle(color: c.textMuted, fontSize: 13, height: 1.35));
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 6),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.4),
      ),
    );
    final chats = _chats;
    final level = _level;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.spaces.isEmpty) detail(context.l.appSettingsBeforeSigningIn(app)),
        heading(context.l.whereItsChatsGo),
        SwitchListTile(
          key: const ValueKey('chat-app-rail'),
          contentPadding: EdgeInsets.zero,
          value: s.rail,
          onChanged: (on) => _save(_with(s, rail: on)),
          title: title(context.l.onTheServerList),
          subtitle: detail(context.l.appOnTheServerListDetail(app)),
        ),
        const SizedBox(height: 8),
        title(context.l.appChatsInDirectMessages),
        const SizedBox(height: 4),
        detail(s.rail ? context.l.inDirectMessagesDetail(app) : context.l.inDirectMessagesOffTheList(app)),
        const SizedBox(height: 8),
        SegmentedButton<ChatAppDms>(
          key: const ValueKey('chat-app-dms'),
          segments: [
            ButtonSegment(value: ChatAppDms.none, label: Text(context.l.dmsNone)),
            ButtonSegment(value: ChatAppDms.picked, label: Text(context.l.dmsPicked)),
            ButtonSegment(value: ChatAppDms.all, label: Text(context.l.dmsAll)),
          ],
          selected: {s.rail ? s.inDms : ChatAppDms.all},
          onSelectionChanged: s.rail ? (picked) => _save(_with(s, inDms: picked.single)) : null,
        ),
        if (s.rail && s.inDms == ChatAppDms.picked) ...[
          const SizedBox(height: 8),
          if (chats.isEmpty)
            detail(context.l.noAppChatsToPick(app))
          else
            for (final chat in chats)
              CheckboxListTile(
                key: ValueKey('chat-app-pick-${chat.roomId}'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: s.picked.contains(chat.roomId),
                onChanged: (on) => _save(
                  _with(
                    s,
                    picked: [
                      for (final id in s.picked)
                        if (id != chat.roomId) id,
                      if (on ?? false) chat.roomId,
                    ],
                  ),
                ),
                title: Text(chat.name ?? chat.roomId, style: TextStyle(color: c.text)),
              ),
        ],
        heading(context.l.notifications),
        if (_servers2.isEmpty)
          detail(context.l.appNotificationsOnceSignedIn(app))
        else
          SegmentedButton<NotifyLevel>(
            key: const ValueKey('chat-app-notify'),
            emptySelectionAllowed: true,
            segments: [
              ButtonSegment(value: NotifyLevel.all, label: Text(context.l.allMessages)),
              ButtonSegment(value: NotifyLevel.mentions, label: Text(context.l.onlyMentions)),
              ButtonSegment(value: NotifyLevel.mute, label: Text(context.l.nothing)),
            ],
            selected: level == null ? const {} : {level},
            onSelectionChanged: (picked) {
              if (picked.isNotEmpty) _setLevel(picked.single);
            },
          ),
        heading(context.l.whatPeopleThereSee(app)),
        SwitchListTile(
          key: const ValueKey('chat-app-receipts'),
          contentPadding: EdgeInsets.zero,
          value: s.readReceipts,
          onChanged: (on) => _save(_with(s, readReceipts: on)),
          title: title(context.l.sendReadReceipts),
          subtitle: detail(context.l.appReadReceiptsDetail(app)),
        ),
        SwitchListTile(
          key: const ValueKey('chat-app-typing'),
          contentPadding: EdgeInsets.zero,
          value: s.typing,
          onChanged: (on) => _save(_with(s, typing: on)),
          title: title(context.l.showWhenYoureTyping),
          subtitle: detail(context.l.appTypingDetail(app)),
        ),
        if (_error case final e?) ...[const SizedBox(height: 8), Text(e, style: TextStyle(color: c.mention))],
      ],
    );
  }
}
