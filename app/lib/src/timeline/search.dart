import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart' show KeyUpEvent, LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../screen_security.dart';
import '../rust/api/client.dart';
import '../rust/api/search.dart';
import '../rust/api/types.dart';
import '../theme.dart';
import '../widgets/avatar.dart';
import '../clock.dart';
import 'message_tile.dart' show formatStamp, touchPlatform;
import 'search_query.dart';
import 'threads.dart' show PanelHeader, threadIcon;
import '../l10n.dart';

const searchIcon = Icons.search_rounded;

/// What a search covers: a label for the chip, and its rooms.
typedef SearchScope = ({String label, List<String> rooms});

/// Wait this long after typing stops before searching.
const _typingPause = Duration(milliseconds: 400);

/// A box in the channel header that opens search, like Discord's.
class SearchButton extends StatelessWidget {
  const SearchButton({super.key, required this.onPressed, this.wide = true});

  final VoidCallback onPressed;

  /// A box with "Search" in it; narrower, just the icon.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (!wide) {
      return IconButton(
        tooltip: context.l.search,
        onPressed: onPressed,
        icon: Icon(searchIcon, size: 22, color: c.textMuted),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Tooltip(
        message: context.l.searchCtrlF,
        waitDuration: const Duration(milliseconds: 600),
        child: Material(
          color: c.rail,
          shape: context.shapes.control(6),
          child: InkWell(
            onTap: onPressed,
            customBorder: context.shapes.control(6),
            child: SizedBox(
              width: 180,
              height: 28,
              child: Row(
                children: [
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(context.l.search, style: TextStyle(color: c.textFaint, fontSize: 13)),
                  ),
                  Icon(searchIcon, size: 16, color: c.textFaint),
                  const SizedBox(width: 6),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A search as its panel left it: what was searched, where, what came
/// back and how far it had paged.
class _KeptSearch {
  _KeptSearch({
    required this.query,
    required this.scope,
    required this.results,
    required this.more,
    required this.search,
    required this.problem,
    required this.at,
  });

  final String query;
  final int scope;
  final List<MessageNotification> results;
  final bool more;
  final MessageSearch? search;
  final String? problem;
  final DateTime at;
}

/// The last few searches, by [SearchPanel.memoryKey], newest last.
final _kept = <String, _KeptSearch>{};

/// How long a kept search's results are shown as they were, before it's
/// searched again for what's come in since.
const _keptFor = Duration(minutes: 5);

void _keep(String key, _KeptSearch search) {
  _kept.remove(key)?.search?.dispose();
  _kept[key] = search;
  while (_kept.length > 5) {
    _kept.remove(_kept.keys.first)?.search?.dispose();
  }
}

/// Forgets every kept search.
void forgetSearches() {
  for (final kept in _kept.values) {
    kept.search?.dispose();
  }
  _kept.clear();
}

/// Searches messages in one of [scopes] and lists what it finds, newest
/// first; tapping one opens it.
class SearchPanel extends StatefulWidget {
  const SearchPanel({
    super.key,
    required this.client,
    required this.scopes,
    required this.onOpen,
    required this.onClose,
    required this.placeOf,
    this.query = '',
    this.onQueryChanged,
    this.members = const [],
    this.channels = const {},
    this.memoryKey,
  });

  /// Where its search is kept while the panel's closed: the scope picked,
  /// and the results, for a few minutes.
  final String? memoryKey;

  /// Who `from:` can name.
  final List<Member> members;

  /// Channels `in:` can name: name to room ID.
  final Map<String, String> channels;

  final MiscordClient client;

  /// Widest first: a server, then the channel.
  final List<SearchScope> scopes;
  final ValueChanged<MessageNotification> onOpen;
  final VoidCallback onClose;

  /// The channel or conversation a result is in, by room ID.
  final String Function(MessageNotification message) placeOf;

  /// What to search for at first.
  final String query;

  /// Keeps the query, so the panel comes back with it.
  final ValueChanged<String>? onQueryChanged;

  @override
  State<SearchPanel> createState() => _SearchPanelState();
}

class _SearchPanelState extends State<SearchPanel> {
  late final _field = TextEditingController(text: widget.query);
  late final _focus = FocusNode(onKeyEvent: _key);

  /// The result the arrow keys are on; Enter opens it.
  int? _selected;
  final _tileKeys = <int, GlobalKey>{};
  int _scope = 0;
  Timer? _pause;

  MessageSearch? _search;
  List<MessageNotification> _results = const [];
  bool _loading = false;
  bool _more = false;
  Object? _error;

  /// The query [_results] are for.
  String _searched = '';

  /// Why the query can't be searched, such as a `from:` naming no one.
  String? _problem;

  @override
  void initState() {
    super.initState();
    // Suggestions follow the box's focus and text.
    _focus.addListener(() => setState(() {}));
    final kept = switch (widget.memoryKey) {
      final key? => _kept.remove(key),
      null => null,
    };
    if (kept != null && kept.scope < widget.scopes.length) _scope = kept.scope;
    if (kept != null && kept.query == widget.query.trim() && clock().difference(kept.at) < _keptFor) {
      _searched = kept.query;
      _results = kept.results;
      _more = kept.more;
      _search = kept.search;
      _problem = kept.problem;
    } else if (widget.query.trim().isNotEmpty) {
      kept?.search?.dispose();
      _run();
    } else {
      kept?.search?.dispose();
      WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
    }
  }

  @override
  void didUpdateWidget(SearchPanel old) {
    super.didUpdateWidget(old);
    if (_scope >= widget.scopes.length) {
      _scope = 0;
      _run();
    } else if (_scope >= old.scopes.length || !listEquals(old.scopes[_scope].rooms, widget.scopes[_scope].rooms)) {
      // "This channel" is another channel now.
      _run();
    }
  }

  @override
  void dispose() {
    _pause?.cancel();
    if (widget.memoryKey case final key? when _searched.isNotEmpty || _scope != 0) {
      _keep(
        key,
        _KeptSearch(
          query: _searched,
          scope: _scope,
          results: _results,
          more: _more,
          search: _search,
          problem: _problem,
          at: clock(),
        ),
      );
    } else {
      _search?.dispose();
    }
    _field.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed(String text) {
    setState(() {});
    widget.onQueryChanged?.call(text);
    _pause?.cancel();
    _pause = Timer(_typingPause, _run);
  }

  /// Starts the search over for the current query and scope.
  void _run() {
    _pause?.cancel();
    final query = _field.text.trim();
    _search?.dispose();
    _search = null;
    final request = buildSearch(parseQuery(query), members: widget.members, channels: widget.channels, now: clock());
    setState(() {
      _searched = query;
      _results = const [];
      _selected = null;
      _error = null;
      _more = false;
      _problem = request.problem;
    });
    if (query.isEmpty || widget.scopes.isEmpty || request.problem != null) return;
    _search = widget.client.searchMessages(
      query: request.text,
      roomIds: request.rooms ?? widget.scopes[_scope].rooms,
      filters: request.filters,
    );
    _next();
  }

  /// Up and Down move through the results from the box.
  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || _results.isEmpty) return KeyEventResult.ignored;
    final step = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowUp => -1,
      LogicalKeyboardKey.escape when _selected != null => 0,
      _ => null,
    };
    if (step == null) return KeyEventResult.ignored;
    setState(() {
      _selected = step == 0 ? null : ((_selected ?? -1) + step).clamp(0, _results.length - 1);
    });
    if (_selected case final i?) {
      if (i >= _results.length - 3 && _more) _next();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final tile = _tileKeys[i]?.currentContext;
        if (tile != null && tile.mounted) {
          Scrollable.ensureVisible(tile, alignment: 0.5, duration: const Duration(milliseconds: 120));
        }
      });
    }
    return KeyEventResult.handled;
  }

  Future<void> _next() async {
    final search = _search;
    if (search == null || _loading) return;
    setState(() => _loading = true);
    try {
      final page = await search.nextPage();
      if (!mounted || search != _search) return;
      setState(() {
        _results = [..._results, ...page.results];
        _more = page.more;
      });
    } catch (e) {
      if (mounted && search == _search) setState(() => _error = e);
    } finally {
      if (mounted && search == _search) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      color: c.chatFill,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelHeader(title: context.l.search, icon: searchIcon, onClose: widget.onClose),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: TextField(
              enableIMEPersonalizedLearning: !incognitoKeyboard.value,
              controller: _field,
              focusNode: _focus,
              autofocus: widget.query.isEmpty,
              textInputAction: TextInputAction.search,
              onChanged: _changed,
              // On desktop the box keeps focus, for the arrow keys; on a
              // phone the keyboard goes, to show the results.
              onEditingComplete: touchPlatform(context) ? null : () {},
              onSubmitted: (_) {
                if (_selected case final i? when i < _results.length) {
                  widget.onOpen(_results[i]);
                } else {
                  _run();
                }
              },
              decoration: InputDecoration(
                isDense: true,
                hintText: context.l.searchMessages,
                prefixIcon: const Icon(searchIcon, size: 20),
                suffixIcon: _field.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: context.l.clear,
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _field.clear();
                          _changed('');
                          _focus.requestFocus();
                        },
                      ),
              ),
            ),
          ),
          if (widget.scopes.length > 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 6,
                children: [
                  for (final (i, scope) in widget.scopes.indexed)
                    ChoiceChip(
                      label: Text(scope.label, overflow: TextOverflow.ellipsis),
                      selected: i == _scope,
                      onSelected: (_) {
                        if (i == _scope) return;
                        setState(() => _scope = i);
                        _run();
                      },
                    ),
                ],
              ),
            ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(child: _body(c)),
                if (_focus.hasFocus && _suggestions().isNotEmpty)
                  Positioned(left: 12, right: 12, top: 4, child: _suggestionList(c)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// What to offer under the box: filters to start, or values for the one
  /// being typed. Each is a label, a detail, and the box's text once picked.
  List<({String label, String? detail, Member? member, String text})> _suggestions() {
    final text = _field.text;
    final typing = typingFilter(text);
    if (typing == null) {
      // Over the results they'd be in the way; an empty box has none.
      if (text.isNotEmpty) return const [];
      return [
        (label: 'from:', detail: 'someone', member: null, text: 'from:'),
        if (widget.channels.isNotEmpty) (label: 'in:', detail: 'a channel', member: null, text: 'in:'),
        (label: 'has:', detail: 'link, image, video, sound or file', member: null, text: 'has:'),
        (label: 'before:', detail: 'a day', member: null, text: 'before:'),
        (label: 'after:', detail: 'a day', member: null, text: 'after:'),
        (label: 'during:', detail: 'a day', member: null, text: 'during:'),
      ];
    }
    final typed = typing.value.toLowerCase();
    bool matches(String s) => s.toLowerCase().contains(typed);
    final now = clock();
    String pad(int n) => n.toString().padLeft(2, '0');
    final values = switch (typing.key) {
      'from' => [
        for (final m in widget.members)
          if (matches(m.name) || matches(m.userId)) (label: m.name, detail: m.userId, member: m, value: m.name),
      ],
      'in' => [
        for (final name in widget.channels.keys)
          if (matches(name)) (label: '#$name', detail: null, member: null, value: name),
      ],
      'has' => [
        for (final h in hasValues.keys)
          if (matches(h)) (label: h, detail: null, member: null, value: h),
      ],
      _ => [
        for (final day in ['today', 'yesterday', '${now.year}-${pad(now.month)}-${pad(now.day)}'])
          if (matches(day)) (label: day, detail: null, member: null, value: day),
      ],
    };
    return [
      for (final v in values.take(6))
        (label: v.label, detail: v.detail, member: v.member, text: completeFilter(text, typing.key, v.value)),
    ];
  }

  Widget _suggestionList(MiscordColors c) => Material(
    color: c.elevated,
    elevation: 6,
    shadowColor: Colors.black54,
    shape: context.shapes.control(),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final s in _suggestions())
            InkWell(
              onTap: () {
                _field.value = TextEditingValue(
                  text: s.text,
                  selection: TextSelection.collapsed(offset: s.text.length),
                );
                _changed(s.text);
                _focus.requestFocus();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    if (s.member case final m?) ...[
                      Avatar(userId: m.userId, name: m.name, mxc: m.avatarUrl, size: 20),
                      const SizedBox(width: 8),
                    ],
                    Text(
                      s.label,
                      style: TextStyle(color: c.text, fontWeight: FontWeight.w600),
                    ),
                    if (s.detail case final detail?) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: c.textFaint, fontSize: 13),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );

  Widget _body(MiscordColors c) {
    Widget note(IconData icon, String title, String text) => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: c.textFaint),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontSize: 16),
            ),
            const SizedBox(height: 4),
            Text(
              text,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.textMuted),
            ),
          ],
        ),
      ),
    );

    if (_problem case final problem?) {
      return note(Icons.filter_alt_off_rounded, 'Can\'t search that', problem);
    }
    if (_searched.isEmpty) {
      return note(
        searchIcon,
        'Search messages',
        'Narrow it down with from:, in:, has:, before:, after: or during:. '
            'Encrypted channels are searched on this device, as far back as it has loaded.',
      );
    }
    if (_error != null && _results.isEmpty) {
      return note(Icons.error_outline_rounded, 'Search didn\'t work', '$_error');
    }
    if (_results.isEmpty && _loading) return const Center(child: CircularProgressIndicator());
    if (_results.isEmpty) {
      return note(searchIcon, 'Nothing found', 'Try other words, or a wider search.');
    }
    final terms = _terms(parseQuery(_searched).text);
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (_more && !_loading && n.metrics.extentAfter < 400) _next();
        return false;
      },
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _results.length + 1,
        itemBuilder: (context, i) {
          if (i == _results.length) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: _more || _loading
                    ? SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: c.textFaint),
                      )
                    : Text(
                        '${_results.length} ${_results.length == 1 ? 'result' : 'results'}',
                        style: TextStyle(color: c.textFaint, fontSize: 12),
                      ),
              ),
            );
          }
          final m = _results[i];
          final place = widget.placeOf(m);
          final newPlace = i == 0 || _results[i - 1].roomId != m.roomId;
          return KeyedSubtree(
            key: _tileKeys.putIfAbsent(i, GlobalKey.new),
            child: _ResultTile(
              key: ValueKey(m.eventId),
              message: m,
              place: newPlace ? place : null,
              terms: terms,
              selected: i == _selected,
              onTap: () => widget.onOpen(m),
            ),
          );
        },
      ),
    );
  }
}

