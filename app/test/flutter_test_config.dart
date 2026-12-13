import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/timeline/drafts.dart';

/// Every test starts with empty message boxes: drafts live for the app's
/// run, which in tests is the whole file.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  setUp(composerDrafts.clear);
  await testMain();
}
