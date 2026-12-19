import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../errors.dart';
import '../l10n.dart';
import '../theme.dart';
import 'uploads.dart';

/// How much of the phone's photos Miscord may see.
enum PhotoAccess {
  all,

  /// Android 14's: only the photos the person picked.
  some,
  none,
}

/// One photo or video in the phone's library.
class LibraryItem {
  const LibraryItem({required this.uri, required this.name, this.video = false, this.duration});

  final String uri;
  final String name;
  final bool video;
  final Duration? duration;
}

/// The phone's photos and its camera: Android's, through Photos.kt.
abstract class PhotoLibrary {
  /// Android has one; elsewhere the "+" opens the file picker as before.
  static PhotoLibrary? get here => !kIsWeb && Platform.isAndroid ? const _AndroidPhotos() : null;

  Future<PhotoAccess> access();
  Future<PhotoAccess> ask();
  Future<List<LibraryItem>> recent({int limit = 60});
  Future<Uint8List?> thumbnail(String uri, {int size = 256});

  /// [uri] copied where it can be sent from: its path.
  Future<String> copy(String uri);

  /// A photo taken with the camera app: its path, or null if none was.
  Future<String?> camera();
}

class _AndroidPhotos implements PhotoLibrary {
  const _AndroidPhotos();

  static const _channel = MethodChannel('miscord/photos');

  static PhotoAccess _access(String? name) =>
      PhotoAccess.values.firstWhere((a) => a.name == name, orElse: () => PhotoAccess.none);

  @override
  Future<PhotoAccess> access() async => _access(await _channel.invokeMethod<String>('access'));

  @override
  Future<PhotoAccess> ask() async => _access(await _channel.invokeMethod<String>('ask'));

  @override
  Future<List<LibraryItem>> recent({int limit = 60}) async {
    final found = await _channel.invokeListMethod<Map<Object?, Object?>>('recent', {'limit': limit}) ?? const [];
    return [
      for (final m in found)
        LibraryItem(
          uri: m['uri'] as String,
          name: m['name'] as String? ?? 'photo',
          video: m['video'] == true,
          duration: switch (m['duration']) {
            final int ms => Duration(milliseconds: ms),
            _ => null,
          },
        ),
    ];
  }

  @override
  Future<Uint8List?> thumbnail(String uri, {int size = 256}) =>
      _channel.invokeMethod<Uint8List>('thumbnail', {'uri': uri, 'size': size});

  @override
  Future<String> copy(String uri) async => (await _channel.invokeMethod<String>('copy', {'uri': uri}))!;

  @override
  Future<String?> camera() => _channel.invokeMethod<String>('camera');
}

/// The "+" panel on a phone, where the keyboard goes: the camera, the
/// newest photos and videos to tap and attach, and the other things "+"
/// does ([actions]: a file, a poll...).
class RecentPhotos extends StatefulWidget {
  const RecentPhotos({
    super.key,
    required this.library,
    required this.onAttach,
    required this.onError,
    this.actions = const [],
  });

  final PhotoLibrary library;
  final ValueChanged<PendingUpload> onAttach;
  final ValueChanged<String> onError;

  /// Buttons above the photos.
  final List<Widget> actions;

  @override
  State<RecentPhotos> createState() => _RecentPhotosState();
}

class _RecentPhotosState extends State<RecentPhotos> with WidgetsBindingObserver {
  PhotoAccess? _access;
  List<LibraryItem> _items = const [];
  final _thumbs = <String, Future<Uint8List?>>{};
  final _attached = <String>{};
  final _copying = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from Android's settings, or a photo taken: look again.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load({bool ask = false}) async {
    try {
      final access = ask ? await widget.library.ask() : await widget.library.access();
      final items = access == PhotoAccess.none ? const <LibraryItem>[] : await widget.library.recent();
      if (!mounted) return;
      setState(() {
        _access = access;
        _items = items;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _access = PhotoAccess.none);
      debugPrint('recent photos: $e');
    }
  }

