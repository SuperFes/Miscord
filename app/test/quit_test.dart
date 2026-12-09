import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/tray.dart';

void main() {
  tearDown(AppWindow.beforeQuit.clear);

  test('quitting does what comes first, and a stuck one doesn\'t hold it up', () {
    fakeAsync((async) {
      final done = <String>[];
      Future<void> leave() async => done.add('left the call');
      Future<void> stuck() => Completer<void>().future;
      Future<void> broken() async => throw StateError('no');
      AppWindow.beforeQuit.addAll([leave, stuck, broken]);
      var finished = false;
      AppWindow.runBeforeQuit().then((_) => finished = true);
      async.flushMicrotasks();
      expect(done, ['left the call']);
      expect(finished, isFalse, reason: 'still waiting for the stuck one');
      async.elapse(AppWindow.quitGrace);
      expect(finished, isTrue);
    });
  });
}
