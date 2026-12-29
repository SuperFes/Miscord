import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../l10n.dart';
import '../rust/api/client.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'server_setup.dart' show confirmDanger;
import '../streamer_mode.dart';

/// A channel's webhooks and feeds, kept by the homeserver's hookshot, as
/// Discord's Integrations → Webhooks: anything that can POST posts in the
/// channel through a webhook's secret URL, and a feed's new entries are
/// posted as they come.
class ChannelHooksPage extends StatefulWidget {
  const ChannelHooksPage({
    super.key,
    required this.client,
    required this.serverId,
    required this.roomId,
    required this.channelName,
  });

  final MiscordClient client;
  final String serverId;
  final String roomId;
  final String channelName;

  @override
  State<ChannelHooksPage> createState() => _ChannelHooksPageState();
}

class _ChannelHooksPageState extends State<ChannelHooksPage> {
  /// Null while loading; then whether there's a hookshot and the hooks.
  ({bool available, List<Hook> hooks})? _state;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final hooks = await widget.client.channelHooks(roomId: widget.roomId);
      if (!mounted) return;
      setState(() {
        _state = (available: hooks != null, hooks: hooks ?? const []);
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  void _say(String text) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text)));

  /// Runs [action], saying what went wrong; reloads after.
  Future<T?> _run<T>(Future<T> Function() action) async {
    setState(() => _busy = true);
    try {
      return await action();
    } catch (e) {
      if (mounted) _say(errorText(e));
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
      await _load();
    }
  }

  Future<void> _newWebhook() async {
    final name = await _askText(context, title: context.l.newWebhook, label: context.l.webhookName, initial: '');
    if (name == null || !mounted) return;
    final hook = await _run(
      () => widget.client.createWebhook(serverId: widget.serverId, roomId: widget.roomId, name: name),
    );
    if (hook?.url case final url? when mounted) await showWebhookUrl(context, name: hook!.name, url: url);
  }

  Future<void> _newFeed() async {
    final feed = await showDialog<(String, String)>(context: context, builder: (_) => const _FeedDialog());
    if (feed == null || !mounted) return;
    final hook = await _run(
      () => widget.client.createFeed(serverId: widget.serverId, roomId: widget.roomId, url: feed.$1, label: feed.$2),
    );
    if (hook != null && mounted) _say(context.l.followingFeed(hook.name));
  }

  Future<void> _rename(Hook hook) async {
    final name = await _askText(
      context,
      title: hook.kind == HookKind.webhook ? context.l.renameWebhook : context.l.renameFeed,
      label: hook.kind == HookKind.webhook ? context.l.webhookName : context.l.feedLabel,
      initial: hook.name == hook.url ? '' : hook.name,
    );
    if (name == null || !mounted) return;
    await _run(() => widget.client.renameHook(roomId: widget.roomId, hook: hook, name: name));
  }

  Future<void> _remove(Hook hook) async {
    final webhook = hook.kind == HookKind.webhook;
    final sure = await confirmDanger(
      context,
      title: webhook ? context.l.deleteWebhookTitle(hook.name) : context.l.stopFollowingFeedTitle(hook.name),
      body: webhook ? context.l.deleteWebhookBody : context.l.stopFollowingFeedBody,
      action: webhook ? context.l.deletePageAction : context.l.stopFollowing,
    );
    if (!sure || !mounted) return;
    await _run(() => widget.client.removeHook(roomId: widget.roomId, id: hook.id));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = _state;
    final Widget body;
    if (state == null) {
      body = Center(
        child: _error == null ? const CircularProgressIndicator() : Text(_error!, style: TextStyle(color: c.textMuted)),
      );
    } else if (!state.available) {
      body = Padding(
        padding: const EdgeInsets.all(24),
        child: Text(context.l.noHookshot, style: TextStyle(color: c.textMuted)),
      );
    } else {
      final webhooks = [...state.hooks.where((h) => h.kind == HookKind.webhook)];
      final feeds = [...state.hooks.where((h) => h.kind == HookKind.feed)];
      body = ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _Section(
            title: context.l.webhooks,
            explained: context.l.webhooksExplained,
            action: FilledButton.icon(
              key: const ValueKey('new-webhook'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
              onPressed: _busy ? null : _newWebhook,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(context.l.newWebhook),
            ),
            empty: context.l.noWebhooksYet,
            children: [
              for (final hook in webhooks)
                _HookTile(
                  hook: hook,
                  busy: _busy,
                  onCopy: hook.url == null
                      ? null
                      : () async {
                          await Clipboard.setData(ClipboardData(text: hook.url!));
                          if (context.mounted) _say(context.l.webhookUrlCopied);
                        },
                  onRename: () => _rename(hook),
                  onRemove: () => _remove(hook),
                ),
            ],
          ),
          const SizedBox(height: 24),
          _Section(
            title: context.l.feeds,
            explained: context.l.feedsExplained,
            action: FilledButton.icon(
              key: const ValueKey('new-feed'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
              onPressed: _busy ? null : _newFeed,
              icon: const Icon(Icons.rss_feed_rounded, size: 18),
              label: Text(context.l.followAFeed),
            ),
            empty: context.l.noFeedsYet,
            children: [
              for (final hook in feeds)
                _HookTile(hook: hook, busy: _busy, onRename: () => _rename(hook), onRemove: () => _remove(hook)),
            ],
          ),
        ],
      );
    }
    return Scaffold(
      backgroundColor: c.chat,
      appBar: AppBar(backgroundColor: c.chat, title: Text('${context.l.webhooksAndFeeds} · ${widget.channelName}')),
      body: body,
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.explained,
    required this.action,
    required this.empty,
    required this.children,
  });

  final String title;
  final String explained;
  final Widget action;
  final String empty;
  final List<Widget> children;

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
                title,
                style: TextStyle(color: c.text, fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
            action,
          ],
        ),
        const SizedBox(height: 6),
        Text(explained, style: TextStyle(color: c.textMuted, fontSize: 13)),
        const SizedBox(height: 10),
        if (children.isEmpty) Text(empty, style: TextStyle(color: c.textFaint, fontSize: 13)) else ...children,
      ],
    );
  }
}

