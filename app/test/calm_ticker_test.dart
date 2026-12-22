import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:miscord/src/calm_ticker.dart';

class _Looping extends StatefulWidget {
  const _Looping(this.ticks);

  final List<Duration> ticks;

  @override
  State<_Looping> createState() => _LoopingState();
}

class _LoopingState extends State<_Looping> with CalmTickerProviderStateMixin {
  late final AnimationController _loop;

  @override
  void initState() {
    super.initState();
    _loop = AnimationController(vsync: this, duration: const Duration(seconds: 1))
      ..addListener(() => widget.ticks.add(_loop.lastElapsedDuration ?? Duration.zero))
      ..repeat();
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  setUp(() => CalmTicker.calm = true);
  tearDown(() => CalmTicker.calm = false);

  /// Frames every 1/60 s for [seconds], as a screen would ask for them.
  Future<void> run(WidgetTester tester, double seconds) async {
    for (var i = 0; i < seconds * 60; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
  }

  testWidgets('a calm loop ticks about thirty times a second, not sixty', (tester) async {
    final ticks = <Duration>[];
    await tester.pumpWidget(_Looping(ticks));
    await run(tester, 2);
    expect(ticks.length, inInclusiveRange(2 * calmFrameRate - 4, 2 * calmFrameRate + 2));
    // Time still runs at its own pace: two seconds in, two seconds gone.
    expect(ticks.last.inMilliseconds, closeTo(2000, 60));
  });

  testWidgets('it waits while the window is out of focus and goes on after', (tester) async {
    final ticks = <Duration>[];
    await tester.pumpWidget(_Looping(ticks));
    await run(tester, 0.5);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    final before = ticks.length;
    await run(tester, 1);
    expect(ticks.length, lessThanOrEqualTo(before + 1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await run(tester, 1);
    expect(ticks.length, greaterThan(before + calmFrameRate - 5));
  });

  testWidgets('a ticker muted, stopped or put away leaves no timer behind', (tester) async {
    final ticks = <Duration>[];
    await tester.pumpWidget(TickerMode(enabled: true, child: _Looping(ticks)));
    await run(tester, 0.2);
    await tester.pumpWidget(TickerMode(enabled: false, child: _Looping(ticks)));
    final muted = ticks.length;
    await run(tester, 0.5);
    expect(ticks.length, muted);
    await tester.pumpWidget(TickerMode(enabled: true, child: _Looping(ticks)));
    await run(tester, 0.3);
    expect(ticks.length, greaterThan(muted));
    await tester.pumpWidget(const SizedBox());
    // A pending timer would fail the test as it ends.
    expect(SchedulerBinding.instance.transientCallbackCount, 0);
  });
}
