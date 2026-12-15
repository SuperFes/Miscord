import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../media.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import 'code_block.dart' show codePalette, highlightCode;
import '../l10n.dart';

/// Whether links to code get cards, a choice in Settings → Privacy, since
/// GitHub, GitLab and Codeberg are asked about them straight from the device.
final codeCardsEnabled = ValueNotifier(true);

const _codeCardsKey = 'code_cards_enabled';

Future<void> loadCodeCardSettings() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    codeCardsEnabled.value = prefs.getBool(_codeCardsKey) ?? true;
  } catch (e) {
    debugPrint('code cards: $e');
  }
}

Future<void> setCodeCardsEnabled(bool on) async {
  codeCardsEnabled.value = on;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_codeCardsKey, on);
}

final _github = RegExp(
  r'^https://(www\.)?github\.com/[^/]+/[^/]+/(issues/\d+|pull/\d+|commit/[0-9a-fA-F]{7,}|blob/.+#L\d+)',
);
final _gitlab = RegExp(
  r'^https://gitlab\.com/.+/-/(issues/\d+|merge_requests/\d+|commit/[0-9a-fA-F]{7,}|blob/.+#L\d+)',
);
final _codeberg = RegExp(
  r'^https://codeberg\.org/[^/]+/[^/]+/(issues/\d+|pulls/\d+|commit/[0-9a-fA-F]{7,}|src/(branch|commit|tag)/.+#L\d+)',
);

/// Whether [url] links to code the core makes a card for: an issue, pull
/// request, commit or lines of a file on GitHub, GitLab or Codeberg.
bool isCodeLink(String url) => _github.hasMatch(url) || _gitlab.hasMatch(url) || _codeberg.hasMatch(url);

/// The highlighter's language for a file, from its extension.
String? languageOf(String path) {
  final dot = path.lastIndexOf('.');
  if (dot < 0) return null;
  return switch (path.substring(dot + 1).toLowerCase()) {
    'rs' => 'rust',
    'dart' => 'dart',
    'py' => 'python',
    'js' || 'mjs' || 'cjs' || 'jsx' => 'javascript',
    'ts' || 'tsx' => 'typescript',
    'go' => 'go',
    'c' || 'h' => 'c',
    'cc' || 'cpp' || 'cxx' || 'hpp' || 'hh' => 'cpp',
    'java' => 'java',
    'kt' || 'kts' => 'kotlin',
    'swift' => 'swift',
    'rb' => 'ruby',
    'php' => 'php',
    'cs' => 'cs',
    'lua' => 'lua',
    'sh' || 'bash' || 'zsh' => 'bash',
    'yml' || 'yaml' => 'yaml',
    'json' => 'json',
    'toml' || 'ini' || 'cfg' => 'ini',
    'md' => 'markdown',
    'html' || 'xml' || 'svg' => 'xml',
    'css' => 'css',
    'sql' => 'sql',
    'nix' => 'nix',
    _ => null,
  };
}

/// Cards for a message's links to code, under it.
class CodeCards extends StatelessWidget {
  const CodeCards({super.key, required this.urls, required this.onOpen});

  final List<String> urls;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [for (final url in urls) _CardLoader(key: ValueKey(url), url: url, onOpen: onOpen)],
  );
}

class _CardLoader extends StatefulWidget {
  const _CardLoader({super.key, required this.url, required this.onOpen});

  final String url;
  final ValueChanged<String> onOpen;

  @override
  State<_CardLoader> createState() => _CardLoaderState();
}

class _CardLoaderState extends State<_CardLoader> {
  Future<CodeCard?>? _card;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _card ??= MediaScope.maybeOf(context)?.codeCard(widget.url);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<CodeCard?>(
    future: _card,
    builder: (context, snap) => switch (snap.data) {
      final card? => CodeCardView(card: card, onOpen: widget.onOpen),
      // Nothing until it's here, as for link previews.
      null => const SizedBox.shrink(),
    },
  );
}

/// One link's card, as GitHub's own embeds on Discord: the repository,
/// what it is and where it stands, coloured down the side by its state.
class CodeCardView extends StatelessWidget {
  const CodeCardView({super.key, required this.card, required this.onOpen});

  final CodeCard card;
  final ValueChanged<String> onOpen;

  static const _open = Color(0xFF3FB950);
  static const _merged = Color(0xFFA371F7);
  static const _closed = Color(0xFFF85149);
  static const _grey = Color(0xFF8B949E);

