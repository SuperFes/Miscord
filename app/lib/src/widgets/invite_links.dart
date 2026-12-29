import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../l10n.dart';
import '../rust/api/client.dart';
import '../theme.dart';
import 'server_setup.dart';
import '../streamer_mode.dart';

/// The code of an invite link (`https://matrix.example.org/invite/CODE`),
/// when `text` is one; as the core reads them.
String? inviteLinkCode(String text) {
  final uri = Uri.tryParse(text.trim());
  if (uri == null || !(uri.isScheme('https') || uri.isScheme('http'))) return null;
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments case [..., 'invite', final code]) {
    final bare = code.endsWith('.json') ? code.substring(0, code.length - 5) : code;
    return RegExp(r'^[A-Za-z0-9]{6,32}$').hasMatch(bare) ? bare : null;
  }
  return null;
}

/// An invite link read on the sign-in screen, used once they're in: the
/// home screen takes it from here.
final pendingInviteLink = ValueNotifier<String?>(null);

/// How long a link lasts, in seconds (0: forever), as Discord offers.
const inviteExpiries = [1800, 3600, 21600, 43200, 86400, 604800, 2592000, 0];

/// How many times a link may be used (0: no limit), as Discord offers.
const inviteMaxUses = [0, 1, 5, 10, 25, 50, 100];

/// What a new link is set to unless changed: Discord's.
const defaultInviteExpiry = 604800;
const defaultInviteMaxUses = 0;

String inviteExpiryLabel(BuildContext context, int seconds) => switch (seconds) {
  0 => context.l.inviteNeverExpires,
  < 3600 => context.l.inviteMinutes(seconds ~/ 60),
  < 86400 => context.l.inviteHours(seconds ~/ 3600),
  _ => context.l.inviteDays(seconds ~/ 86400),
};

String inviteUsesLabel(BuildContext context, int uses) =>
    uses == 0 ? context.l.inviteNoUseLimit : context.l.inviteUses(uses);

/// What the invite dialog asks of the homeserver's invite links.
class InviteLinkCalls {
  const InviteLinkCalls({required this.available, required this.mine, required this.create});

  /// Whether the homeserver makes invite links.
  final Future<bool> Function() available;

  /// A link of ours to reuse, still going with no use limit.
  final Future<InviteLink?> Function() mine;
  final Future<InviteLink> Function(int maxUses, int expiresIn) create;

  factory InviteLinkCalls.of(MiscordClient client, String space) => InviteLinkCalls(
    available: client.canMakeInviteLinks,
    mine: () async {
      final me = client.userId();
      final links = await client.inviteLinks(space: space);
      final ours = links.links.where((l) => l.creator == me && l.maxUses == 0);
      return ours.isEmpty ? null : ours.reduce((a, b) => a.createdMs >= b.createdMs ? a : b);
    },
    create: (maxUses, expiresIn) => client.createInviteLink(space: space, maxUses: maxUses, expiresIn: expiresIn),
  );
}

/// The invite dialog's link, from the homeserver's invite links: ours if we
/// have one going, else a button that makes one; its settings change it.
class InviteLinkSection extends StatefulWidget {
  const InviteLinkSection({super.key, required this.calls, required this.name, this.fallback});

  final InviteLinkCalls calls;
  final String name;

  /// Shown when the homeserver makes no invite links.
  final Widget? fallback;

  @override
  State<InviteLinkSection> createState() => _InviteLinkSectionState();
}