/// The words of a query, to light up in results.
List<String> _terms(String query) => [
  for (final t in query.toLowerCase().split(RegExp(r'[^\p{L}\p{N}_\x27]+', unicode: true)))
    if (t.isNotEmpty) t,
];

/// [text] with each of [terms] lit up wherever it starts a word.
TextSpan highlightTerms(String text, List<String> terms, TextStyle style, TextStyle hit) {
  if (terms.isEmpty) return TextSpan(text: text, style: style);
  final pattern = RegExp(
    '(?<![\\p{L}\\p{N}_])(${terms.map(RegExp.escape).join('|')})',
    caseSensitive: false,
    unicode: true,
  );
  final spans = <TextSpan>[];
  var at = 0;
  for (final m in pattern.allMatches(text)) {
    if (m.start > at) spans.add(TextSpan(text: text.substring(at, m.start)));
    spans.add(TextSpan(text: m.group(0), style: hit));
    at = m.end;
  }
  if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
  return TextSpan(style: style, children: spans);
}

class _ResultTile extends StatelessWidget {
  const _ResultTile({
    super.key,
    required this.message,
    required this.terms,
    required this.onTap,
    this.place,
    this.selected = false,
  });

  /// Picked with the arrow keys.
  final bool selected;

  final MessageNotification message;
  final List<String> terms;
  final VoidCallback onTap;