class _HookTile extends StatelessWidget {
  const _HookTile({
    required this.hook,
    required this.busy,
    required this.onRename,
    required this.onRemove,
    this.onCopy,
  });

  final Hook hook;
  final bool busy;
  final VoidCallback? onCopy;
  final VoidCallback onRename;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final webhook = hook.kind == HookKind.webhook;
    final url = hook.url;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        key: ValueKey('hook-${hook.id}'),
        tileColor: c.sidebar,
        leading: Icon(webhook ? Icons.webhook_rounded : Icons.rss_feed_rounded, color: c.textMuted),
        title: Text(
          hook.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
        ),
        subtitle: switch ((webhook, url)) {
          (true, null) => Text(context.l.webhookUrlHidden, style: TextStyle(color: c.textFaint, fontSize: 12)),
          (true, _) => Text(context.l.webhookUrlSecret, style: TextStyle(color: c.textMuted, fontSize: 12)),
          (false, final url?) when url != hook.name => Text(
            url,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: c.textMuted, fontSize: 12),
          ),
          _ => null,
        },
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (onCopy != null)
              IconButton(
                tooltip: context.l.copyWebhookUrl,
                onPressed: busy ? null : onCopy,
                icon: const Icon(Icons.copy_rounded, size: 18),
              ),
            if (hook.canEdit) ...[
              IconButton(
                tooltip: webhook ? context.l.renameWebhook : context.l.renameFeed,
                onPressed: busy ? null : onRename,
                icon: const Icon(Icons.edit_rounded, size: 18),
              ),
              IconButton(
                tooltip: webhook ? context.l.deletePageAction : context.l.stopFollowing,
                onPressed: busy ? null : onRemove,
                icon: Icon(Icons.delete_outline_rounded, size: 18, color: c.mention),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shows a new webhook's URL once made, to copy.
Future<void> showWebhookUrl(BuildContext context, {required String name, required String url}) => showDialog<void>(
  context: context,
  builder: (dialog) => AlertDialog(
    backgroundColor: dialog.colors.sidebar,
    title: Text(context.l.webhookMade(name)),
    content: SizedBox(
      width: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l.webhookMadeExplained, style: TextStyle(color: dialog.colors.textMuted)),
          const SizedBox(height: 12),
          StreamerHidden(
            what: StreamerHides.links,
            child: SelectableText(
              url,
              key: const ValueKey('webhook-url'),
              style: TextStyle(color: dialog.colors.text, fontFamily: 'monospace', fontSize: 13),
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(dialog), child: Text(context.l.done)),
      FilledButton.icon(
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: url));
          if (dialog.mounted) Navigator.pop(dialog);
        },
        icon: const Icon(Icons.copy_rounded, size: 18),
        label: Text(context.l.copyWebhookUrl),
      ),
    ],
  ),
);

Future<String?> _askText(
  BuildContext context, {
  required String title,
  required String label,
  required String initial,
}) async => (await showDialog<String>(
  context: context,
  builder: (_) => _NameDialog(title: title, label: label, initial: initial),
))?.trim();

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.label, required this.initial});

  final String title;
  final String label;
  final String initial;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: context.colors.sidebar,
    title: Text(widget.title),
    content: SizedBox(
      width: 400,
      child: TextField(
        key: const ValueKey('hook-name'),
        controller: _text,
        autofocus: true,
        maxLength: 64,
        decoration: InputDecoration(labelText: widget.label),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
      FilledButton(
        key: const ValueKey('hook-name-save'),
        onPressed: () => Navigator.pop(context, _text.text),
        child: Text(context.l.save),
      ),
    ],
  );
}

class _FeedDialog extends StatefulWidget {
  const _FeedDialog();

  @override
  State<_FeedDialog> createState() => _FeedDialogState();
}

class _FeedDialogState extends State<_FeedDialog> {
  final _url = TextEditingController();
  final _label = TextEditingController();

  @override
  void dispose() {
    _url.dispose();
    _label.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    void done() => Navigator.pop(context, (_url.text.trim(), _label.text.trim()));
    return AlertDialog(
      backgroundColor: c.sidebar,
      title: Text(context.l.followAFeed),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.l.feedUrlExplained, style: TextStyle(color: c.textMuted, fontSize: 13)),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('feed-url'),
              controller: _url,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(labelText: context.l.feedUrl, hintText: 'https://'),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('feed-label'),
              controller: _label,
              decoration: InputDecoration(labelText: context.l.feedLabelOptional),
              onSubmitted: (_) => done(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
        ListenableBuilder(
          listenable: _url,
          builder: (context, _) => FilledButton(
            key: const ValueKey('feed-follow'),
            onPressed: _url.text.trim().isEmpty ? null : done,
            child: Text(context.l.follow),
          ),
        ),
      ],
    );
  }
}
