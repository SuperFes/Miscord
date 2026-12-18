import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'errors.dart';
import 'l10n.dart';
import 'rust/api/client.dart';
import 'rust/api/types.dart';
import 'theme.dart';
import 'timeline/open_link.dart';

/// Whether cards ask linked accounts' sites, from this device, if they
/// link back; Settings → Privacy.
final linkChecksEnabled = ValueNotifier(true);

const _linkChecksKey = 'link_checks_enabled';

Future<void> loadLinkCheckSettings() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    linkChecksEnabled.value = prefs.getBool(_linkChecksKey) ?? true;
  } catch (e) {
    debugPrint('link checks: $e');
  }
}

Future<void> setLinkChecksEnabled(bool on) async {
  linkChecksEnabled.value = on;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_linkChecksKey, on);
}

/// The site's name.
String linkedAccountSite(LinkedAccountKind kind) => switch (kind) {
  LinkedAccountKind.steam => 'Steam',
  LinkedAccountKind.twitch => 'Twitch',
  LinkedAccountKind.youtube => 'YouTube',
  LinkedAccountKind.github => 'GitHub',
  LinkedAccountKind.mastodon => 'Mastodon',
  LinkedAccountKind.bluesky => 'Bluesky',
  LinkedAccountKind.website => 'Website',
};

/// The kinds a role can be linked to: those whose site can be asked
/// whether the account says it's theirs (not Twitch or YouTube).
const linkedRoleKinds = [
  LinkedAccountKind.github,
  LinkedAccountKind.steam,
  LinkedAccountKind.mastodon,
  LinkedAccountKind.bluesky,
  LinkedAccountKind.website,
];

IconData linkedAccountIcon(LinkedAccountKind kind) => switch (kind) {
  LinkedAccountKind.steam => Icons.sports_esports_rounded,
  LinkedAccountKind.twitch => Icons.live_tv_rounded,
  LinkedAccountKind.youtube => Icons.smart_display_rounded,
  LinkedAccountKind.github => Icons.code_rounded,
  LinkedAccountKind.mastodon => Icons.forum_rounded,
  LinkedAccountKind.bluesky => Icons.cloud_rounded,
  LinkedAccountKind.website => Icons.language_rounded,
};

/// The account as people say it: a name, a handle, a site.
String linkedAccountLabel(LinkedAccount link) {
  final uri = Uri.tryParse(link.url);
  if (uri == null) return link.url;
  final path = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  final last = path.isEmpty ? '' : path.last;
  return switch (link.kind) {
    LinkedAccountKind.github || LinkedAccountKind.twitch => last,
    LinkedAccountKind.youtube => last.startsWith('@') ? last : 'YouTube',
    LinkedAccountKind.steam => path.firstOrNull == 'id' ? last : 'Steam',
    LinkedAccountKind.mastodon => '$last@${uri.host}',
    LinkedAccountKind.bluesky => '@$last',
    LinkedAccountKind.website => '${uri.host}${uri.path == '/' ? '' : uri.path}',
  };
}

typedef LinkChecker = Future<LinkCheck> Function(LinkedAccount account, String userId);

/// What each account's site said, asked once a run: cards open and close
/// often, the answer rarely changes.
class LinkChecks {
  LinkChecks([LinkChecker? check])
    : _check = check ?? ((account, userId) => checkLinkedAccount(account: account, userId: userId));

  final LinkChecker _check;
  final _asked = <String, Future<LinkCheck>>{};

  Future<LinkCheck> of(LinkedAccount account, String userId) =>
      _asked.putIfAbsent('$userId ${account.url}', () => _check(account, userId));

  static LinkChecks shared = LinkChecks();
}

/// A card's linked accounts: each opens its page, with a ✓ when it links
/// back to this Matrix account.
class LinkedAccountsView extends StatelessWidget {
  const LinkedAccountsView({super.key, required this.userId, required this.links, this.checks});

  final String userId;
  final List<LinkedAccount> links;
  final LinkChecks? checks;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: linkChecksEnabled,
    builder: (context, checking, _) => Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final link in links)
          _LinkChip(link: link, check: checking ? (checks ?? LinkChecks.shared).of(link, userId) : null),
      ],
    ),
  );
}

class _LinkChip extends StatelessWidget {
  const _LinkChip({required this.link, required this.check});

