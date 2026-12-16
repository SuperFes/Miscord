import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/picture_edit/editor.dart' show editPickedPictures;
import 'package:miscord/src/screens/discover_screen.dart' show forgetDiscover;
import 'package:miscord/src/screens/pack_browser.dart' show forgetBrowsedPacks;
import 'package:miscord/src/server_folders.dart';
import 'package:miscord/src/widgets/gif_picker.dart' show forgetGifCategories;
import 'package:miscord/src/timeline/drafts.dart';
import 'package:miscord/src/timeline/message_list.dart' show readingPositions;
import 'package:miscord/src/timeline/search.dart' show forgetSearches;

/// Every test starts with empty message boxes and open categories: they
/// live for the app's run, which in tests is the whole file.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUp(() {
    composerDrafts.clear();
    readingPositions.clear();
    resetCollapsedCategories();
    forgetDiscover();
    forgetGifCategories();
    forgetBrowsedPacks();
    forgetSearches();
    // Pictures picked in tests go as picked; the editor's own tests open it.
    editPickedPictures = false;
  });
  await testMain();
}
