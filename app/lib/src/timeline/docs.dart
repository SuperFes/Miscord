import 'dart:async';

import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../errors.dart';
import '../l10n.dart';
import '../rust/api/client.dart';
import '../rust/api/docs.dart';
import '../theme.dart';
import '../widgets/server_setup.dart' show confirmDanger;
import 'threads.dart' show ago;

/// What a docs channel's view asks of the room.
abstract class DocsBackend {
  Future<List<DocPage>> pages(String roomId);
  Future<bool> mayEdit(String roomId);
  Future<String> save(String roomId, String? id, String title, String body);
  Future<void> delete(String roomId, String id);
  Future<void> reorder(String roomId, List<String> ids);

  /// Docs channels whose pages changed, by room ID.
  Stream<String> changes();
}

/// One stream of changes per client, shared by every view.
final _changes = Expando<Stream<String>>();

class RustDocsBackend implements DocsBackend {
  RustDocsBackend(this.client);

  final MiscordClient client;

  @override
  Future<List<DocPage>> pages(String roomId) => client.docPages(roomId: roomId);

  @override
  Future<bool> mayEdit(String roomId) => client.mayEditDocs(roomId: roomId);

  @override
  Future<String> save(String roomId, String? id, String title, String body) =>
      client.saveDocPage(roomId: roomId, id: id, title: title, body: body);

  @override
  Future<void> delete(String roomId, String id) => client.deleteDocPage(roomId: roomId, id: id);

  @override
  Future<void> reorder(String roomId, List<String> ids) => client.reorderDocPages(roomId: roomId, ids: ids);

  @override
  Stream<String> changes() => _changes[client] ??= client.watchDocsChanged().asBroadcastStream();
}

/// A docs channel: its pages listed beside the one open (one at a time on
/// a narrow screen), in Markdown, written by whoever may.
class DocsView extends StatefulWidget {
  const DocsView({super.key, required this.backend, required this.roomId, this.nameOf, this.onError});

  final DocsBackend backend;
  final String roomId;

  /// Someone's name, by user ID.
  final String Function(String userId)? nameOf;
  final ValueChanged<String>? onError;

  /// Wider than this, the list and the page sit side by side.
  static const sideBySide = 640.0;

  @override
  State<DocsView> createState() => _DocsViewState();
}

/// Writing a page: a new one (no [id]) or one there.
class _Draft {
  _Draft({this.id, String title = '', String body = ''})
    : title = TextEditingController(text: title),
      body = TextEditingController(text: body);

  final String? id;
  final TextEditingController title;
  final TextEditingController body;
  bool preview = false;
  bool saving = false;

  void dispose() {
    title.dispose();
    body.dispose();
  }
}

class _DocsViewState extends State<DocsView> {
  List<DocPage>? _pages;
  bool _canEdit = false;
  String? _openId;
  _Draft? _draft;
  bool _failed = false;
  StreamSubscription<String>? _sub;

  /// On a narrow screen, whether the page (not the list) is shown.
  bool _showingPage = false;

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(DocsView old) {
    super.didUpdateWidget(old);
    if (old.roomId != widget.roomId) {
      _sub?.cancel();
      _draft?.dispose();
      setState(() {
        _pages = null;
        _openId = null;
        _draft = null;
        _showingPage = false;
      });
      _follow();
    }
  }

  void _follow() {
    _load();
    widget.backend.mayEdit(widget.roomId).then((can) {
      if (mounted) setState(() => _canEdit = can);
    }, onError: (_) {});
    _sub = widget.backend.changes().where((id) => id == widget.roomId).listen((_) => _load());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _draft?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final roomId = widget.roomId;
    try {
      final pages = await widget.backend.pages(roomId);
      if (!mounted || roomId != widget.roomId) return;
      setState(() {
        _pages = pages;
        _failed = false;
        if (!pages.any((p) => p.id == _openId)) _openId = pages.firstOrNull?.id;
      });
    } catch (_) {
      if (mounted && _pages == null) setState(() => _failed = true);
    }
  }

  DocPage? get _open => _pages?.where((p) => p.id == _openId).firstOrNull;

  void _write(DocPage? page) {
    _draft?.dispose();
    setState(() {
      _draft = _Draft(id: page?.id, title: page?.title ?? '', body: page?.body ?? '');
      _showingPage = true;
    });
  }