class _InviteLinkSectionState extends State<InviteLinkSection> {
  bool? _available;
  InviteLink? _link;
  bool _working = false;
  bool _copied = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final available = await widget.calls.available();
      final link = available ? await widget.calls.mine().catchError((Object _) => null) : null;
      if (!mounted) return;
      setState(() {
        _available = available;
        _link = link;
      });
    } catch (e) {
      if (mounted) setState(() => _available = false);
    }
  }

  Future<void> _create(int maxUses, int expiresIn) async {
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      final link = await widget.calls.create(maxUses, expiresIn);
      if (!mounted) return;
      setState(() {
        _link = link;
        _copied = false;
      });
    } catch (e) {
      if (mounted) setState(() => _error = context.l.couldntMakeAnInviteLink(errorText(e)));
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _edit() async {
    final link = _link;
    final chosen = await showDialog<(int, int)>(
      context: context,
      builder: (_) => InviteLinkSettingsDialog(
        expiry: link == null ? defaultInviteExpiry : _expiryOf(link),
        maxUses: link?.maxUses ?? defaultInviteMaxUses,
      ),
    );
    if (chosen != null && mounted) await _create(chosen.$2, chosen.$1);
  }

  /// The choice closest to what [link] was made with.
  static int _expiryOf(InviteLink link) {
    final ends = link.expiresAtMs;
    if (ends == null) return 0;
    final seconds = ((ends - link.createdMs).toInt() / 1000).round();
    return inviteExpiries.where((e) => e != 0).reduce((a, b) => (a - seconds).abs() <= (b - seconds).abs() ? a : b);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final available = _available;
    if (available == null) return const SizedBox(height: 40);
    if (!available) return widget.fallback ?? const SizedBox.shrink();
    final link = _link;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(context.l.orSendAServerInviteLink),
        if (link == null)
          FilledButton.icon(
            key: const ValueKey('create invite link'),
            onPressed: _working ? null : () => _create(defaultInviteMaxUses, defaultInviteExpiry),
            icon: _working
                ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.link_rounded, size: 18),
            label: Text(context.l.createInviteLink),
          )
        else
          Container(
            padding: const EdgeInsets.only(left: 12),
            decoration: ShapeDecoration(color: c.elevated, shape: context.shapes.field()),
            child: Row(
              children: [
                Expanded(
                  child: StreamerHidden(
                    what: StreamerHides.links,
                    compact: true,
                    child: SelectableText(link.url, maxLines: 1, style: TextStyle(color: c.text, fontSize: 14)),
                  ),
                ),
                if (sharesLinks(context))
                  IconButton(
                    tooltip: context.l.share,
                    onPressed: () => shareLink(context, link.url, name: widget.name),
                    icon: Icon(Icons.share_rounded, color: c.textMuted, size: 20),
                  ),
                Padding(
                  padding: const EdgeInsets.all(4),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(80, 36),
                      backgroundColor: _copied ? c.online : null,
                    ),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: link.url));
                      if (mounted) setState(() => _copied = true);
                    },
                    child: Text(_copied ? context.l.copied : context.l.copy),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 6),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (link != null)
              Text(
                [
                  link.expiresAtMs == null
                      ? context.l.yourInviteLinkNeverExpires
                      : context.l.yourInviteLinkExpiresIn(inviteExpiryLabel(context, _expiryOf(link))),
                  if (link.maxUses != 0) inviteUsesLabel(context, link.maxUses),
                  if (link.signsUp) context.l.newcomersCanSignUpWithIt,
                ].join(' · '),
                style: TextStyle(color: c.textMuted, fontSize: 12),
              ),
            TextButton(
              key: const ValueKey('edit invite link'),
              onPressed: _working ? null : _edit,
              child: Text(link == null ? context.l.inviteLinkSettings : context.l.editInviteLink),
            ),
          ],
        ),
        if (_error case final error?) Text(error, style: TextStyle(color: c.mention, fontSize: 12)),
      ],
    );
  }
}

/// How long a new link lasts and how many may use it: (seconds, uses).
class InviteLinkSettingsDialog extends StatefulWidget {
  const InviteLinkSettingsDialog({super.key, required this.expiry, required this.maxUses});

  final int expiry;
  final int maxUses;

  @override
  State<InviteLinkSettingsDialog> createState() => _InviteLinkSettingsDialogState();
}

class _InviteLinkSettingsDialogState extends State<InviteLinkSettingsDialog> {
  late int _expiry = inviteExpiries.contains(widget.expiry) ? widget.expiry : defaultInviteExpiry;
  late int _maxUses = inviteMaxUses.contains(widget.maxUses) ? widget.maxUses : defaultInviteMaxUses;

  @override
  Widget build(BuildContext context) => SetupDialog(
    title: context.l.inviteLinkSettings,
    body: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FieldLabel(context.l.expireAfter),
        DropdownButtonFormField<int>(
          key: const ValueKey('invite expiry'),
          initialValue: _expiry,
          items: [
            for (final e in inviteExpiries) DropdownMenuItem(value: e, child: Text(inviteExpiryLabel(context, e))),
          ],
          onChanged: (e) => setState(() => _expiry = e ?? _expiry),
        ),
        const SizedBox(height: 16),
        FieldLabel(context.l.maxNumberOfUses),
        DropdownButtonFormField<int>(
          key: const ValueKey('invite uses'),
          initialValue: _maxUses,
          items: [for (final u in inviteMaxUses) DropdownMenuItem(value: u, child: Text(inviteUsesLabel(context, u)))],
          onChanged: (u) => setState(() => _maxUses = u ?? _maxUses),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.cancel)),
      FilledButton(
        style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
        onPressed: () => Navigator.pop(context, (_expiry, _maxUses)),
        child: Text(context.l.generateANewLink),
      ),
    ],
  );
}