  /// Where it is, shown above the first result from each place.
  final String? place;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final m = message;
    final place = this.place;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (place != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
              child: Text(
                place,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: c.textMuted, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Material(
              color: selected ? c.hover : c.panel,
              shape: context.shapes.control().copyWith(side: selected ? BorderSide(color: c.accent) : BorderSide.none),
              child: InkWell(
                onTap: onTap,
                customBorder: context.shapes.control(),
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Avatar(userId: m.senderId, name: m.senderName, mxc: m.senderAvatar, size: 32),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  m.senderName,
                                  style: TextStyle(
                                    color: userColor(m.senderId),
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  formatStamp(context, m.timestamp),
                                  style: TextStyle(color: c.textFaint, fontSize: 11),
                                ),
                                if (m.threadRoot != null)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(threadIcon, size: 12, color: c.textFaint),
                                      const SizedBox(width: 3),
                                      Text(context.l.inAThread, style: TextStyle(color: c.textFaint, fontSize: 11)),
                                    ],
                                  ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text.rich(
                              highlightTerms(
                                m.body,
                                terms,
                                TextStyle(color: c.text, fontSize: 14),
                                TextStyle(
                                  color: c.text,
                                  fontWeight: FontWeight.w700,
                                  backgroundColor: c.warning.withValues(alpha: 0.25),
                                ),
                              ),
                              maxLines: 6,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
