/// Choosing files on a Sailfish phone, where file_selector's GTK dialog
/// isn't there: Miscord's own picker, of the phone's pictures and videos
/// newest first, and its folders to go through.
library;

import 'dart:async';
import 'dart:io';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mime/mime.dart';

import 'l10n.dart';
import 'theme.dart';

/// file_selector on Sailfish. Opening shows [SailfishFilePicker] on
/// [navigator]; saving goes to Downloads, as a phone's browser does.
class SailfishFiles extends FileSelectorPlatform {
  SailfishFiles({required this.navigator, String? home}) : home = home ?? Platform.environment['HOME'] ?? '/';

  final NavigatorState? Function() navigator;
  final String home;

  Future<List<String>> _pick({List<XTypeGroup>? groups, required PickFor what}) async {
    final nav = navigator();
    if (nav == null) return const [];
    final picked = await nav.push<List<String>>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => SailfishFilePicker(home: home, accepts: Accepts(groups), what: what),
      ),
    );
    return picked ?? const [];
  }

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async {
    final picked = await _pick(groups: acceptedTypeGroups, what: PickFor.one);
    return picked.isEmpty ? null : XFile(picked.first);
  }

  @override
  Future<List<XFile>> openFiles({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async => [for (final path in await _pick(groups: acceptedTypeGroups, what: PickFor.many)) XFile(path)];

  @override
  Future<String?> getSavePath({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? suggestedName,
    String? confirmButtonText,
  }) async => freePath(Directory('$home/Downloads'), suggestedName ?? 'file');

  @override
  Future<FileSaveLocation?> getSaveLocation({
    List<XTypeGroup>? acceptedTypeGroups,
    SaveDialogOptions options = const SaveDialogOptions(),
  }) async => FileSaveLocation(await freePath(Directory('$home/Downloads'), options.suggestedName ?? 'file'));

  @override
  Future<String?> getDirectoryPath({String? initialDirectory, String? confirmButtonText}) async =>
      (await _pick(what: PickFor.folder)).firstOrNull;

  @override
  Future<String?> getDirectoryPathWithOptions(FileDialogOptions options) => getDirectoryPath();

  @override
  Future<List<String>> getDirectoryPaths({String? initialDirectory, String? confirmButtonText}) =>
      _pick(what: PickFor.folder);

  @override
  Future<List<String>> getDirectoryPathsWithOptions(FileDialogOptions options) => getDirectoryPaths();
}

/// A path in [folder] for [name] that nothing's at yet: "name (2).ext" and
/// on if it's taken.
Future<String> freePath(Directory folder, String name) async {
  await folder.create(recursive: true);
  final dot = name.lastIndexOf('.');
  final (stem, ext) = dot > 0 ? (name.substring(0, dot), name.substring(dot)) : (name, '');
  var path = '${folder.path}/$name';
  for (var n = 2; await FileSystemEntity.type(path) != FileSystemEntityType.notFound; n++) {
    path = '${folder.path}/$stem ($n)$ext';
  }
  return path;
}

enum PickFor { one, many, folder }

/// Which files a picker offers, from file_selector's type groups: any of
/// their extensions or MIME types (`image/*` too), or everything when a
/// group allows all.
class Accepts {
  Accepts(List<XTypeGroup>? groups)
    : _all = groups == null || groups.isEmpty || groups.any((g) => g.allowsAny),
      _extensions = {
        for (final g in groups ?? const <XTypeGroup>[])
          for (final e in g.extensions ?? const <String>[]) e.toLowerCase().replaceFirst('.', ''),
      },
      _mimes = {
        for (final g in groups ?? const <XTypeGroup>[])
          for (final m in g.mimeTypes ?? const <String>[]) m.toLowerCase(),
      };

  final bool _all;
  final Set<String> _extensions;
  final Set<String> _mimes;

  bool call(String path) {
    if (_all) return true;
    final dot = path.lastIndexOf('.');
    if (dot >= 0 && _extensions.contains(path.substring(dot + 1).toLowerCase())) return true;
    final mime = lookupMimeType(path);
    if (mime == null) return false;
    return _mimes.contains(mime) || _mimes.contains('${mime.split('/').first}/*');
  }
}

bool _isPicture(String path) => lookupMimeType(path)?.startsWith('image/') ?? false;
bool _isVideo(String path) => lookupMimeType(path)?.startsWith('video/') ?? false;

/// The phone's pictures and videos under [roots], newest first, at most
/// [most]: what's most often sent.
Future<List<File>> recentMedia(List<Directory> roots, Accepts accepts, {int most = 300}) async {
  final found = <(DateTime, File)>[];
  for (final root in roots) {
    if (!await root.exists()) continue;
    try {
      await for (final entity in root.list(recursive: true, followLinks: false)) {
        if (entity is! File) continue;
        final path = entity.path;
        // Hidden folders: thumbnails and the like.
        if (path.contains('/.')) continue;
        if (!(_isPicture(path) || _isVideo(path)) || !accepts(path)) continue;
        try {
          found.add((await entity.lastModified(), entity));
        } on FileSystemException {
          continue;
        }
      }
    } on FileSystemException {
      continue;
    }
  }
  found.sort((a, b) => b.$1.compareTo(a.$1));
  return [for (final (_, file) in found.take(most)) file];
}

/// A place to start from: the phone's own folders, and a memory card's.
typedef Place = ({String name, IconData icon, String path});

List<Place> placesIn(BuildContext context, String home, {List<String> cards = const []}) => [
  (name: context.l.pictures, icon: Icons.photo_library_outlined, path: '$home/Pictures'),
  (name: context.l.videos, icon: Icons.video_library_outlined, path: '$home/Videos'),
  (name: context.l.documents, icon: Icons.description_outlined, path: '$home/Documents'),
  (name: context.l.downloads, icon: Icons.download_outlined, path: '$home/Downloads'),
  (name: context.l.music, icon: Icons.library_music_outlined, path: '$home/Music'),
  for (final card in cards) (name: context.l.memoryCard, icon: Icons.sd_card_outlined, path: card),
  (name: context.l.homeFolder, icon: Icons.home_outlined, path: home),
];

/// Memory cards, where Sailfish mounts them.
List<String> memoryCards() {
  final user = Platform.environment['USER'] ?? 'defaultuser';
  for (final base in ['/run/media/$user', '/media/sdcard']) {
    final dir = Directory(base);
    try {
      if (!dir.existsSync()) continue;
      final cards = [
        for (final e in dir.listSync())
          if (e is Directory) e.path,
      ];
      if (cards.isNotEmpty) return cards;
    } on FileSystemException {
      continue;
    }
  }
  return const [];
}

/// Miscord's picker: Recent (pictures and videos, newest first) or a folder,
/// one file, several, or a folder itself. Pops the paths chosen.
class SailfishFilePicker extends StatefulWidget {
  const SailfishFilePicker({super.key, required this.home, required this.accepts, required this.what, this.cards});

  final String home;
  final Accepts accepts;
  final PickFor what;

  /// Memory cards; looked for when not given.
  final List<String>? cards;

  @override
  State<SailfishFilePicker> createState() => _SailfishFilePickerState();
}

class _SailfishFilePickerState extends State<SailfishFilePicker> {
  /// The folder shown; null for Recent.
  String? _folder;
  final _chosen = <String>[];
  late final Future<List<File>> _recent = recentMedia([
    Directory('${widget.home}/Pictures'),
    Directory('${widget.home}/Videos'),
    for (final card in _cards) Directory(card),
  ], widget.accepts);
  late final List<String> _cards = widget.cards ?? memoryCards();

  bool get _folders => widget.what == PickFor.folder;

  @override
  void initState() {
    super.initState();
    if (_folders) _folder = widget.home;
  }

  void _tap(String path) {
    if (widget.what == PickFor.one) {
      Navigator.pop(context, [path]);
      return;
    }
    setState(() => _chosen.contains(path) ? _chosen.remove(path) : _chosen.add(path));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final title = switch (widget.what) {
      PickFor.one => context.l.chooseAFile.replaceAll('…', ''),
      PickFor.many => context.l.chooseFiles,
      PickFor.folder => context.l.chooseAFolder,
    };
    final places = placesIn(context, widget.home, cards: _cards);
    // Back goes up a folder, until one of the places; then it closes.
    final top = _folder == null || places.any((p) => p.path == _folder) || _folder == '/';
    return PopScope(
      canPop: top,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(() => _folder = Directory(_folder!).parent.path);
      },
      child: Scaffold(
        backgroundColor: c.chat,
        appBar: AppBar(
          backgroundColor: c.chat,
          title: Text(title),
          actions: [
            if (widget.what == PickFor.many && _chosen.isNotEmpty)
              TextButton(
                onPressed: () => Navigator.pop(context, List.of(_chosen)),
                child: Text(context.l.chooseCount(_chosen.length)),
              ),
            if (_folders && _folder != null)
              TextButton(onPressed: () => Navigator.pop(context, [_folder!]), child: Text(context.l.chooseThisFolder)),
          ],
        ),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                children: [
                  if (!_folders)
                    _place(
                      context,
                      icon: Icons.schedule_rounded,
                      name: context.l.recent,
                      selected: _folder == null,
                      onTap: () => setState(() => _folder = null),
                    ),
                  for (final place in places)
                    _place(
                      context,
                      icon: place.icon,
                      name: place.name,
                      selected: _folder == place.path,
                      onTap: () => setState(() => _folder = place.path),
                    ),
                ],
              ),
            ),
            Expanded(
              child: switch (_folder) {
                null => _recentGrid(context),
                final folder => _folderList(context, folder),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _place(
    BuildContext context, {
    required IconData icon,
    required String name,
    required bool selected,
    required VoidCallback onTap,
  }) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4),
    child: ChoiceChip(
      avatar: Icon(icon, size: 18),
      label: Text(name),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onTap(),
    ),
  );

  Widget _empty(BuildContext context) => Center(
    child: Text(context.l.nothingHere, style: TextStyle(color: context.colors.textMuted)),
  );

  Widget _recentGrid(BuildContext context) => FutureBuilder(
    future: _recent,
    builder: (context, snapshot) {
      final files = snapshot.data;
      if (files == null) return const Center(child: CircularProgressIndicator());
      if (files.isEmpty) return _empty(context);
      return GridView.builder(
        padding: const EdgeInsets.all(4),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 130,
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
        ),
        itemCount: files.length,
        itemBuilder: (context, i) => _mediaTile(context, files[i].path),
      );
    },
  );

  Widget _mediaTile(BuildContext context, String path) {
    final c = context.colors;
    final chosen = _chosen.indexOf(path);
    final name = path.split('/').last;
    return Semantics(
      button: true,
      selected: chosen >= 0,
      label: name,
      child: InkWell(
        onTap: () => _tap(path),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: c.panel,
              child: _isPicture(path)
                  ? Image.file(
                      File(path),
                      fit: BoxFit.cover,
                      cacheWidth: 260,
                      errorBuilder: (_, _, _) => Icon(Icons.broken_image_outlined, color: c.textMuted),
                    )
                  : Icon(Icons.movie_outlined, size: 40, color: c.textMuted),
            ),
            if (chosen >= 0)
              Positioned(
                top: 6,
                right: 6,
                child: CircleAvatar(
                  radius: 12,
                  backgroundColor: c.accent,
                  child: Text('${chosen + 1}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _folderList(BuildContext context, String folder) => FutureBuilder(
    key: ValueKey(folder),
    future: _listing(folder),
    builder: (context, snapshot) {
      final entries = snapshot.data;
      if (entries == null) return const Center(child: CircularProgressIndicator());
      final up = folder != widget.home && folder != '/';
      if (entries.isEmpty && !up) return _empty(context);
      final c = context.colors;
      return ListView(
        children: [
          if (up)
            ListTile(
              leading: const Icon(Icons.arrow_upward_rounded),
              title: const Text('..'),
              subtitle: Text(folder, maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () => setState(() => _folder = Directory(folder).parent.path),
            ),
          for (final entry in entries)
            if (entry is Directory)
              ListTile(
                leading: Icon(Icons.folder_outlined, color: c.accent),
                title: Text(entry.path.split('/').last),
                onTap: () => setState(() => _folder = entry.path),
              )
            else
              _fileTile(context, entry.path),
        ],
      );
    },
  );

  Widget _fileTile(BuildContext context, String path) {
    final c = context.colors;
    final chosen = _chosen.contains(path);
    final stat = File(path).statSync();
    return ListTile(
      leading: SizedBox(
        width: 40,
        height: 40,
        child: _isPicture(path)
            ? ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Image.file(
                  File(path),
                  fit: BoxFit.cover,
                  cacheWidth: 80,
                  errorBuilder: (_, _, _) => const Icon(Icons.image_outlined),
                ),
              )
            : Icon(_isVideo(path) ? Icons.movie_outlined : Icons.insert_drive_file_outlined, color: c.textMuted),
      ),
      title: Text(path.split('/').last, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(_size(stat.size), style: TextStyle(color: c.textMuted)),
      trailing: widget.what == PickFor.many ? Checkbox(value: chosen, onChanged: (_) => _tap(path)) : null,
      selected: chosen,
      onTap: () => _tap(path),
    );
  }

  /// The folder shown's listing, read once for it, not on every rebuild.
  (String, Future<List<FileSystemEntity>>)? _listed;

  Future<List<FileSystemEntity>> _listing(String folder) {
    if (_listed case (final at, final listing) when at == folder) return listing;
    final listing = _list(folder);
    _listed = (folder, listing);
    return listing;
  }

  /// A folder's folders, then its files the picker offers, by name; no
  /// hidden ones.
  Future<List<FileSystemEntity>> _list(String folder) async {
    final folders = <Directory>[];
    final files = <File>[];
    try {
      await for (final entity in Directory(folder).list(followLinks: true)) {
        if (entity.path.split('/').last.startsWith('.')) continue;
        if (entity is Directory) {
          folders.add(entity);
        } else if (entity is File && !_folders && widget.accepts(entity.path)) {
          files.add(entity);
        }
      }
    } on FileSystemException {
      return const [];
    }
    int byName(FileSystemEntity a, FileSystemEntity b) => a.path.toLowerCase().compareTo(b.path.toLowerCase());
    return [...folders..sort(byName), ...files..sort(byName)];
  }
}

String _size(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB'];
  var size = bytes / 1024;
  var unit = 0;
  while (size >= 1024 && unit < units.length - 1) {
    size /= 1024;
    unit++;
  }
  return '${size.toStringAsFixed(size < 10 ? 1 : 0)} ${units[unit]}';
}