  final LinkedAccount link;
  final Future<LinkCheck>? check;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return FutureBuilder<LinkCheck>(
      future: check,
      builder: (context, said) {
        final back = said.data == LinkCheck.linksBack;
        return Tooltip(
          message: back
              ? context.l.linkedAccountLinksBack(linkedAccountSite(link.kind))
              : '${linkedAccountSite(link.kind)} · ${link.url}',
          child: Material(
            color: c.panel,
            shape: StadiumBorder(side: BorderSide(color: c.textFaint.withValues(alpha: 0.3))),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () => openLink(context, link.url),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(linkedAccountIcon(link.kind), size: 15, color: c.textMuted),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        linkedAccountLabel(link),
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.text, fontSize: 13),
                      ),
                    ),
                    if (back) ...[
                      const SizedBox(width: 4),
                      Icon(Icons.verified_rounded, key: ValueKey('links-back ${link.url}'), size: 14, color: c.online),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Tidies what was typed into an account, or says what's wrong; the
/// client's, but for tests.
typedef LinkTidier = LinkedAccount Function(LinkedAccountKind kind, String typed);

LinkedAccount _tidy(LinkedAccountKind kind, String typed) => tidyLinkedAccount(kind: kind, typed: typed);

/// The profile editor's list: add an account (its site and what you type),
/// remove one.
class LinkedAccountsEditor extends StatefulWidget {
  const LinkedAccountsEditor({
    super.key,
    required this.links,
    required this.onChanged,
    this.enabled = true,
    this.tidy = _tidy,
  });

  final List<LinkedAccount> links;
  final ValueChanged<List<LinkedAccount>> onChanged;
  final bool enabled;
  final LinkTidier tidy;

  /// The most a profile shows, as the core keeps.
  static const max = 8;

  @override
  State<LinkedAccountsEditor> createState() => _LinkedAccountsEditorState();
}

class _LinkedAccountsEditorState extends State<LinkedAccountsEditor> {
  LinkedAccountKind _kind = LinkedAccountKind.steam;
  final _typed = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  String _hint(BuildContext context) => switch (_kind) {
    LinkedAccountKind.steam => context.l.linkedAccountHintSteam,
    LinkedAccountKind.twitch || LinkedAccountKind.github => context.l.linkedAccountHintName,
    LinkedAccountKind.youtube => '@handle',
    LinkedAccountKind.mastodon => '@you@mastodon.social',
    LinkedAccountKind.bluesky => 'you.bsky.social',
    LinkedAccountKind.website => 'example.com',
  };

  void _add() {
    if (_typed.text.trim().isEmpty) return;
    try {
      final link = widget.tidy(_kind, _typed.text);
      if (widget.links.any((l) => l.url == link.url)) {
        setState(() => _error = context.l.linkedAccountAlready);
        return;
      }
      widget.onChanged([...widget.links, link]);
      _typed.clear();
      setState(() => _error = null);
    } catch (e) {
      setState(() => _error = errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final full = widget.links.length >= LinkedAccountsEditor.max;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, link) in widget.links.indexed)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(linkedAccountIcon(link.kind), color: c.textMuted),
            title: Text(linkedAccountLabel(link), style: TextStyle(color: c.text)),
            subtitle: Text(link.url, style: TextStyle(color: c.textFaint, fontSize: 12)),
            trailing: IconButton(
              tooltip: context.l.removeLinkedAccount,
              onPressed: widget.enabled ? () => widget.onChanged([...widget.links]..removeAt(i)) : null,
              icon: Icon(Icons.close_rounded, color: c.textMuted),
            ),
          ),
        if (!full)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButton<LinkedAccountKind>(
                key: const ValueKey('linked-kind'),
                value: _kind,
                dropdownColor: c.elevated,
                onChanged: widget.enabled ? (k) => setState(() => _kind = k ?? _kind) : null,
                items: [
                  for (final k in LinkedAccountKind.values)
                    DropdownMenuItem(
                      value: k,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(linkedAccountIcon(k), size: 18),
                          const SizedBox(width: 8),
                          Text(linkedAccountSite(k)),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: const ValueKey('linked-typed'),
                  controller: _typed,
                  enabled: widget.enabled,
                  onSubmitted: (_) => _add(),
                  decoration: InputDecoration(
                    hintText: _hint(context),
                    errorText: _error,
                    errorMaxLines: 2,
                    filled: true,
                    fillColor: c.panel,
                    isDense: true,
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                key: const ValueKey('linked-add'),
                tooltip: context.l.addLinkedAccount,
                onPressed: widget.enabled ? _add : null,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(context.l.linkedAccountsHowToCheck, style: TextStyle(color: c.textFaint, fontSize: 12)),
        ),
      ],
    );
  }
}
