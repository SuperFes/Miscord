import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'attachments.dart';

/// Whether links straight to a video or song play in the message, a choice
/// in Settings → Privacy: pressing play fetches it from the site, so the site
/// sees the device's address. Nothing is fetched before that.
final linkedMediaEnabled = ValueNotifier(true);

const _linkedMediaKey = 'linked_media_enabled';

Future<void> loadLinkedMediaSettings() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    linkedMediaEnabled.value = prefs.getBool(_linkedMediaKey) ?? true;
  } catch (e) {
    debugPrint('linked media: $e');
  }
}

Future<void> setLinkedMediaEnabled(bool on) async {
  linkedMediaEnabled.value = on;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_linkedMediaKey, on);
}

/// What a link straight to a file plays as.
enum LinkedMediaKind { video, audio }

const _video = {'mp4', 'm4v', 'webm', 'mkv', 'mov', 'ogv', 'gifv'};
const _audio = {'mp3', 'm4a', 'aac', 'ogg', 'oga', 'opus', 'flac', 'wav'};

/// The kind of media [url] links straight to, from its file's extension:
/// only web links (http and https), never other schemes.
LinkedMediaKind? linkedMediaKind(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http') || uri.host.isEmpty) return null;
  final name = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
  final dot = name.lastIndexOf('.');
  if (dot < 0) return null;
  final ext = name.substring(dot + 1).toLowerCase();
  if (_video.contains(ext)) return LinkedMediaKind.video;
  if (_audio.contains(ext)) return LinkedMediaKind.audio;
  return null;
}

/// Where [url]'s media plays from: Imgur's `.gifv` pages are their `.mp4`.
String linkedMediaPlayUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || !uri.path.toLowerCase().endsWith('.gifv')) return url;
  return uri.replace(path: '${uri.path.substring(0, uri.path.length - 5)}.mp4').toString();
}

/// The file's name in [url], for the player's title.
String linkedMediaName(String url) {
  final uri = Uri.tryParse(url);
  final last = uri == null || uri.pathSegments.isEmpty ? url : uri.pathSegments.last;
  return last.isEmpty ? url : last;
}

/// Players for a message's links straight to videos and songs, under it.
class LinkedMedia extends StatelessWidget {
  const LinkedMedia({super.key, required this.urls, required this.onOpen});

  final List<String> urls;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final url in urls)
        switch (linkedMediaKind(url)) {
          LinkedMediaKind.video => VideoAttachment(
            key: ValueKey(url),
            filename: linkedMediaName(url),
            link: linkedMediaPlayUrl(url),
            onOpenLink: () => onOpen(url),
          ),
          LinkedMediaKind.audio => AudioAttachment(
            key: ValueKey(url),
            filename: linkedMediaName(url),
            link: url,
            onOpenLink: () => onOpen(url),
          ),
          null => const SizedBox.shrink(),
        },
    ],
  );
}
