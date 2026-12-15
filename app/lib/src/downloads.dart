import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mime/mime.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'theme.dart';
import 'l10n.dart';

/// Where downloads go on Android, chosen once (asked on the first download)
/// and changed in Settings → Messages. Kept on this device: a picked folder
/// only means something here.
enum DownloadPlace {
  /// Download/Miscord, which every file manager shows.
  downloads,

  /// A folder picked with Android's picker, kept with lasting access.
  folder,

  /// The system's Save dialog, every time.
  ask,
}

const _placeKey = 'download_place';
const _treeKey = 'download_folder';
const _channel = MethodChannel('miscord/downloads');

/// The chosen place and, for [DownloadPlace.folder], the folder (its tree
/// URI); null when nothing's chosen yet.
Future<(DownloadPlace, String?)?> downloadPlace() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final place = DownloadPlace.values.asNameMap()[prefs.getString(_placeKey)];
    if (place == null) return null;
    return (place, prefs.getString(_treeKey));
  } catch (e) {
    debugPrint('download place: $e');
    return null;
  }
}

Future<void> setDownloadPlace(DownloadPlace place, {String? tree}) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(_placeKey, place.name);
  if (tree != null) await prefs.setString(_treeKey, tree);
}

/// Android's folder picker: the picked folder's tree URI and name, or null
/// when cancelled.
Future<({String tree, String name})?> pickDownloadFolder() async {
  final picked = await _channel.invokeMapMethod<String, String>('pickFolder');
  if (picked == null) return null;
  return (tree: picked['tree']!, name: picked['name'] ?? '');
}

/// The picked folder's name, or null when Miscord can no longer write there
/// (it was removed, or access was taken back).
Future<String?> downloadFolderName(String tree) async {
  try {
    return await _channel.invokeMethod<String>('folderName', {'tree': tree});
  } catch (e) {
    debugPrint('download folder: $e');
    return null;
  }
}

/// Puts the downloaded [file] where downloads go, as [name]: where it went
/// ("Download/Miscord", the folder's name), or null when cancelled.
Future<String?> placeDownload({
  required DownloadPlace place,
  String? tree,
  required String file,
  required String name,
}) {
  final args = {'file': file, 'name': name, 'mime': lookupMimeType(name) ?? 'application/octet-stream', 'tree': tree};
  return switch (place) {
    DownloadPlace.downloads => _channel.invokeMethod<String>('toDownloads', args),
    DownloadPlace.folder => _channel.invokeMethod<String>('toFolder', args),
    DownloadPlace.ask => _channel.invokeMethod<String>('saveAs', args),
  };
}

/// Asks where downloads should go, the first time: Download/Miscord, a
/// folder, or each time. Kept once chosen; null when dismissed.
Future<(DownloadPlace, String?)?> askDownloadPlace(BuildContext context) async {
  final place = await showDialog<DownloadPlace>(
    context: context,
    builder: (dialog) {
      final c = dialog.colors;
      Widget option(DownloadPlace place, IconData icon, String title, String subtitle) => ListTile(
        leading: Icon(icon, color: c.textMuted),
        title: Text(
          title,
          style: TextStyle(color: c.text, fontWeight: FontWeight.w500),
        ),
        subtitle: Text(subtitle, style: TextStyle(color: c.textMuted, fontSize: 13)),
        onTap: () => Navigator.pop(dialog, place),
      );
      return AlertDialog(
        backgroundColor: c.sidebar,
        title: Text(context.l.whereShouldDownloadsGo),
        contentPadding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            option(
              DownloadPlace.downloads,
              Icons.download_rounded,
              'Download/Miscord',
              context.l.inYourDownloadsWhereYourFile2,
            ),
            option(
              DownloadPlace.folder,
              Icons.folder_open_rounded,
              context.l.aFolderYouPick,
              context.l.everyDownloadGoesThere,
            ),
            option(
              DownloadPlace.ask,
              Icons.help_outline_rounded,
              context.l.askEachTime,
              context.l.chooseThePlaceForEveryFile,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(context.l.youCanChangeThisInSettings, style: TextStyle(color: c.textFaint, fontSize: 12)),
            ),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: Text(context.l.cancel))],
      );
    },
  );
  if (place == null) return null;
  String? tree;
  if (place == DownloadPlace.folder) {
    tree = (await pickDownloadFolder())?.tree;
    if (tree == null) return null;
  }
  await setDownloadPlace(place, tree: tree);
  return (place, tree);
}