  Future<void> _attach(LibraryItem item) async {
    if (_attached.contains(item.uri) || !_copying.add(item.uri)) return;
    setState(() {});
    try {
      final path = await widget.library.copy(item.uri);
      widget.onAttach(PendingUpload.file(path, name: item.name));
      _attached.add(item.uri);
    } catch (e) {
      widget.onError(words.couldntAttachThatPhoto(errorText(e)));
    } finally {
      _copying.remove(item.uri);
      if (mounted) setState(() {});
    }
  }

  Future<void> _camera() async {
    try {
      final path = await widget.library.camera();
      if (path != null) widget.onAttach(PendingUpload.file(path));
    } catch (e) {
      widget.onError(errorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final access = _access;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            children: [
              PanelAction(icon: Icons.photo_camera_rounded, label: context.l.camera, onPressed: _camera),
              ...widget.actions,
            ],
          ),
        ),
        Expanded(
          child: switch (access) {
            null => const Center(child: CircularProgressIndicator()),
            PhotoAccess.none => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.photo_library_outlined, size: 40, color: c.textMuted),
                    const SizedBox(height: 12),
                    Text(
                      context.l.recentPhotosNeedAccess,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.textMuted, height: 1.4),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: () => _load(ask: true), child: Text(context.l.allowPhotos)),
                  ],
                ),
              ),
            ),
            _ => CustomScrollView(
              slivers: [
                if (access == PhotoAccess.some)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              context.l.onlyPhotosYouPicked,
                              style: TextStyle(color: c.textMuted, fontSize: 13),
                            ),
                          ),
                          TextButton(onPressed: () => _load(ask: true), child: Text(context.l.pickMore)),
                        ],
                      ),
                    ),
                  ),
                if (_items.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Text(context.l.noPhotosYet, style: TextStyle(color: c.textMuted)),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(2, 0, 2, 2),
                    sliver: SliverGrid.builder(
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 130,
                        mainAxisSpacing: 2,
                        crossAxisSpacing: 2,
                      ),
                      itemCount: _items.length,
                      itemBuilder: (context, i) => _tile(c, _items[i]),
                    ),
                  ),
              ],
            ),
          },
        ),
      ],
    );
  }

  Widget _tile(MiscordColors c, LibraryItem item) {
    final thumb = _thumbs.putIfAbsent(item.uri, () => widget.library.thumbnail(item.uri).catchError((_) => null));
    final attached = _attached.contains(item.uri);
    final duration = item.duration;
    return Semantics(
      button: true,
      selected: attached,
      label: item.name,
      child: GestureDetector(
        onTap: () => _attach(item),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: c.chat),
            FutureBuilder(
              future: thumb,
              builder: (context, snap) => switch (snap.data) {
                final bytes? => Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true),
                null => const SizedBox.shrink(),
              },
            ),
            if (item.video)
              Positioned(
                left: 6,
                bottom: 4,
                child: Row(
                  children: [
                    const Icon(Icons.videocam_rounded, size: 16, color: Colors.white),
                    if (duration != null) ...[
                      const SizedBox(width: 2),
                      Text(
                        _length(duration),
                        style: const TextStyle(color: Colors.white, fontSize: 12, shadows: [Shadow(blurRadius: 3)]),
                      ),
                    ],
                  ],
                ),
              ),
            if (attached || _copying.contains(item.uri))
              ColoredBox(
                color: Colors.black38,
                child: Center(
                  child: attached
                      ? Icon(Icons.check_circle_rounded, color: c.accent, size: 32)
                      : const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2.5)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _length(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// A rounded button in the "+" panel's row: the camera, a file, a poll.
class PanelAction extends StatelessWidget {
  const PanelAction({super.key, required this.icon, required this.label, required this.onPressed});

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon, size: 18, color: c.textMuted),
        label: Text(label, style: TextStyle(color: c.text)),
        style: OutlinedButton.styleFrom(
          side: BorderSide(color: c.border),
          shape: context.shapes.control(18),
          visualDensity: VisualDensity.compact,
        ),
      ),
    );
  }
}
