import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Frames a second for animations that are only decoration: typing dots,
/// avatar decorations, nameplates, profile effects. Each frame costs about
/// the same however little moves in it (measured with tools/anim_bench:
/// three typing dots took 12% of a core at 60), so these ask for half as
/// many, and look the same.
const calmFrameRate = 30;

/// A [Ticker] that ticks at most [calmFrameRate] times a second, on frames
/// shared by every calm ticker (the next tick waits for the same step of a
/// common clock), and not at all while the app is in the background or its
/// window out of focus: it picks up where the clock is when the app is back.
class CalmTicker extends Ticker {
  CalmTicker(super.onTick, {super.debugLabel});

  /// Off under `flutter test`, where an animation between its calm frames
  /// would look finished (no frame asked for) to pumpAndSettle and
  /// hasRunningAnimations; its own tests turn it on.
  @visibleForTesting
  static bool calm = !Platform.environment.containsKey('FLUTTER_TEST');

  static const _step = Duration(microseconds: 1000000 ~/ calmFrameRate);
  static final _asleep = <CalmTicker>{};
  static AppLifecycleListener? _lifecycle;

  Timer? _wait;
  bool _held = false;

  static bool get _awake {
    final state = SchedulerBinding.instance.lifecycleState;
    return state == null || state == AppLifecycleState.resumed;
  }

  @override
  @protected
  bool get scheduled => super.scheduled || _wait != null || _held;

  @override
  @protected
  void scheduleTick({bool rescheduling = false}) {
    if (!calm) return super.scheduleTick(rescheduling: rescheduling);
    if (!_awake) return _hold();
    // The first tick goes on the next frame; later ones on the next step.
    if (!rescheduling) return super.scheduleTick();
    final now = SchedulerBinding.instance.currentFrameTimeStamp.inMicroseconds;
    final step = _step.inMicroseconds;
    _wait = Timer(Duration(microseconds: step - now % step), () {
      _wait = null;
      if (!shouldScheduleTick) return;
      if (!_awake) return _hold();
      super.scheduleTick();
    });
  }

  void _hold() {
    _held = true;
    _asleep.add(this);
    _lifecycle ??= AppLifecycleListener(onResume: _wakeAll);
  }

  static void _wakeAll() {
    final waking = _asleep.toList();
    _asleep.clear();
    for (final ticker in waking) {
      ticker._held = false;
      if (ticker.shouldScheduleTick) ticker.scheduleTick();
    }
  }

  @override
  @protected
  void unscheduleTick() {
    _wait?.cancel();
    _wait = null;
    if (_held) {
      _held = false;
      _asleep.remove(this);
    }
    super.unscheduleTick();
  }
}

/// [SingleTickerProviderStateMixin], with a [CalmTicker]: for a state whose
/// one animation is decoration.
mixin CalmTickerProviderStateMixin<T extends StatefulWidget> on State<T> implements TickerProvider {
  Ticker? _ticker;
  ValueListenable<TickerModeData>? _tickerMode;

  @override
  Ticker createTicker(TickerCallback onTick) {
    assert(_ticker == null, '$runtimeType made more than one ticker with CalmTickerProviderStateMixin');
    _ticker = CalmTicker(onTick, debugLabel: kDebugMode ? 'created by ${describeIdentity(this)}' : null);
    _updateTickerMode();
    _updateTicker();
    return _ticker!;
  }

  @override
  void activate() {
    super.activate();
    _updateTickerMode();
    _updateTicker();
  }

  @override
  void dispose() {
    assert(_ticker == null || !_ticker!.isActive, '$this was disposed with an active ticker');
    _tickerMode?.removeListener(_updateTicker);
    _tickerMode = null;
    super.dispose();
  }

  void _updateTicker() {
    final values = _tickerMode!.value;
    _ticker
      ?..muted = !values.enabled
      ..forceFrames = values.forceFrames;
  }

  void _updateTickerMode() {
    final notifier = TickerMode.getValuesNotifier(context);
    if (notifier == _tickerMode) return;
    _tickerMode?.removeListener(_updateTicker);
    notifier.addListener(_updateTicker);
    _tickerMode = notifier;
  }
}