  (Color, IconData, String)? get _state => switch ((card.kind, card.state)) {
    (_, CodeCardState.draft) => (_grey, Icons.edit_note_rounded, 'Draft'),
    (CodeCardKind.pullRequest, CodeCardState.open) => (_open, Icons.merge_type_rounded, 'Open'),
    (_, CodeCardState.open) => (_open, Icons.adjust_rounded, 'Open'),
    (_, CodeCardState.merged) => (_merged, Icons.merge_rounded, 'Merged'),
    (CodeCardKind.pullRequest, CodeCardState.closed) => (_closed, Icons.do_not_disturb_on_outlined, 'Closed'),
    (_, CodeCardState.closed) => (_merged, Icons.check_circle_outline_rounded, 'Closed'),
    (_, CodeCardState.notPlanned) => (_grey, Icons.block_rounded, words.notPlanned),
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final state = _state;
    final edge = state?.$1 ?? c.border;
    final kind = switch (card.kind) {
      CodeCardKind.issue => 'Issue',
      CodeCardKind.pullRequest => card.forge == 'GitLab' ? context.l.mergeRequest : context.l.pullRequest,
      CodeCardKind.commit => 'Commit',
      CodeCardKind.lines => 'Code',
    };
    final meta = [
      ?card.shortSha,
      ?card.author,
      if (card.comments case final n? when n > 0) '$n ${n == 1 ? 'comment' : 'comments'}',
    ];
    return Container(
      constraints: const BoxConstraints(maxWidth: 520),
      margin: const EdgeInsets.only(top: 6),
      decoration: ShapeDecoration(color: c.sidebar, shape: context.shapes.control()),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: edge),
            Expanded(
              child: InkWell(
                onTap: () => onOpen(card.url),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${card.forge} · ${card.repo} · $kind',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.textMuted, fontSize: 12),
                      ),
                      const SizedBox(height: 4),
                      Text.rich(
                        TextSpan(
                          children: [
                            if (card.number case final n?)
                              TextSpan(
                                text: '#$n ',
                                style: TextStyle(color: c.textMuted),
                              ),
                            TextSpan(text: card.kind == CodeCardKind.lines ? _linesTitle : card.title),
                          ],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: c.link, fontWeight: FontWeight.w600),
                      ),
                      if (state != null || meta.isNotEmpty || card.additions != null) ...[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (state != null) _StateChip(color: state.$1, icon: state.$2, label: state.$3),
                            if (meta.isNotEmpty)
                              Text(meta.join(' · '), style: TextStyle(color: c.textMuted, fontSize: 12)),
                            if (card.additions case final n?)
                              Text(
                                '+$n',
                                style: const TextStyle(color: _open, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            if (card.deletions case final n?)
                              Text(
                                '−$n',
                                style: const TextStyle(color: _closed, fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                          ],
                        ),
                      ],
                      if (card.labels.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Wrap(spacing: 4, runSpacing: 4, children: [for (final l in card.labels) _LabelChip(label: l)]),
                      ],
                      if (card.lines.isNotEmpty) ...[const SizedBox(height: 8), _Snippet(card: card)],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A file link's title: its path and lines.
  String get _linesTitle {
    final first = card.firstLine ?? 1;
    final last = first + card.lines.length - 1;
    return '${card.title}  L$first${last > first ? '–$last' : ''}';
  }
}

class _StateChip extends StatelessWidget {
  const _StateChip({required this.color, required this.icon, required this.label});

  final Color color;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(6, 2, 8, 2),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: Colors.white),
        const SizedBox(width: 3),
        Text(
          label,
          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}

class _LabelChip extends StatelessWidget {
  const _LabelChip({required this.label});

  final CodeLabel label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hex = label.color;
    final color = hex == null ? c.textMuted : Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        border: Border.all(color: color.withValues(alpha: 0.6)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label.name,
        style: TextStyle(color: Color.lerp(color, c.text, 0.35), fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// A file link's lines, numbered and coloured by the file's language.
class _Snippet extends StatelessWidget {
  const _Snippet({required this.card});

  final CodeCard card;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final first = card.firstLine ?? 1;
    final style = TextStyle(fontFamily: 'monospace', fontSize: 12.5, height: 1.45, color: c.text);
    final width = '${first + card.lines.length - 1}'.length;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: ShapeDecoration(color: c.chat, shape: context.shapes.control()),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [for (var i = 0; i < card.lines.length; i++) '${first + i}'.padLeft(width)].join('\n'),
              style: style.copyWith(color: c.textFaint),
            ),
            const SizedBox(width: 12),
            Text.rich(
              TextSpan(
                style: style,
                children: highlightCode(card.lines.join('\n'), languageOf(card.title), codePalette(context)),
              ),
              softWrap: false,
            ),
          ],
        ),
      ),
    );
  }
}