/// What the invite links page asks of the homeserver.
class InviteLinksCalls {
  const InviteLinksCalls({required this.list, required this.revoke, required this.nameOf});

  final Future<InviteLinks> Function() list;
  final Future<void> Function(String code) revoke;

  /// A person's name, for who made a link.
  final String Function(String userId) nameOf;
}

/// A server's invite links still going, with who made them and how often
/// they've been used, for ending them.
class InviteLinksDialog extends StatefulWidget {
  const InviteLinksDialog({super.key, required this.calls, required this.serverName});

  final InviteLinksCalls calls;
  final String serverName;

  @override
  State<InviteLinksDialog> createState() => _InviteLinksDialogState();
}

class _InviteLinksDialogState extends State<InviteLinksDialog> {
  InviteLinks? _links;
  String? _error;
  final _ending = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final links = await widget.calls.list();
      if (!mounted) return;
      setState(() {
        _links = links;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = context.l.couldntLoadTheInviteLinks(errorText(e)));
    }
  }

  Future<void> _end(InviteLink link) async {
    setState(() => _ending.add(link.code));
    try {
      await widget.calls.revoke(link.code);
      if (mounted) {
        setState(
          () => _links = InviteLinks(
            links: [...?_links?.links.where((l) => l.code != link.code)],
            mayManage: _links?.mayManage ?? false,
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _ending.remove(link.code));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final links = _links;
    return SetupDialog(
      title: context.l.inviteLinks,
      subtitle: links == null || links.mayManage ? null : context.l.onlyYourOwnInviteLinks,
      error: _error,
      body: links == null
          ? const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          : links.links.isEmpty
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                context.l.noInviteLinksGoing(widget.serverName),
                textAlign: TextAlign.center,
                style: TextStyle(color: c.textFaint, fontSize: 13),
              ),
            )
          : ListView(
              shrinkWrap: true,
              children: [
                for (final link in links.links)
                  ListTile(
                    key: ValueKey(link.code),
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      link.code,
                      style: TextStyle(color: c.text, fontFamily: 'monospace'),
                    ),
                    subtitle: Text(
                      [
                        context.l.madeBy(widget.calls.nameOf(link.creator)),
                        link.maxUses == 0
                            ? context.l.inviteUsedTimes(link.uses)
                            : context.l.inviteUsedOf(link.uses, link.maxUses),
                        switch (link.expiresAtMs) {
                          null => context.l.inviteNeverExpires,
                          final ms => context.l.inviteExpiresOn(
                            DateFormat.MMMd().add_jm().format(DateTime.fromMillisecondsSinceEpoch(ms.toInt())),
                          ),
                        },
                      ].join(' · '),
                      style: TextStyle(color: c.textMuted, fontSize: 12),
                    ),
                    trailing: _ending.contains(link.code)
                        ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : TextButton(
                            onPressed: () => _end(link),
                            style: TextButton.styleFrom(foregroundColor: c.mention),
                            child: Text(context.l.endInviteLink),
                          ),
                  ),
              ],
            ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(context.l.done))],
    );
  }
}

/// An invite link read on the sign-in screen: the server it joins, who
/// invited them, and their invite code for signing up.
class InviteJoinCard extends StatelessWidget {
  const InviteJoinCard({super.key, required this.info});

  final InviteInfo info;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final token = info.registrationToken;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: c.chat, borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            context.l.joiningServer(info.name),
            style: TextStyle(color: c.text, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            info.inviterName.isEmpty
                ? context.l.inviteSignInOrMake(info.name)
                : context.l.invitedYouSignInOrMake(info.inviterName, info.name),
            style: TextStyle(color: c.textMuted, fontSize: 13),
          ),
          if (token != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: context.l.yourInviteCodeIfItAsks),
                        TextSpan(
                          text: token,
                          style: TextStyle(color: c.text, fontFamily: 'monospace', fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                    style: TextStyle(color: c.textMuted, fontSize: 13),
                  ),
                ),
                IconButton(
                  tooltip: context.l.copy,
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  onPressed: () => Clipboard.setData(ClipboardData(text: token)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
