import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:miscord/src/jobs.dart';

void main() {
  test('a job keeps what it came to until cleared, and runs once at a time', () async {
    final job = Job<int, String>();
    final gate = Completer<String>();
    final first = job.run(() => gate.future, progress: 1);
    expect(job.running, isTrue);
    expect(job.progress, 1);
    expect(await job.run(() async => 'again'), isNull, reason: 'one at a time');
    gate.complete('done');
    expect(await first, 'done');
    expect((job.running, job.result, job.progress), (false, 'done', null));
    job.clear();
    expect(job.result, isNull);
    await job.run(() async => throw StateError('no'));
    expect(job.error, isA<StateError>());
  });

  testWidgets('leaving while it runs asks first', (tester) async {
    var running = true;
    var stopped = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => StatefulBuilder(
                  builder: (context, setState) => LeaveGuard(
                    running: running,
                    title: 'Stop it?',
                    body: 'Really.',
                    onStop: () => stopped = true,
                    child: const Scaffold(body: Text('working')),
                  ),
                ),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Stop it?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('leave-keep-going')));
    await tester.pumpAndSettle();
    expect(find.text('working'), findsOneWidget);
    expect(stopped, isFalse);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('leave-stop')));
    await tester.pumpAndSettle();
    expect(stopped, isTrue);
    expect(find.text('working'), findsNothing);
    expect(find.text('open'), findsOneWidget);
    running = false;
  });
}