  void _stopWriting() {
    _draft?.dispose();
    setState(() => _draft = null);
  }

  Future<void> _save() async {
    final draft = _draft!;
    setState(() => draft.saving = true);
    try {
      final id = await widget.backend.save(widget.roomId, draft.id, draft.title.text.trim(), draft.body.text);
      if (!mounted) return;
      _openId = id;
      _stopWriting();
      await _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => draft.saving = false);
      widget.onError?.call(context.l.couldntSaveThePage(errorText(e)));
    }
  }

  Future<void> _delete(DocPage page) async {
    final sure = await confirmDanger(
      context,
      title: context.l.deletePage(page.title),
      body: context.l.everyoneHereLosesThisPage,
      action: context.l.deletePageAction,
    );
    if (!sure) return;
    try {
      await widget.backend.delete(widget.roomId, page.id);
      await _load();
    } catch (e) {
      widget.onError?.call(errorText(e));
    }
  }

  Future<void> _move(DocPage page, int by) async {
    final ids = [for (final p in _pages!) p.id];
    final from = ids.indexOf(page.id);
    final to = (from + by).clamp(0, ids.length - 1);
    if (from == to) return;
    ids
      ..removeAt(from)
      ..insert(to, page.id);
    try {
      await widget.backend.reorder(widget.roomId, ids);
      await _load();
    } catch (e) {
      widget.onError?.call(errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pages = _pages;
    if (pages == null) {
      return _failed
          ? Center(
              child: Text(context.l.couldntLoadThePages, style: TextStyle(color: c.textMuted)),
            )
          : const Center(child: CircularProgressIndicator());
    }
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= DocsView.sideBySide;
        final page = _draft != null ? _editor(_draft!) : _pageView(_open);
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: 220, child: _list(pages)),
              VerticalDivider(width: 1, color: c.border),
              Expanded(child: page),
            ],
          );
        }
        return _showingPage || _draft != null ? page : _list(pages);
      },
    );
  }

  Widget _list(List<DocPage> pages) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  context.l.pages.toUpperCase(),
                  style: TextStyle(color: c.textMuted, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.4),
                ),
              ),
              if (_canEdit)
                IconButton(
                  key: const ValueKey('docs-new-page'),
                  tooltip: context.l.newPage,
                  onPressed: () => _write(null),
                  icon: Icon(Icons.add_rounded, size: 20, color: c.textMuted),
                ),
            ],
          ),
        ),
        if (pages.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              _canEdit ? context.l.noPagesYetWriteTheFirst : context.l.noPagesYet,
              style: TextStyle(color: c.textMuted),
            ),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: [
              for (final p in pages)
                ListTile(
                  key: ValueKey('docs-page-${p.id}'),
                  dense: true,
                  selected: p.id == _openId && _draft == null,
                  selectedTileColor: c.selected,
                  shape: context.shapes.control(),
                  leading: Icon(Icons.description_outlined, size: 18, color: c.textMuted),
                  title: Text(
                    p.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: c.text),
                  ),
                  onTap: () {
                    if (_draft != null) _stopWriting();
                    setState(() {
                      _openId = p.id;
                      _showingPage = true;
                    });
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget? _back() => MediaQuery.sizeOf(context).width < DocsView.sideBySide
      ? IconButton(
          tooltip: context.l.pages,
          onPressed: () {
            if (_draft != null) _stopWriting();
            setState(() => _showingPage = false);
          },
          icon: const Icon(Icons.arrow_back_rounded),
        )
      : null;

  Widget _pageView(DocPage? page) {
    final c = context.colors;
    if (page == null) {
      return Center(
        child: Text(context.l.noPagesYet, style: TextStyle(color: c.textMuted)),
      );
    }
    final index = _pages!.indexOf(page);
    final base = Theme.of(context).textTheme.bodyMedium!.copyWith(color: c.text, fontSize: 15, height: 1.5);
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ?_back(),
            Expanded(
              child: Text(
                page.title,
                style: TextStyle(color: c.text, fontSize: 24, fontWeight: FontWeight.w800),
              ),
            ),
            if (_canEdit) ...[
              IconButton(
                key: const ValueKey('docs-edit'),
                tooltip: context.l.edit,
                onPressed: () => _write(page),
                icon: Icon(Icons.edit_outlined, color: c.textMuted),
              ),
              PopupMenuButton<String>(
                key: const ValueKey('docs-page-menu'),
                icon: Icon(Icons.more_vert_rounded, color: c.textMuted),
                onSelected: (what) => switch (what) {
                  'up' => _move(page, -1),
                  'down' => _move(page, 1),
                  _ => _delete(page),
                },
                itemBuilder: (_) => [
                  if (index > 0) PopupMenuItem(value: 'up', child: Text(context.l.moveUp)),
                  if (index < _pages!.length - 1) PopupMenuItem(value: 'down', child: Text(context.l.moveDown)),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(context.l.deletePage2, style: TextStyle(color: c.mention)),
                  ),
                ],
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Text(
          context.l.editedByXAgo(widget.nameOf?.call(page.editedBy) ?? page.editedBy, ago(context, page.editedAtMs)),
          style: TextStyle(color: c.textFaint, fontSize: 12.5),
        ),
        const SizedBox(height: 16),
        _markdown(page.body, base),
      ],
    );
  }

  Widget _markdown(String body, TextStyle base) {
    final c = context.colors;
    return MarkdownBody(
      data: body,
      selectable: true,
      onTapLink: (_, href, _) {
        final uri = href == null ? null : Uri.tryParse(href);
        if (uri != null && (uri.scheme == 'https' || uri.scheme == 'http')) {
          launchUrl(uri, mode: LaunchMode.externalApplication);
        }
      },
      styleSheet: MarkdownStyleSheet(
        p: base,
        listBullet: base,
        strong: base.copyWith(fontWeight: FontWeight.w700),
        a: base.copyWith(color: c.link),
        code: base.copyWith(fontFamily: 'monospace', fontSize: 13.5, backgroundColor: c.sidebar),
        h1: base.copyWith(fontSize: 22, fontWeight: FontWeight.w800, height: 1.8),
        h2: base.copyWith(fontSize: 19, fontWeight: FontWeight.w700, height: 1.8),
        h3: base.copyWith(fontSize: 16.5, fontWeight: FontWeight.w700, height: 1.8),
        blockquoteDecoration: BoxDecoration(
          border: Border(left: BorderSide(color: c.border, width: 4)),
        ),
        blockSpacing: 10,
      ),
    );
  }

  Widget _editor(_Draft draft) {
    final c = context.colors;
    final ready = draft.title.text.trim().isNotEmpty && !draft.saving;
    final base = Theme.of(context).textTheme.bodyMedium!.copyWith(color: c.text, fontSize: 15, height: 1.5);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ?_back(),
              Expanded(
                child: TextField(
                  key: const ValueKey('docs-title'),
                  controller: draft.title,
                  autofocus: draft.id == null,
                  maxLength: 100,
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(color: c.text, fontSize: 20, fontWeight: FontWeight.w700),
                  decoration: InputDecoration(hintText: context.l.pageTitle, counterText: '', border: InputBorder.none),
                ),
              ),
              SegmentedButton<bool>(
                key: const ValueKey('docs-preview'),
                segments: [
                  ButtonSegment(value: false, label: Text(context.l.write)),
                  ButtonSegment(value: true, label: Text(context.l.previewTab)),
                ],
                selected: {draft.preview},
                showSelectedIcon: false,
                onSelectionChanged: (v) => setState(() => draft.preview = v.first),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: draft.preview
                ? SingleChildScrollView(child: _markdown(draft.body.text, base))
                : TextField(
                    key: const ValueKey('docs-body'),
                    controller: draft.body,
                    maxLines: null,
                    expands: true,
                    textAlignVertical: TextAlignVertical.top,
                    style: base.copyWith(fontFamily: 'monospace', fontSize: 14),
                    decoration: InputDecoration(
                      hintText: context.l.writeInMarkdown,
                      filled: true,
                      fillColor: c.panel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(context.l.pagesArentEndToEndEncrypted, style: TextStyle(color: c.textFaint, fontSize: 12)),
              ),
              TextButton(onPressed: _stopWriting, child: Text(context.l.cancel)),
              const SizedBox(width: 8),
              FilledButton(
                key: const ValueKey('docs-save'),
                style: FilledButton.styleFrom(minimumSize: const Size(96, 40)),
                onPressed: ready ? _save : null,
                child: Text(context.l.save),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
